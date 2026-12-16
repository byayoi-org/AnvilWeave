--@ module=true
-- AWM1 only transports opaque data. An ACK means the transport accepted
-- the envelope. It grants no remote item permission or gameplay action.
local host=reqscript('internal/anvilweave/host-mailbox')
local timer=reqscript('internal/anvilweave/host-time')
local storage=reqscript('internal/anvilweave/storage')
local sync=reqscript('internal/anvilweave/synchronous')
local hash=reqscript('internal/anvilweave/sha256').digest
local Mail={}
Mail.__index=Mail
local QUEUE,HISTORY,LISTENERS=16,128,8
local WIRE_LIMIT,INDEX_LIMIT=9216,196608
local reasons={
    invalid_message='Check endpoint, ID, body and TTL.',
    message_conflict='Message ID was already used for different data.',
    message_missing='No such message in this channel.',
    message_committed='Only queued messages can be cancelled.',
    queue_full='Wait for acknowledgements or expiry before sending more.',
    mailbox_io='Check local mailbox permissions and disk space.',
    mailbox_corrupt='Preserve the mailbox files and inspect their format.',
    invalid_listener='Check listener key and callback.',
    scheduler_unavailable='Frame scheduling is unavailable.',
    reentrant='Wait for the current callback to finish.',
}
local function need(value,code)
    if not value then error({code=code or 'mailbox_io'},0) end
    return value
end
local function token(v)
    return type(v)=='string' and #v<=64 and v:match('^[A-Za-z0-9_][A-Za-z0-9_.%-]*$')
end
local function digest(v)
    return type(v)=='string' and #v==64 and not v:find('[^0-9a-f]')
end
local function decimal(s)
    if type(s)=='string' and #s<=10 and s:match('^[1-9]%d*$') then return tonumber(s) end
end
local function valid_time(i,e)
    return i and e and i<e and e-i<=86400
