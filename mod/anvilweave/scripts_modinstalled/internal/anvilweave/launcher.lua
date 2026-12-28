--@ module=true
-- This is a separate DFHack overlay. Its position belongs to DFHack, while
-- the icon and badge preferences belong to the current fortress.
local host=reqscript('internal/anvilweave/host-ui')
local events=reqscript('internal/anvilweave/host-events')
local site=reqscript('internal/anvilweave/host-site')
local hosts=reqscript('internal/anvilweave/hosts')
local data=reqscript('internal/anvilweave/data')
local registry=reqscript('internal/anvilweave/registry')
local art=reqscript('internal/anvilweave/launcher-art')
local path='anvilweave.ui/launcher'
local watch=reqscript('internal/anvilweave/compat-watch')
local prefs,atlas,blocked,changed
local bounds=setmetatable({},{__mode='k'})
local function reset()
    release()
    prefs,atlas,blocked,changed=nil,nil,false,false
end
events.on_state('anvilweave_launcher',function(event)
    if event=='map_loaded' or event=='map_unloaded' or event=='world_unloaded' then reset() end
end)

local function read()
    if prefs then return prefs end
    if not hosts.in_fortress() or not site.loaded() then return end
    local ok,value=pcall(data.read,path,{})
    if not ok or type(value)~='table' or
            (value.shown~=nil and type(value.shown)~='boolean') or
            (value.badge~=nil and type(value.badge)~='boolean') then
        prefs={shown=true,badge=false,invalid=true}
    else
        prefs={shown=value.shown~=false,badge=value.badge~=false}
    end
    return prefs
end

function settings()
    local p=read()
    return {shown=p and p.shown or false,badge=p and p.badge or false}
end

function set(key,value)
    if (key~='shown' and key~='badge') or type(value)~='boolean' then return nil,'Invalid icon setting.' end
    local p=read()
    if not p or p.invalid then return nil,'Cannot read fortress icon settings.' end
    if p[key]==value then return true end
    local next_prefs=settings()
    next_prefs[key]=value
    local ok,err=pcall(data.write,path,next_prefs)
    if not ok then return nil,tostring(err) end
    prefs=next_prefs
    if not prefs.shown then release() end
    blocked,changed=false,false
    return true
end

local function in_default(screens)
    if type(screens)=='string' then
        return screens=='dwarfmode' or screens=='dwarfmode/Default' or screens=='all'
    end
    if type(screens)=='table' then
        for _,screen in ipairs(screens) do if in_default(screen) then return true end end
    end
    return false
end

-- Reserve the AW anchor before assigning positions to other small toolbar
-- buttons. Keep both DFHack's config and the player's original frame intact.
local moved={}
local spare
local function owns(peer,record)
    local f=peer.frame
    return f==record.frame and f.l==record.x and f.t==record.y
        and not f.r and not f.b and f.w==record.original.w and f.h==record.original.h
end

local function relayout(peer,frame)
    local previous=peer.frame
    peer.frame=frame
    if pcall(peer.updateLayout,peer) then return true end
    -- A third party widget may have its own layout requirements.
    peer.frame=previous
    pcall(peer.updateLayout,peer)
end

function release()
    spare=nil
    bounds=setmetatable({},{__mode='k'})
    for peer,record in pairs(moved) do
        if owns(peer,record) then relayout(peer,record.original) end
        moved[peer]=nil
    end
end

-- DFHack and other overlays can mutate a frame in place. Cache only the
-- geometry, checking every input to compute_frame_rect on each observation.
-- Weak keys allow a replaced frame to disappear without waiting for unload.
local function rect(compute,parent,f)
    local w,h=parent.width,parent.height
    if not f then return compute(w,h,f,0,0) end
    local hit=bounds[f]
    if hit and hit.compute==compute and hit.width==w and hit.height==h
            and hit.l==f.l and hit.r==f.r and hit.t==f.t and hit.b==f.b
            and hit.w==f.w and hit.h==f.h and hit.xalign==f.xalign and hit.yalign==f.yalign then
        return hit.rect
    end
    local r=compute(w,h,f,0,0)
    bounds[f]={compute=compute,width=w,height=h,l=f.l,r=f.r,t=f.t,b=f.b,w=f.w,h=f.h,
        xalign=f.xalign,yalign=f.yalign,rect=r}
    return r
end

local function overlaps(a,b)
    return a.x1<=b.x2 and b.x1<=a.x2 and a.y1<=b.y2 and b.y1<=a.y2
end

