--@ module=true
-- Timelines live in the existing overlay. No per-track timers or hidden
-- polling. A late frame samples the current pose and coalesces missed events.
local time=reqscript('internal/anvilweave/host-time')
local Timeline={}
Timeline.__index=Timeline
local options={image=true,x=true,y=true,dx=true,dy=true,frames=true,duration=true,
    loop=true,clock=true,easing=true,fade_in=true,fade_out=true,layer=true,
    resource=true,on_event=true}
local easing={
    linear=function(p) return p end,
    smooth=function(p) return p*p*(3-2*p) end,
    ease_in=function(p) return p*p end,
    ease_out=function(p) return p*(2-p) end,
}

function new(renderer,queue,active)
    return setmetatable({renderer=renderer,queue=queue,active=active},Timeline)
end

local function integer(n,min,max,default)
    if n==nil then return default end
    assert(type(n)=='number' and math.tointeger(n) and n>=min and n<=max,
        'expected animation integer in '..min..'..'..max)
    return math.tointeger(n)
end

local function sequence(src)
    if src==nil then return end
    assert(type(src)=='table' and not getmetatable(src),'expected an animation frame array')
    local copy,n={},0
    for i,tile in pairs(src) do
        assert(integer(i,1,256) and integer(tile,1,256))
        copy[i]=tile
        n=n+1
    end
    assert(n>0,'empty animation frame array')
    for i=1,n do assert(copy[i],'expected consecutive animation frames') end
    return copy
end

local function identity(self,owner,key)
    return owner.id..'/@animation/'..self.renderer.name(key)
end

local function now(t)
    if t.clock=='ticks' then return time.tick() end
    return time.milliseconds()
end

local function advance(t,stamp)
    if not t.paused then
        -- Ignore backward corrections, but cross the host's unsigned wrap.
        local delta=(stamp-t.stamp)&0xffffffff
        if delta<0x80000000 then t.elapsed=t.elapsed+delta end
    end
    t.stamp=stamp
end

local function round(v)
    if v<0 then return math.ceil(v-0.5) end
    return math.floor(v+0.5)
end

