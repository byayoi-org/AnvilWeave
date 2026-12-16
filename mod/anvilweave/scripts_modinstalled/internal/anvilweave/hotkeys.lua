-- Session-scoped actions. Never clear a key or persist a DFHack command.
--@ module=true
local data=reqscript('internal/anvilweave/data')
local ui=reqscript('internal/anvilweave/host-ui')
local modifiers={'Ctrl','Alt','Super','Shift'}
local known={CTRL=true,ALT=true,SUPER=true,SHIFT=true}

-- Only modified chords. Unmodified typing and DF navigation stay with DF.
local function chord(text)
    assert(type(text)=='string' and #text<=40,'expected a key combination')
    local s=text:upper():gsub('%+','-')
    local mods={}
    while s:find('-',1,true) do
        local part,rest=s:match('^([A-Z]+)%-(.+)$')
        assert(known[part] and not mods[part],'invalid or repeated modifier')
        mods[part],s=true,rest
    end
    assert(mods.CTRL or mods.ALT or mods.SUPER,'use Ctrl, Alt or Super')
    assert(s:match('^[A-Z0-9]$') or s:match('^F[1-9]$') or s:match('^F1[012]$'),
        'use a letter, digit or F1 to F12')
    local parts={}
    for _,m in ipairs(modifiers) do
        if mods[m:upper()] then parts[#parts+1]=m end
    end
    parts[#parts+1]=s
    return table.concat(parts,'-')
end

local function overlaps(a,b)
    if not a or not b then return true end
    return a==b or a:sub(1,#b+1)==b..'/' or b:sub(1,#a+1)==a..'/'
end

local function split(spec)
    local raw,focus=spec:match('^([^@]+)@(.*)$')
    local ok,combo=pcall(chord,raw or spec)
    if ok then return combo,focus end
end

local function conflict(occupied,combo,focus)
    for _,b in ipairs(occupied[combo] or {}) do
        if not b.focus then return b.label end
        for other in b.focus:gmatch('[^|]+') do
            if overlaps(focus,other) then return b.label end
        end
    end
end

local function reserve(occupied,combo,focus,label)
    local list=occupied[combo] or {}
    occupied[combo]=list
    list[#list+1]={focus=focus,label=label}
end

local function available()
    local h=ui.hotkeys()
    return h and h.listAllKeybinds and h.listActiveKeybinds and h.addKeybind and h.removeKeybind
end

-- The forwarding command contains only a generation number. Never reuse a
-- number after map unload, callback replacement or a move to a different key.
sequence=sequence or 0
local function serial()
    sequence=sequence+1
    return sequence
end
local function uninstall(binding)
    if not binding then return end
    local h=ui.hotkeys()
    if h and h.removeKeybind then
        local ok,err=pcall(h.removeKeybind,binding.spec,true,binding.command)
        if not ok then dfhack.printerr('[AnvilWeave] Hotkey cleanup failed: '..tostring(err)) end
    end
end

local function install(combo,focus)
    local token=serial()
    local b={spec=combo..'@'..focus,command='anvilweave _hotkey '..token,token=token}
    local ok,added=pcall(ui.hotkeys().addKeybind,b.spec,b.command)
    if ok and added then return b end
end

local function path(r)
    return 'anvilweave.hotkeys/'..r.owner.id..'/'..r.key
end

local function snapshot(r,state,reason)
    return {id=r.id,owner=r.owner.id,key=r.key,label=r.title,default=r.default,focus=r.focus,
        combo=r.combo,custom=r.custom,state=state,reason=reason,revision=r.revision}
end

local function read_override(r)
    local value=data.read(path(r))
    if value==nil then return end
    if value=='off' then return 'off' end
    return chord(value)
end

function new(name,invoke)
    local api={}
    local rows,by_id={},{}
    local function inventory()
        if not available() then return end
        local ok,list=pcall(ui.hotkeys().listAllKeybinds)
        if not ok or type(list)~='table' then return end
        local own,present,occupied={},{},{}
        for _,r in ipairs(rows) do
            if r.binding then own[r.binding.command]=r.binding end
        end
        for _,v in ipairs(list) do
            local b=own[v.command]
            if b and b.spec==v.spec then
                present[b]=true
            else
                local combo,focus=split(v.spec)
                if combo then reserve(occupied,combo,focus,'DFHack  '..v.command..'  ['..v.spec..']') end
            end
        end
        return occupied,present
    end

    -- Existing native and live AW bindings keep their keys. Waiting actions
    -- get a chance in registration order. Pure queries never install a key.
    local function scan(apply,scope)
        local out={scope=scope,entries={},active=0,conflicts=0,off=0,unavailable=0}
        if #rows==0 then return out end
        local occupied,present=inventory()
        local ordered,waiting={},{}
        for _,r in ipairs(rows) do
            local dst=present and present[r.binding] and ordered or waiting
            dst[#dst+1]=r
        end
        for _,r in ipairs(waiting) do ordered[#ordered+1]=r end
        for _,r in ipairs(ordered) do
            local state,reason
            if r.invalid then
                state,reason='unavailable','Invalid saved key. Restore default.'
            elseif r.combo=='off' then
                state='off'
            elseif not occupied then
                state,reason='unavailable','DFHack hotkey API unavailable.'
            else
                reason=conflict(occupied,r.combo,r.focus)
                if reason then
                    state='conflict'
                else
                    if apply and not present[r.binding] then r.binding=install(r.combo,r.focus) end
                    if r.binding and (apply or present[r.binding]) then
                        state='active'
                        reserve(occupied,r.combo,r.focus,r.id..'  ['..r.focus..']')
                    else
                        state,reason='unavailable','Binding missing. Refresh to retry.'
                    end
                end
            end
            if apply and state~='active' and r.binding then
                uninstall(r.binding)
                r.binding=nil
            end
            if not scope or r.owner.id==scope then
                out.entries[#out.entries+1]=snapshot(r,state,reason)
                local count=state=='conflict' and 'conflicts' or state
                out[count]=out[count]+1
            end
        end
        table.sort(out.entries,function(a,b) return a.id<b.id end)
        return out
    end

    local function sync(r)
        local report=scan(true)
        for _,entry in ipairs(report.entries) do
            if entry.id==r.id then return entry end
        end
    end

    function api:register(owner,key,default,fn,opts)
        name(key)
        assert(type(fn)=='function','expected a hotkey callback')
        if opts==nil then opts={} end
        assert(type(opts)=='table' and not getmetatable(opts),'expected plain hotkey options')
        for k in pairs(opts) do
            assert(k=='label' or k=='focus','unknown hotkey option '..tostring(k))
        end
        local focus=opts.focus==nil and 'dwarfmode/Default' or opts.focus
        assert(type(focus)=='string' and #focus<=128 and (focus=='dwarfmode' or
            focus:match('^dwarfmode/[A-Za-z0-9_.%-][A-Za-z0-9_./%-]*$')) and
            not focus:find('//',1,true) and focus:sub(-1)~='/','expected a dwarfmode focus path')
        local title=opts.label==nil and key or opts.label
        assert(type(title)=='string' and title:find('%S') and not title:find('%c') and #title<=100,
            'expected a short hotkey label')
        local id=owner.id..'/'..key
        local r={id=id,owner=owner,key=key,default=chord(default),focus=focus,title=title,
            label='hotkey/'..key,fn=fn,retry=true,revision=serial()}
        local ok,value=pcall(read_override,r)
        r.invalid=not ok
        r.custom=not ok or value~=nil
        r.combo=ok and value or r.default
        local previous=by_id[id]
        if previous then
            uninstall(previous.binding)
            for i,row in ipairs(rows) do if row==previous then rows[i]=r;break end end
        else
            rows[#rows+1]=r
        end
        by_id[id]=r
        return sync(r)
    end

    function api:report(scope,refresh)
        if scope~=nil then name(scope) end
        return scan(refresh,scope)
    end

    function api:set(owner,key,value,revision)
        local r=assert(by_id[name(owner)..'/'..name(key)],'unknown hotkey')
        assert(not revision or r.revision==revision,'Hotkey changed. Refresh and try again.')
        local reset=value=='default'
        local combo=reset and r.default or value=='off' and 'off' or chord(value)
        local binding
        if combo~='off' then
            local occupied,present=inventory()
            assert(occupied,'DFHack hotkey API unavailable')
            for _,other in ipairs(rows) do
                if other~=r and present[other.binding] then
                    reserve(occupied,other.combo,other.focus,other.id)
                end
            end
            local blocker=conflict(occupied,combo,r.focus)
            if blocker and not reset then error('Key in use by '..blocker,0) end
            if not blocker then
                if combo==r.combo and present[r.binding] then binding=r.binding
                else binding=assert(install(combo,r.focus),'DFHack could not bind this key') end
            end
        end
        -- Keep the previous binding until its replacement and write both
        -- succeed. Reset follows future author defaults, even if busy today.
        local ok,err=pcall(function()
            if reset then
                if r.custom then assert(data.delete(path(r))~=false,'could not reset hotkey') end
            else
                data.write(path(r),combo)
            end
        end)
        if not ok then
            if binding~=r.binding then uninstall(binding) end
            error(err,0)
        end
        if binding~=r.binding then uninstall(r.binding) end
        r.combo,r.custom,r.invalid,r.binding,r.revision=combo,not reset,false,binding,serial()
        return sync(r)
    end

    function api:remove(owner,key)
        if key~=nil then name(key) end
        local changed=false
        for i=#rows,1,-1 do
            local r=rows[i]
            if r.owner==owner and (not key or key==r.key) then
                by_id[r.id]=nil
                table.remove(rows,i)
                uninstall(r.binding)
                changed=true
            end
        end
        if changed then scan(true) end
        return changed
    end

    function api:shutdown()
        for _,r in ipairs(rows) do uninstall(r.binding) end
        rows,by_id={},{}
    end

    function api:dispatch(token)
        if not available() or ui.text_entry() then return false end
        for _,r in ipairs(rows) do
            local b=r.binding
            if b and b.token==token then
                -- Native commands are queued. Check the current screen and
                -- any other active binding again before running mod code.
                local ok,list=pcall(ui.hotkeys().listActiveKeybinds)
                if not ok or type(list)~='table' then return false end
                local active=false
                for _,v in ipairs(list) do
                    if v.spec==b.spec and v.command==b.command then active=true
                    elseif split(v.spec)==r.combo then return false end
                end
                if not active or r.running then return false end
                r.running=true
                local success=invoke(r)
                r.running=nil
                return success
            end
        end
        return false
    end
    return api
end

local function heading(report)
    return ('%d active   %d conflicts   %d off   %d unavailable'):format(
        report.active,report.conflicts,report.off,report.unavailable)
end

function lines(report)
    local out={heading(report)}
    for _,r in ipairs(report.entries) do
        out[#out+1]=('%s  %s  %s  [%s]  %s'):format(r.id,r.combo,r.state,r.focus,r.reason or r.label)
    end
    return out
end

function content(report)
    local items={}
    for _,r in ipairs(report.entries) do
        local detail={r.id,'','Current   '..r.combo..(r.custom and '  (custom)' or ''),
            'Default   '..r.default,'Focus     '..r.focus,'Status    '..r.state}
        if r.reason then detail[#detail+1]=r.reason end
        detail[#detail+1]='\nSave the game to keep changes for this fortress.'
        items[#items+1]={id=r.id,title=r.label,owner=r.owner,hotkey=r,sub=r.combo..' / '..r.state,
            detail=table.concat(detail,'\n'),action='Rebind',
            state=r.state=='active' and 'READY' or r.reason and 'WARNING' or nil}
    end
    return items,heading(report),'No registered shortcuts. Try anvilweave-demo hotkey.'
end