end
local function split(s,n)
    local fields={}
    for text in (s..'|'):gmatch('([^|]*)|') do
        if #fields==n then return {} end
        fields[#fields+1]=text
    end
    if #fields==n then return fields end
    return {}
end
local hex={}
for n=0,255 do hex[string.char(n)]=('%02x'):format(n) end
local function valid_body(bytes)
    return #bytes>=2 and #bytes<=8192 and #bytes%2==0 and not bytes:find('[^0-9a-f]')
end
local function decode(bytes)
    return (bytes:gsub('..',function(v) return string.char(tonumber(v,16)) end))
end
local function channel(c,id)
    return hash(table.concat({'AWM1',c.service,id,c.endpoint,c.fortress},'|'))
end
local function envelope(r,x)
    return table.concat({'AWM1',r.service,r.client.id,r.endpoint,r.fortress,
        x.to,'-',x.id,x.issued,x.expires,x.body},'|')
end
local function incoming(r,wire,now)
    local f=split(wire,11)
    local issued,expires=decimal(f[9]),decimal(f[10])
    if f[1]~='AWM1' or f[2]~=r.service or f[3]~=r.client.id or not token(f[4])
        or not digest(f[5]) or f[6]~=r.endpoint or f[7]~=r.fortress or not digest(f[8])
        or not valid_time(issued,expires) or issued>now or not valid_body(f[11]) then
        return nil,'invalid_message'
    end
    if now>=expires then return nil,'expired' end
    return {kind='message',from=f[4],source=f[5],id=f[8],issued=issued,expires=expires,body=decode(f[11])}
end

-- Two generations keep the previous snapshot intact during a write. The
-- checksum detects file damage only. No spool content is trusted for delivery.
local function checksum(s)
    local v=2166136261
    -- One library call per group keeps full-queue updates bounded.
    local stop=#s-#s%4
    for i=1,stop,4 do
        local a,b,c,d=s:byte(i,i+3)
        v=((v~a)*16777619)&0xffffffff
        v=((v~b)*16777619)&0xffffffff
        v=((v~c)*16777619)&0xffffffff
        v=((v~d)*16777619)&0xffffffff
    end
    for i=stop+1,#s do v=((v~s:byte(i))*16777619)&0xffffffff end
    return ('%08x'):format(v)
end
local function read(self,r,slot,limit)
    local bytes,code=self.io.read(r.base,r.channel,slot,limit)
    if bytes==nil then need(false,code) end
    return bytes
end
local active={queued=true,awaiting=true}
local terminal={acked=true,expired=true,cancelled=true}
local function parse(raw,name,slot)
    local text=raw:sub(1,-9)
    local header=text:match('^AWQ1|([^\n]+)\n')
    local scope,generation
    if header then scope,generation=header:match('^(%x+)|(%d+)$') end
    generation=decimal(generation)
    if scope~=name or not generation or generation%2~=slot or text:sub(-1)~='\n'
        or checksum(text)~=raw:sub(-8) then return end
    local state={out={},seen={},generation=generation}
    local ids,count,seen,waiting={},0,0,false
    for line in text:sub(#header+7):gmatch('([^\n]*)\n') do
        if line:sub(1,2)=='O|' then
            local f=split(line,8)
            local x={id=f[2],to=f[3],issued=decimal(f[4]),expires=decimal(f[5]),state=f[6],sum=f[7],body=f[8]}
            if not digest(x.id) or ids[x.id] or not token(x.to) or not digest(x.sum)
                or not valid_time(x.issued,x.expires) or #state.out>=HISTORY then return end
            ids[x.id]=true
            if active[x.state] then
                count=count+1
                if count>QUEUE or not valid_body(x.body) then return end
                if x.state=='awaiting' then
                    if waiting or count>1 then return end
                    waiting=true
                end
            elseif not terminal[x.state] or x.body~='-' then return end
            state.out[#state.out+1]=x
        else
            local f=split(line,4)
            local expires=decimal(f[3])
            if f[1]~='I' or not digest(f[2]) or state.seen[f[2]] or not expires
                or not digest(f[4]) or seen>=HISTORY then return end
            state.seen[f[2]]={expires=expires,sum=f[4]}
            seen=seen+1
        end
    end
    return state
end
local function restore(self,r)
    local state
    for slot=0,1 do
        local raw=read(self,r,'q'..slot,INDEX_LIMIT)
        if raw then
            local candidate=need(parse(raw,r.channel,slot),'mailbox_corrupt')
            if state then need(math.abs(candidate.generation-state.generation)==1,'mailbox_corrupt') end
            if not state or candidate.generation>state.generation then state=candidate end
        end
    end
    r.state=state or {generation=0,out={},seen={}}
    r.cleanup=true
end
local function commit(self,r,now)
    local s=r.state
    -- If writing fails, the next call must reload the actual on-disk state.
    r.state=nil
    local generation=s.generation+1
    local lines={'AWQ1|'..r.channel..'|'..generation}
    local out={}
    for _,x in ipairs(s.out) do
        if active[x.state] or x.expires+300>now then
            out[#out+1]=x
            lines[#lines+1]=table.concat({'O',x.id,x.to,x.issued,x.expires,x.state,x.sum,x.body},'|')
        end
    end
    s.out=out
    for key,x in pairs(s.seen) do
        if x.expires>now then
            lines[#lines+1]=table.concat({'I',key,x.expires,x.sum},'|')
        else s.seen[key]=nil end
    end
    local raw=table.concat(lines,'\n')..'\n'
    need(#raw+8<=INDEX_LIMIT,'queue_full')
    need(self.io.put(r.base,r.channel,'q'..(generation%2),raw..checksum(raw)))
    s.generation=generation
    r.state=s
end

local function pending(r)
    if not r.state then return true end
    if next(r.listeners) then return true end
    for _,x in ipairs(r.state.out) do if active[x.state] then return true end end
end
local function next_channel(self)
    local first,after
    for c,r in pairs(self.rows) do
        if pending(r) then
            if not first or c.id<first.id then first=c end
            if c.id>self.cursor and (not after or c.id<after.id) then after=c end
        end
    end
    return after or first
end
local function arm(self)
    if self.timer then return end
    local token={}
    local function fire()
        if self.timer~=token then return end
        self.timer=nil
        local client=next_channel(self)
        if client then
            self.cursor=client.id
            self:messagePump(client)
            if next_channel(self) then arm(self) end
        end
    end
    local ok,handle=pcall(timer.after,4,'frames',fire)
    need(ok and handle,'scheduler_unavailable')
    token.handle=handle
    self.timer=token
end
local function cancel_timer(self)
    local t=self.timer
    self.timer=nil
    if t then timer.cancel(t.handle) end
end
function Mail:clear(client)
    self.rows[client]=nil
    if self.timer and not next_channel(self) then cancel_timer(self) end
end
function Mail:reset()
    self.rows={}
    self.cursor=''
    cancel_timer(self)
end
function new(context,invoke,transport)
    return setmetatable({context=context,invoke=invoke,io=transport or host,rows={},cursor=''},Mail)
end
local function open(self,client)
    local c,why=self.context(client)
    local r=self.rows[client]
    if r and (not c or r.session~=c.session or r.endpoint~=c.endpoint or r.fortress~=c.fortress
        or r.service~=c.service or r.base~=c.base) then
        self:clear(client)
        r=nil
    end
    need(c,why)
    need(token(client.id) and token(c.service) and token(c.endpoint) and digest(c.fortress),'invalid_message')
    if not r then
        r={service=c.service,endpoint=c.endpoint,fortress=c.fortress,base=c.base,session=c.session,
            client=client,channel=channel(c,client.id),listeners={}}
    end
    if not r.state then restore(self,r) end
    self.rows[client]=r
    if pending(r) then arm(self) end
    return r,c,self.io.now()
end
local function snapshot(x)
    return {id=x.id,state=x.state,expires=x.expires}
end
local function find(r,id)
    for _,x in ipairs(r.state.out) do if x.id==id then return x end end
end
local methods={}
function methods.sendMessage(self,r,c,now,to,body,opts)
    need(token(to) and type(body)=='string' and #body>0 and #body<=4096,'invalid_message')
    if opts==nil then opts={} end
    need(type(opts)=='table' and not getmetatable(opts),'invalid_message')
    for k in pairs(opts) do need(k=='id' or k=='ttl','invalid_message') end
    local id=opts.id
    if id==nil then id=c.random() end
    local ttl=opts.ttl==nil and 300 or opts.ttl
    need(digest(id) and math.type(ttl)=='integer' and ttl>=1 and ttl<=86400,'invalid_message')
    local old=find(r,id)
    if old then
        need(old.to==to and old.sum==hash(body) and (not opts.ttl or old.expires-old.issued==ttl),
            'message_conflict')
        return snapshot(old)
    end
    local count,total=0,0
    for _,x in ipairs(r.state.out) do
        if active[x.state] then count=count+1 end
        if active[x.state] or x.expires+300>now then total=total+1 end
    end
    need(count<QUEUE and total<HISTORY,'queue_full')
    arm(self)
    local x={id=id,to=to,body=(body:gsub('.',hex)),sum=hash(body),state='queued',issued=now,expires=now+ttl}
    r.state.out[#r.state.out+1]=x
    commit(self,r,now)
    return snapshot(x)
end
function methods.messageStatus(self,r,c,now,id)
    need(digest(id),'invalid_message')
    return snapshot(need(find(r,id),'message_missing'))
end
function methods.cancelMessage(self,r,c,now,id)
    need(digest(id),'invalid_message')
    local x=need(find(r,id),'message_missing')
    if x.state=='cancelled' then return snapshot(x) end
    need(x.state=='queued','message_committed')
    x.state,x.body='cancelled','-'
    commit(self,r,now)
    return snapshot(x)
end
function methods.onMessage(self,r,c,now,key,fn)
    need(token(key) and type(fn)=='function','invalid_listener')
    local n=0
    for _ in pairs(r.listeners) do n=n+1 end
    need(n<LISTENERS or r.listeners[key],'queue_full')
    arm(self)
    r.listeners[key]={owner=r.client,label='message/'..key,fn=function(e) return sync.call(fn,e) end}
    return true
end
function methods.offMessage(self,r,c,now,key)
    need(token(key),'invalid_listener')
    if not r.listeners[key] then return false end
    r.listeners[key]=nil
    return true
end

local function notify(self,r,event)
    local names,before={},{}
    for key,entry in pairs(r.listeners) do
        names[#names+1]=key
        before[key]=entry
    end
    table.sort(names)
    local accepted=false
    for _,key in ipairs(names) do
        if self.rows[r.client]~=r then break end
        local entry=before[key]
        if r.listeners[key]==entry then
            local fields={}
            for k,v in pairs(event) do fields[k]=v end
            if self.invoke(entry,fields) then accepted=true
            elseif r.listeners[key]==entry then r.listeners[key]=nil end
        end
    end
    return accepted
end
local function remove(self,r,slot)
    need(self.io.remove(r.base,r.channel,slot))
end
local function send(self,r,now,online,result)
    local x
    for _,item in ipairs(r.state.out) do
        if active[item.state] then
            x=x or item
            if item.expires<=now then x=item;break end
        end
    end
    if not x then return end
    if x.state=='queued' and x.expires<=now then
        x.state,x.body='expired','-'
        commit(self,r,now)
    else
        local ack,err=self.io.read(r.base,r.channel,'ack',128)
        if ack==nil then
            need(err=='mailbox_corrupt',err)
            remove(self,r,'ack')
        end
        local out=read(self,r,'out',WIRE_LIMIT)
        local wire=envelope(r,x)
        need(not out or out==wire,'mailbox_corrupt')
        if x.state=='awaiting' and ack=='AWM1|'..x.id..'|acked' then
            x.state='acked'
        elseif now>=x.expires then x.state='expired'
        else
            if ack then remove(self,r,'ack') end
            if not online then return end
            local changed=x.state=='queued'
            if changed then
                x.state='awaiting'
                commit(self,r,now)
            end
            -- Re-publish only a missing slot. Retries keep the exact same
            -- bytes, message ID and expiry, even after a restart.
            if not out then
                need(self.io.put(r.base,r.channel,'out',wire))
                result.sent=true
            end
            if not changed then return end
        end
        if terminal[x.state] then
            x.body='-'
            commit(self,r,now)
            r.cleanup=true
            if out then remove(self,r,'out') end
            if ack then remove(self,r,'ack') end
            r.cleanup=false
        end
    end
    local status=snapshot(x)
    status.kind='status'
    notify(self,r,status)
end
local function receive(self,r,now,result)
    local wire,code=self.io.read(r.base,r.channel,'in',WIRE_LIMIT)
    if wire==false then return end
    if wire==nil and code~='mailbox_corrupt' then need(false,code) end
    local msg,reason=incoming(r,wire or '',now)
    if not msg then
        remove(self,r,'in')
        if reason~='expired' then need(false,reason) end
        return
    end
    local key=hash(msg.from..'|'..msg.source..'|'..msg.id)
    local sum=hash(wire)
    local seen=r.state.seen[key]
    if seen then
        remove(self,r,'in')
        need(seen.sum==sum,'message_conflict')
        return
    end
    local count=0
    for _,record in pairs(r.state.seen) do if record.expires>now then count=count+1 end end
    need(count<HISTORY,'queue_full')
    -- Delivery to a listener is at-least-once around a crash. Users must
    -- deduplicate their own persistent effects. Never treat this event as
    -- permission to mutate inventory, even if its body looks like a permit.
    if not notify(self,r,msg) or self.rows[r.client]~=r then return end
    if not r.state then restore(self,r) end
    r.state.seen[key]={expires=msg.expires,sum=sum}
    commit(self,r,now)
    remove(self,r,'in')
    result.received=true
end
local function pump(self,r,c,now)
    if r.cleanup then
        -- A process may stop after committing an ACK but before deleting
        -- the slot. Retire only an envelope this queue already finished.
        local bytes=read(self,r,'out',WIRE_LIMIT)
        if bytes then
            local fields=split(bytes,11)
            local old=find(r,fields[8])
            local expires=decimal(fields[10])
            if old and terminal[old.state] or (not old and expires and expires<=now) then
                remove(self,r,'out')
                remove(self,r,'ack')
            end
        end
        r.cleanup=false
    end
    local result={online=c.online==true,sent=false,received=false}
    send(self,r,now,result.online,result)
    if self.rows[r.client]==r and result.online and next(r.listeners) then receive(self,r,now,result) end
    return result
end
function methods.messagePump(self,r,c,now)
    need(not self.pumping,'reentrant')
    self.pumping=true
    local ok,result=pcall(pump,self,r,c,now)
    self.pumping=nil
    if not ok then error(result,0) end
    return result
end

local function run(self,fn,client,...)
    need(pcall(storage.writable),'reentrant')
    local r,c,now=open(self,client)
    local result=fn(self,r,c,now,...)
    if self.timer and not pending(r) and not next_channel(self) then cancel_timer(self) end
    return result
end
for name,fn in pairs(methods) do
    Mail[name]=function(self,client,...)
        local ok,value=pcall(run,self,fn,client,...)
        if ok then return value end
        local code=type(value)=='table' and value.code or 'mailbox_io'
        return nil,code,reasons[code] or 'Check the optional messaging adapter and local binding.'
    end
end