local function pose(t)
    local duration=t.duration
    local elapsed=t.loop and t.elapsed%duration or math.min(t.elapsed,duration)
    local p=elapsed/duration
    local move=easing[t.easing](p)
    local opacity=1
    if t.fade_in>0 then opacity=math.min(opacity,elapsed/t.fade_in) end
    if t.fade_out>0 then opacity=math.min(opacity,(duration-elapsed)/t.fade_out) end
    local count=t.frames and #t.frames or 1
    local frame=math.min(count,1+elapsed*count//duration)
    return {elapsed=elapsed,cycle=t.loop and t.elapsed//duration or 0,
        dx=round(t.dx*move),dy=round(t.dy*move),level=round(8*opacity),
        frame=frame,tile=t.frames and t.frames[frame],finished=elapsed==duration}
end

-- The manager pauses simulation time. Sample a private track on wall time
-- at 100 simulated ticks/s and repeat the cycle without firing callbacks.
function preview_pose(t,elapsed_ms)
    t.elapsed=(t.clock=='ticks' and elapsed_ms//10 or elapsed_ms)%t.duration
    return pose(t)
end

-- Reserve worst-case costs, so replacing an image with a larger grid never
-- invalidates a previously accepted animation or starves an existing layer.
local function capacity(renderer,owner,id,cost)
    local count,own,total,local_cost=1,1,cost,cost
    for k,e in pairs(renderer.entries) do
        if k~=id and e.animation then
            count,total=count+1,total+e.animation.cost
            if e.owner==owner then own,local_cost=own+1,local_cost+e.animation.cost end
        end
    end
    return count<=128 and own<=16 and total<=8192 and local_cost<=2048
end

function Timeline:needs_fade(owner,image)
    for _,e in pairs(self.renderer.entries) do
        local t=e.animation
        if t and e.owner==owner and t.image==image and t.fade then return true end
    end
    return false
end

function validate(name,key,opts)
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain animation options')
    for k in pairs(opts) do assert(options[k],'unknown animation option '..tostring(k)) end
    local t={key=key,image=name(opts.image),frames=sequence(opts.frames),elapsed=0,
        x=integer(opts.x,-65535,65535,0),y=integer(opts.y,-65535,65535,0),
        dx=integer(opts.dx,-65535,65535,0),dy=integer(opts.dy,-65535,65535,0),
        duration=integer(opts.duration,1,86400000,1000),clock=opts.clock,easing=opts.easing,
        loop=opts.loop,revision=0}
    if t.clock==nil then t.clock='ms' end
    if t.easing==nil then t.easing='linear' end
    assert(t.clock=='ms' or t.clock=='ticks','expected ms or ticks')
    assert(easing[t.easing],'unknown animation easing')
    assert(t.loop==nil or type(t.loop)=='boolean','expected boolean loop')
    assert(opts.on_event==nil or type(opts.on_event)=='function','expected animation callback')
    if opts.resource~=nil then name(opts.resource) end
    t.fade_in=integer(opts.fade_in,0,t.duration,0)
    t.fade_out=integer(opts.fade_out,0,t.duration,0)
    assert(t.fade_in+t.fade_out<=t.duration,'animation fades exceed duration')
    t.fade=t.fade_in+t.fade_out>0
    t.cost=t.frames and 32 or 256
    return t,integer(opts.layer,-2147483648,2147483647,0)
end

function Timeline:stop_pack(owner,key,provider)
    local e=self.renderer.entries[identity(self,owner,key)]
    if e and e.pack==provider then self:control(owner,key,'stop') end
end

function Timeline:occupied(owner,key,provider)
    local e=self.renderer.entries[identity(self,owner,key)]
    return e~=nil and e.pack~=provider
end

function Timeline:play(owner,key,opts,provider)
    if provider and self:occupied(owner,key,provider) then return false,'occupied' end
    local r=self.renderer
    local id=identity(self,owner,key)
    local t,layer=validate(r.name,key,opts)
    local e={owner=owner,id=id,key='@animation/'..key,label='animation/'..key,
        animation=t,pack=provider,layer=layer,resource=opts.resource,
        frames=0,fallbacks=0,is_render=true}
    if not capacity(r,owner,id,t.cost) then return false,'animation_limit' end
    if t.fade then
        local ok,why=r.assets:prepare_fade(owner,t.image)
        if not ok then return false,why end
    end
    if opts.on_event then
        t.callback={owner=owner,label=e.label..'/event',is_render=true,fn=opts.on_event}
    end
    t.stamp=now(t)
    e.fn=function(f)
        advance(t,now(t))
        t.pending=pose(t)
        if t.pending.level>0 then self.queue(f,t,t.pending) end
    end
    r.entries[id],r.order=e,nil
    return true
end

local function detach(r,e)
    if r.entries[e.id]==e then r.entries[e.id],r.order=nil,nil end
end

function Timeline:control(owner,key,action,value)
    local r=self.renderer
    local e=r.entries[identity(self,owner,key)]
    if not e then return false end
    if action=='stop' then detach(r,e) return true end
    if not e.fn then return false end
    local t=e.animation
    if action=='seek' then
        local elapsed=assert(integer(value,0,t.duration),'expected animation position')
        t.elapsed,t.stamp=elapsed,now(t)
        t.previous=nil
        t.seeking=true
    else
        local paused=action=='pause'
        if (not not t.paused)==paused then return false end
        advance(t,now(t))
        t.paused=paused
    end
    t.revision=t.revision+1
    return true
end

local function snapshot(e,p)
    local t=e.animation
    return {owner=e.owner.id,key=t.key,image=t.image,clock=t.clock,duration=t.duration,
        elapsed=p.elapsed,cycle=p.cycle,frame=p.frame,tile=p.tile,loop=not not t.loop,
        x=t.x,y=t.y,dx=p.dx,dy=p.dy,opacity=p.level/8}
end

-- Called only for a layer that was actually committed. Dispatch later, so
-- user code can start a successor without touching a half-committed frame.
function Timeline:commit(e,events)
    local t=e.animation
    local p,prev=t.pending,t.previous
    local kind
    if p.finished then kind='finish'
    elseif t.seeking then kind='seek'
    elseif not prev then kind='start'
    elseif p.cycle~=prev.cycle then kind='loop'
    elseif p.frame~=prev.frame then kind='frame' end
    t.previous,t.pending,t.seeking=p,nil,nil
    if not kind or not (t.callback or p.finished) then return end
    local ev=snapshot(e,p)
    ev.kind,ev.loops=kind,prev and math.max(0,p.cycle-prev.cycle) or 0
    events[#events+1]={entry=e,event=ev,revision=t.revision,finished=p.finished}
end

function Timeline:dispatch(events)
    local r=self.renderer
    for _,item in ipairs(events) do
        local e=item.entry
        local t=e.animation
        if r.ready() and self.active(r,e) and t.revision==item.revision then
            if t.callback then
                local ok,why=r.invoke(t.callback,item.event)
                if not ok then e.fn,e.last_error=nil,why:sub(1,1024) end
            end
            if e.fn and item.finished and t.revision==item.revision then detach(r,e) end
        end
    end
end

function Timeline:report(id)
    local r=self.renderer
    if id~=nil then r.name(id) end
    local rows={}
    for _,e in pairs(r.entries) do
        local t=e.animation
        if t and (not id or id==e.owner.id) then
            local row=snapshot(e,pose(t))
            row.state=not e.fn and 'failed' or t.paused and 'paused'
                or self.active(r,e) and 'playing' or 'waiting'
            row.layer,row.resource,row.last_error=e.layer,e.resource,e.last_error
            row.draws,row.fallbacks=e.frames,e.fallbacks
            rows[#rows+1]=row
        end
    end
    table.sort(rows,function(a,b)
        if a.owner~=b.owner then return a.owner<b.owner end
        return a.key<b.key
    end)
    return rows
end
