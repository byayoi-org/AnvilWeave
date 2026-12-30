-- Optional SDK adapter. Loading this file alone performs no I/O, installs no
-- timers, and does not register a mod. Use a dedicated API 1 Client per pump.
local Observer = {}
local interval, ttl, max_request, max_reply = 100, 30000, 256, 32768
local budget, page_size = 32, 32
local fields = {
    time={'id','tick','year','year_tick','paused'},
    population={'id','active_units','buildings','items_in_play','orders','squads'},
    citizens={'id','histfig_id','race','profession','job_id','alive'},
    animals={'id','histfig_id','race','profession','job_id','alive'},
    performance={'id','simulation_fps','render_fps','paused','tick','lua_kib'},
}
local generation = 0
local function number(s, min, max)
    local n = s and s:match('^%d+$') and tonumber(s)
    if n and n >= min and n <= max then return n end
end
local function token(s)
    return type(s)=='string' and #s<=112 and s:match('^[a-zA-Z0-9_.%-]+$') and s or nil
end
local function project(row, keys)
    local out = {}
    for _,k in ipairs(keys) do
        local v = row[k]
        if type(v)=='boolean' or (type(v)=='number' and math.abs(v)<1e20) then out[k]=v end
    end
    return out
end
local function parse(line)
    if type(line)~='string' or #line>max_request then return nil,'invalid_request' end
    line=line:gsub('\r?\n$','')
    local version, seq, sid, op, rest = line:match('^AWOBS/(%d+) (%d+) ([a-zA-Z0-9_.%-]+) ([a-z]+)(.*)$')
    seq=number(seq,1,2147483647)
    if not seq or not token(sid) then return nil,'invalid_request' end
    if version~='1' then return nil,'unsupported_version' end
    local a={}
    for part in rest:gmatch(' [^ ]+') do
        local s=token(part:sub(2))
        if not s then return nil,'invalid_request' end
        a[#a+1]=s
    end
    if rest~=(#a==0 and '' or ' '..table.concat(a,' ')) then return nil,'invalid_request' end
    return {id=seq,sid=sid,op=op,args=a}
end
local function capabilities()
    return {protocol=1,read_only=true,network=false,actions=false,delta=true,watch=true,
        sections={'time','population','citizens','animals','performance'},
        min_interval_ms=interval,idle_ms=ttl,max_page=page_size,max_request=max_request,max_reply=max_reply}
end

-- Files are optional, fixed, and client-owned. No Lua path comes from the wire.
local function mailbox()
    local fs=dfhack.filesystem
    local function clean(root) return root:gsub('\\','/'):gsub('/+$','') end
    local root=clean(dfhack.getDFPath())
    if root~=clean(fs.getBaseDir()) or root:sub(1,2)=='//' or
        not (root:match('^%a:/') or root:sub(1,1)=='/') or not fs.isdir(root..'/dfhack-config') then
        return nil
    end
    local base=root..'/dfhack-config/aw-observer-v1'
    local input,output=base..'.request',base..'.reply'
    local json=require('json')
    local last
    return function(handle)
        if fs.exists(output) then return false,'busy' end
        if not fs.isfile(input) then last=nil;return false,'idle' end
        local f=io.open(input,'rb')
        if not f then return false,'read_failed' end
        local line,read_error=f:read(max_request+1)
        f:close()
        if read_error then return false,'read_failed' end
        if not line or line==last then return false,'idle' end
        -- Only a complete LF-terminated request, or an oversized request to
        -- reject. Do not process twice if publication is interrupted.
        if #line<=max_request and line:sub(-1)~='\n' then return false,'incomplete' end
        last=line
        local reply=handle(line)
        local body=json.encode(reply,{pretty=false})..'\n'
        if #body>max_reply then body='{"version":1,"error":"reply_limit"}\n' end
        if fs.exists(output) then return false,'busy' end
        -- No truncating mode, even if a second writer races the existence
        -- check. Only one trusted local peer is supported.
        local out=io.open(output,'ab')
        if not out then return false,'write_failed' end
        local ok=out:seek('end')==0 and out:write(body)
        local closed=out:close()
        if not ok or not closed then return false,'write_failed' end
        return true
    end
end

---@class AWLocalObserver
---@field handle fun(self: AWLocalObserver, line: string): table
---@field pump fun(self: AWLocalObserver): boolean, string?
---@field close fun(self: AWLocalObserver)
---@param m table Dedicated API 1 client
---@param options {enabled:boolean,files?:boolean}
---@return AWLocalObserver? observer
---@return string? error
function Observer.open(m, options)
    if type(options)~='table' or options.enabled~=true then return nil,'disabled' end
    for k in pairs(options) do if k~='enabled' and k~='files' then return nil,'invalid_options' end end
    local ok,caps=pcall(function() return m:observerCapabilities() end)
    if not ok or not caps or caps.schema~=1 or not caps.read_only or not token(caps.session)
        or not dfhack or type(dfhack.getTickCount)~='function' then return nil,'unavailable' end
    local transport
    if options.files==true then
        local ready,adapter=pcall(mailbox)
        if not ready or not adapter then return nil,'files_unavailable' end
        transport=adapter
    end
    local service={}
    local sid,last_id,last_seen,last_request,closed
    local current,pending,section,watching,done
    local function release(key)
        if key then pcall(function() m:cancelSnapshot(key) end) end
    end
    local function cancel()
        release(pending)
        release(current)
        pending,current,section,watching,done=nil,nil,nil,nil,nil
    end
    local function disconnect()
        cancel()
        sid,last_id,last_seen=nil,nil,nil
    end
    function service:close()
        disconnect()
        closed=true
    end
    local function expire(now)
        if sid and (now<last_seen or now-last_seen>=ttl) then disconnect() end
    end
    local function status(r)
        current,done=r.revision,r.done
        local s=r.sections[section]
        return {section=section,revision=current,done=done,complete=r.complete,count=r.count,
            stale=r.stale,age_ticks=r.age_ticks,tick=r.tick,last_tick=r.last_tick,
            scanned=s.scanned,reason=token(s.reason),
            watching=watching}
    end
    local function dispatch(req,now)
        local op,a=req.op,req.args
        local live=m:observerCapabilities()
        if not live or live.session~=caps.session then
            service:close()
            return nil,'session_changed'
        end
        if op=='hello' and #a==0 and req.sid=='-' then
            disconnect()
            generation=generation+1
            sid=('%s.%d.%d'):format(caps.session,now,generation)
            local info=m:fortressSummary()
            local id=info and info.identity
            local r=capabilities()
            r.fortress_id=id and token(id.id)
            r.identity_known=r.fortress_id~=nil
            return r
        end
        if not sid or req.sid~=sid then return nil,'session_required' end
        if req.id<=last_id then return nil,'replay' end
        if op=='caps' and #a==0 then return capabilities() end
        if op=='bye' and #a==0 then disconnect();return {disconnected=true} end
        if op=='cancel' and #a==0 then cancel();return {cancelled=true} end
        if (op=='snapshot' or op=='watch') and #a==1 then
            if not fields[a[1]] then return nil,'unsupported_section' end
            if current then return nil,'cancel_first' end
            local r=m:createSnapshot{[a[1]]=true,budget=budget,limit=2048,refresh=true}
            if not r then return nil,'unavailable' end
            section,watching=a[1],op=='watch'
            return status(r)
        end
        if op~='step' and op~='page' and op~='delta' and op~='poll' then return nil,'invalid_request' end
        if #a~=(op=='page' and 3 or 1) then return nil,'invalid_request' end
        if not current or a[1]~=current then return nil,'wrong_cursor' end
        if op=='step' then
            local r=m:continueSnapshot(current,budget)
            if not r then cancel();return nil,'resync_required' end
            return status(r)
        end
        if not done then return nil,'snapshot_pending' end
        if op=='page' then
            local offset,limit=number(a[2],0,2048),number(a[3],1,page_size)
            if not offset or not limit then return nil,'invalid_page' end
            local page,err=m:snapshotPage(current,section,offset,limit)
            if not page then
                if err=='invalid_page' then return nil,err end
                cancel();return nil,'resync_required'
            end
            local rows={}
            for i,row in ipairs(page.rows) do rows[i]=project(row,fields[section]) end
            return {rows=rows,revision=current,next_offset=page.next_offset,done=page.done,
                complete=page.section.complete,stale=page.stale,section=section}
        end
        if (op=='poll')~=watching then return nil,'wrong_mode' end
        local d=m:getChanges(current,{budget=budget,refresh=true})
        if not d then cancel();return nil,'resync_required' end
        if not d.done then
            pending=d.revision
            return {revision=current,done=false}
        end
        release(current)
        current,pending=d.revision,nil
        local changes={}
        for i,change in ipairs(d.changes) do
            changes[i]={kind=token(change.kind),id=project(change,{'id'}).id}
        end
        return {revision=current,previous=d.previous,changes=changes,done=true,complete=d.complete,
            section=section,resync=d.resync,reason=token(d.reason),may_have_missed=true,
            stale=d.stale,age_ticks=d.age_ticks,from_tick=d.from_tick,to_tick=d.to_tick}
    end
    function service:handle(line)
        local reply={version=1}
        if closed then reply.error='closed';return reply end
        local now=dfhack.getTickCount()
        expire(now)
        local req,err=parse(line)
        if not req then reply.error=err;return reply end
        reply.id=req.id
        if last_request and now>=last_request and now-last_request<interval then
            reply.error='rate_limited';return reply
        end
        last_request=now
        local success,result,reason=pcall(dispatch,req,now)
        if not success then disconnect();reply.error='unavailable'
        elseif not result then reply.error=reason
        else
            if sid then last_id,last_seen=req.id,now end
            reply.session,reply.data=sid,result
        end
        return reply
    end
    function service:pump()
        if closed then return false,'closed' end
        expire(dfhack.getTickCount())
        if not transport then return false,'files_disabled' end
        local success,sent,err=pcall(transport,function(line) return self:handle(line) end)
        if not success then self:close();return false,'transport_failed' end
        return sent,err
    end
    return service
end
return Observer