local function free(r,occupied)
    for _,o in ipairs(occupied) do if overlaps(r,o) then return false end end
    return true
end

local function next_slot(parent,f,occupied)
    -- Interface coordinates. Keep clear of the vanilla reports column and
    -- fortress name. Prefer the slot immediately below the AW anvil.
    for y=4,parent.height-8,4 do
        for x=9,4,-5 do
            local r={x1=x,y1=y,x2=x+f.w-1,y2=y+f.h-1}
            if r.x2<parent.width and free(r,occupied) then return r end
        end
    end
end

local function arrange(widget)
    local parent=widget.frame_parent_rect
    local overlay=host.overlay()
    local state=overlay.get_state and overlay.get_state()
    if not parent or not state then return end
    local compute=host.gui().compute_frame_rect
    local anchor=rect(compute,parent,widget.frame)
    -- Reuse only the empty space list from a completed, conflict-free
    -- update. A reentrant update must not share the current list.
    local occupied=spare or {}
    spare=nil
    occupied[1]=anchor
    local count,queue=1
    for name,entry in pairs(state.db) do
        local peer,cfg=entry.widget,state.config[name]
        if peer and peer~=widget and cfg and cfg.enabled and not peer.fullscreen and
                not peer.full_interface and in_default(peer.viewscreens) and peer.visible~=false then
            local record=moved[peer]
            -- A drag, reset or third-party reflow supersedes our temporary frame.
            if record and not owns(peer,record) then moved[peer],record=nil,nil end
            local f=record and record.original or peer.frame
            if f and f.w and f.h and f.w>0 and f.h>0 then
                local r=rect(compute,parent,f)
                if overlaps(anchor,r) and f.w<=4 and f.h<=3 and peer.updateLayout
                        and peer.frame_parent_rect and name~='hotkeys.menu' then
                    queue=queue or {}
                    queue[#queue+1]={name=name,widget=peer,frame=f}
                elseif name~='anvilweave-text.translations' or type(peer.visible)~='function' or peer.visible() then
                    count=count+1
                    occupied[count]=r
                end
            end
        end
    end
    if not queue then
        if next(moved) then
            release()
        else
            for i=1,count do occupied[i]=nil end
            spare=occupied
        end
        return
    end
    local keep={}
    -- DFHack enumerates widgets in hash order. Resolve ties consistently.
    table.sort(queue,function(a,b) return a.name<b.name end)
    for _,item in ipairs(queue) do
        local peer,f=item.widget,item.frame
        local r=next_slot(parent,f,occupied)
        if r then
            local record=moved[peer]
            if record and record.x==r.x1 and record.y==r.y1 then
                keep[peer]=true
            else
                local temp={}
                for k,v in pairs(f) do temp[k]=v end
                temp.l,temp.t,temp.r,temp.b=r.x1,r.y1,nil,nil
                if relayout(peer,temp) then
                    moved[peer]={frame=temp,original=f,x=r.x1,y=r.y1}
                    keep[peer]=true
                end
            end
            occupied[#occupied+1]=r
        end
    end
    for peer,record in pairs(moved) do
        if not keep[peer] then
            if owns(peer,record) then relayout(peer,record.original) end
            moved[peer]=nil
        end
    end
end

function update(widget)
    local p=read()
    if not p then return end
    -- Reuse the existing half-second overlay update. No new frame, game
    -- timer or IO on draw. A hidden icon still has a session reference.
    local sample
    changed,sample=watch.pending(true)
    if not p.shown then return end
    arrange(widget)
    if p.badge then
        local ok,result=pcall(registry.has_blocked,sample)
        blocked=ok and result
    end
end

-- Let DFHack skip allocating painters for a hidden button. Its update hook
-- remains active so the compatibility watch still gets its observations.
function visible()
    local p=prefs or read()
    return p and p.shown or false
end

function input(widget,keys)
    if not (keys._MOUSE_L or keys._MOUSE_R) or not visible() or
            not widget:getMousePos() or not host.input_allowed() then return false end
    if keys._MOUSE_R then
        reqscript('internal/anvilweave/launcher-menu').show()
    else
        reqscript('internal/anvilweave/manager').show('home')
    end
    return true
end

function draw(widget,dc,x,y)
    local p=prefs or read()
    if not p or not p.shown then return end
    if atlas==nil then atlas=art.resolve() or false end
    art.paint(dc,atlas,widget:getMousePos()~=nil,p.badge and blocked,p.badge and changed and not blocked,x,y)
end
