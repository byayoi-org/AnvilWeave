-- One bounded inbox per loaded fortress. No persistent data or DF object references.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local LIMIT, PER_OWNER, WINDOW, INTERVAL = 200, 50, 1200, 100
local fields={category=true,key=true,priority=true,unit_id=true,building_id=true,silent=true,utf8=true}
local locale=reqscript('internal/anvilweave/localization')
local glyphs=reqscript('internal/anvilweave/glyphs')
local filters={category=true,unread=true,min_priority=true}

local function options(t,allowed)
    if t==nil then return {} end
    assert(type(t)=='table' and not getmetatable(t),'expected plain notification options')
    for k in pairs(t) do assert(allowed[k],'unknown notification option '..tostring(k)) end
    return t
end

local function token(s)
    assert(type(s)=='string' and #s<=64 and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'expected a notification token of up to 64 characters')
    return s
end

local function number(n,max)
    assert(type(n)=='number' and math.tointeger(n) and n>=0 and n<=max,'invalid notification number')
    return math.tointeger(n)
end

local function position(r)
    local x,y,z
    if r.unit_id then
        local u=host_api.find_unit(r.unit_id)
        if not u or not host_api.is_active(u) then return end
        x,y,z=host_api.unit_position(u)
    elseif r.building_id then
        local b=host_buildings.find(r.building_id)
        if not b then return end
        x,y,z=b.centerx,b.centery,b.z
    end
    if x and y and z and host_api.valid_tile(x,y,z) then return x,y,z end
end

local function announce(r,other)
    if r.bitmap then pcall(glyphs.show,r,other) end
    local text=r.owner..' / '..r.category..'  '..(r.native or r.text)
    if r.count>1 then text=text..' (x'..r.count..')' end
    if other>0 then text=text..'  (+'..other..' in AW Notifications)' end
    local color=({COLOR_GREY,COLOR_WHITE,COLOR_YELLOW,COLOR_LIGHTRED})[r.priority+1]
    local x,y,z=position(r)
    return host_ui.announce(text,color,x,y,z)
end

-- Prefer read entries, then history over pending alerts. A new low-priority
-- message must not evict an urgent alert still waiting for delivery.
local function eviction_rank(r)
    if not r.unread then return -2 end
    if r.state~='pending' then return -1 end
    return r.priority
end

local function same(r,owner,text,o,category)
    return r.owner==owner and r.category==category and r.key==o.key and (r.key or r.text==text)
        and r.unit_id==o.unit_id and r.building_id==o.building_id and r.silent==(o.silent==true)
end

function new(ready,name)
    local api={}
    local rows,muted={},{}
    local timer,next_tick,last_owner,last_tick
    local serial=0

    local function stop()
        if not timer then return end
        local old=timer
        timer=nil
        host_time.cancel(old.id)
    end
    function api:shutdown()
        glyphs.clear()
        stop()
        rows,muted={},{}
        next_tick,last_owner,last_tick=nil,nil,nil
    end
    local function now()
        local t=host_time.tick()
        if last_tick and t<last_tick then api:shutdown() end
        last_tick=t
        return t
    end
    local function pending()
        for _,r in ipairs(rows) do if r.state=='pending' then return true end end
    end
    local function deliver()
        local chosen,count=nil,0
        for _,r in ipairs(rows) do
            if r.state=='pending' then
                count=count+1
                -- Oldest first within a priority, with a different source
                -- preferred on ties if the same mod led the last batch.
                if not chosen or r.priority>chosen.priority or
                    (r.priority==chosen.priority and chosen.owner==last_owner and r.owner~=last_owner) then
                    chosen=r
                end
                r.state='grouped'
            end
        end
        if not chosen then return end
        last_owner=chosen.owner
        local ok,result=pcall(announce,chosen,count-1)
        chosen.state=ok and result~=false and 'shown' or 'failed'
        if chosen.state=='failed' then
            dfhack.printerr('[AnvilWeave] Native announcement failed. See anvilweave ui notifications.')
        end
    end
    local function arm(t)
        if timer then return end
        local delay=math.max(1,(next_tick or t)-t)
        local ticket={}
        local ok,result=pcall(host_time.after,delay,'ticks',function()
            if timer~=ticket then return end
            timer=nil
            if not ready() then api:shutdown();return end
            next_tick=now()+INTERVAL
            deliver()
        end)
        if ok and result then ticket.id=result;timer=ticket;return end
        for _,r in ipairs(rows) do if r.state=='pending' then r.state='failed' end end
        dfhack.printerr('[AnvilWeave] Cannot schedule announcement. Message retained in Notifications.')
    end

    function api:notify(client,text,opts)
        assert(type(text)=='string' and #text<=240 and text:find('%S') and not text:find('%c'),
            'expected a single-line notification of 1 to 240 bytes')
        local o=options(opts,fields)
        assert(o.utf8==nil or type(o.utf8)=='boolean','expected boolean utf8')
        local native,bitmap=locale.display(client,text,o.utf8)
        if native and (#native>240 or native:find('%c')) then native='See AW Notifications.' end
        local category=o.category==nil and 'general' or token(o.category)
        if o.key~=nil then token(o.key) end
        if o.unit_id~=nil then number(o.unit_id,2147483647) end
        if o.building_id~=nil then number(o.building_id,2147483647) end
        assert(not (o.unit_id and o.building_id),'choose one notification target')
        assert(o.silent==nil or type(o.silent)=='boolean','expected boolean silent')
        local priority=o.priority==nil and 1 or number(o.priority,3)
        local owner,t=client.id,now()
        local count,local_old,global_old=0,nil,nil
        -- Bursts tend to update the newest row. Scan backwards and keep the
        -- oldest eviction candidate among equally ranked entries.
        for i=#rows,1,-1 do
            local r=rows[i]
            if r.owner==owner then
                if t-r.first_tick<WINDOW and same(r,owner,text,o,category)
                        and (o.key or (r.native~=nil)==(native~=nil)) then
                    local raised=priority>r.priority
                    r.count,r.text,r.tick,r.unread=r.count+1,text,t,true
                    r.native,r.bitmap=native,bitmap
                    r.priority=math.max(r.priority,priority)
                    if not r.silent and not muted[owner] and (raised or r.state=='muted') then
                        r.state='pending'
                    end
                    if i<#rows then
                        table.remove(rows,i)
                        rows[#rows+1]=r
                    end
                    if r.state=='pending' then arm(t) end
                    return r.id,'merged'
                end
                count=count+1
                if not local_old or eviction_rank(r)<=eviction_rank(rows[local_old]) then local_old=i end
            end
            if not global_old or eviction_rank(r)<=eviction_rank(rows[global_old]) then global_old=i end
        end
        local state=o.silent and 'silent' or muted[owner] and 'muted' or 'pending'
        local victim=count>=PER_OWNER and local_old or #rows>=LIMIT and global_old
        if victim then
            local old=rows[victim]
            if old.state=='pending' and (state~='pending' or priority<old.priority) then return nil,'full' end
            table.remove(rows,victim)
        end
        serial=serial+1
        local r={id=serial,owner=owner,category=category,key=o.key,priority=priority,native=native,bitmap=bitmap,
            text=text,first_tick=t,tick=t,count=1,unread=true,state=state,silent=o.silent==true,
            unit_id=o.unit_id,building_id=o.building_id}
        rows[#rows+1]=r
        if state=='pending' then arm(t) end
        return r.id,r.state
    end

    function api:snapshot(owner,filter)
        if owner~=nil then name(owner) end
        local f=options(filter,filters)
        if f.category~=nil then token(f.category) end
        if f.min_priority~=nil then number(f.min_priority,3) end
        assert(f.unread==nil or type(f.unread)=='boolean','expected boolean unread')
        local out={scope=owner,entries={},unread=0,pending=0,tick=now(),limit=LIMIT,
            owner_limit=PER_OWNER,merge_ticks=WINDOW,interval=INTERVAL}
        for i=#rows,1,-1 do
            local r=rows[i]
            if (not owner or owner==r.owner) and (not f.category or f.category==r.category)
                    and (not f.min_priority or r.priority>=f.min_priority)
                    and (f.unread==nil or r.unread==f.unread) then
                local entry={muted=muted[r.owner]==true}
                for k,v in pairs(r) do entry[k]=v end
                out.entries[#out.entries+1]=entry
                if r.unread then out.unread=out.unread+1 end
                if r.state=='pending' then out.pending=out.pending+1 end
            end
        end
        return out
    end

    local function find(id,owner)
        now()
        for _,r in ipairs(rows) do
            if r.id==id and (not owner or r.owner==owner) then return r end
        end
    end
    function api:read(id,owner)
        local r=find(id,owner)
        if not r then return false end
        r.unread=false
        if r.state=='pending' then r.state='seen' end
        if not pending() then stop() end
        return true
    end
    function api:mute(owner,on)
        name(owner)
        assert(type(on)=='boolean','expected boolean mute')
        muted[owner]=on or nil
        if not on then return end
        for _,r in ipairs(rows) do
            if r.owner==owner and r.state=='pending' then r.state='muted' end
        end
        if not pending() then stop() end
    end
    function api:locate(id)
        local r=find(id)
        if not r then return false,'Message no longer in history.' end
        if not r.unit_id and not r.building_id then return false,'No location attached.' end
        local x,y,z=position(r)
        if not x then return false,'Target no longer on this map.' end
        if not host_ui.reveal(x,y,z) then
            return false,'Map view is unavailable.'
        end
        self:read(id)
        return true
    end
    function api:clear(client)
        glyphs.clear(client.id)
        local count=0
        for i=#rows,1,-1 do
            if rows[i].owner==client.id then table.remove(rows,i);count=count+1 end
        end
        if not pending() then stop() end
        return count
    end
    return api
end

local labels={[0]='Low','Normal','High','Urgent'}
local function heading(r)
    return ('%s   %d messages   %d unread   %d pending'):format(
        r.scope or 'All mods',#r.entries,r.unread,r.pending)
end

local function target(r)
    if r.unit_id then return 'Unit #'..r.unit_id end
    if r.building_id then return 'Building #'..r.building_id end
end

function lines(report)
    local out={heading(report)}
    for _,r in ipairs(report.entries) do
        local pos=target(r)
        out[#out+1]=('#%d %s%s %s/%s  %s  x%d  %s%s'):format(r.id,r.unread and '* ' or '',
            labels[r.priority],r.owner,r.category,r.native or r.text,r.count,r.state,pos and '  '..pos or '')
    end
    return out
end

function content(report,unread,category)
    local items={}
    for _,r in ipairs(report.entries) do
        local pos=target(r)
        local display=r.native or r.text
        local detail={display,'',r.owner..' / '..r.category,
            ('%s   x%d   %d ticks ago'):format(labels[r.priority],r.count,report.tick-r.tick),
            ('#%d   %s   %s'):format(r.id,r.unread and 'Unread' or 'Read',r.state)}
        if pos then detail[#detail+1]=pos..'   Enter or double-click to locate.' end
        if r.muted then detail[#detail+1]='This source is muted for this fortress session.' end
        items[#items+1]={id='notification/'..r.id,owner=r.owner,title=display,
            label=(r.unread and '* ' or '')..display,
            sub=labels[r.priority]..(r.count>1 and ' x'..r.count or '')..' / '..r.category,
            detail=table.concat(detail,'\n'),notification=r,action=pos and 'Locate' or r.unread and 'Read' or nil,
            state=r.priority==3 and 'BLOCKED' or r.priority==2 and 'WARNING' or nil}
    end
    local title=heading(report)..(category and '   /   '..category or '')
    return items,title,unread and 'No unread messages. Use Ctrl-U for all.' or
        category and 'No messages in this category. Use Ctrl-J for all types.' or
        'No messages yet. Try anvilweave-demo notify in a fortress.'
end
