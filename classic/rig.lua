--@ module=true
-- Authored coordinates are in sixteenths of a map cell. Each layer owns
-- its local pivot. No unit, host vector or native pointer is retained.
local function round(x) return math.floor(x+0.5) end
local function clamp(x) return math.max(25,math.min(200,x)) end
local function wrap(angle)
    local v=(angle+180)%360-180
    return v==-180 and angle>0 and 180 or v
end
local function mix(a,b,t,d) return a+((b-a)*t*2+d)//(2*d) end
function tween(a,b,t,d)
    local angle=a.angle or 0
    b.angle=wrap(angle+mix(0,wrap((b.angle or 0)-angle),t,d))
    b.scale=mix(a.scale or 100,b.scale or 100,t,d)
    b.dx,b.dy=mix(a.dx,b.dx,t,d),mix(a.dy,b.dy,t,d)
    return b
end

local function local_pose(rule,elapsed)
    local t=rule.track
    if not t then return {index=rule.index,dx=0,dy=0,angle=0,scale=100} end
    local keys=t.keys
    local once=rule.play=='once'
    local time=once and math.min(elapsed,t.duration-1) or elapsed%t.duration
    for i,key in ipairs(keys) do
        if time<key.ticks then
            local nextkey=keys[i+1] or (once and key or keys[1])
            -- The first frame may be in a compact atlas palette.
            return tween(key,{index=rule.index+key.index-t.frames[1],
                dx=nextkey.dx,dy=nextkey.dy,angle=nextkey.angle,scale=nextkey.scale},time,key.ticks)
        end
        time=time-key.ticks
    end
    error('invalid_timeline')
end

local function rotate(angle,scale,x,y)
    if angle==0 and scale==100 then return x,y end
    local a=math.rad(angle)
    local c,s=math.cos(a)*scale/100,math.sin(a)*scale/100
    -- Avoid a one-sixteenth discrepancy at exact half-steps.
    return round(x*c-y*s+1e-10),round(x*s+y*c+1e-10)
end

-- adjust works on local coordinates, before parent transforms. A planted
-- foot can opt out of vertical motion inherited from its parent.
function sample(tiles,elapsed,adjust,action_age,cues)
    if type(elapsed)~='number' or not math.tointeger(elapsed) or elapsed<0 then elapsed=0 end
    local out={}
    local function pose(slot,depth)
        local cached=out[slot]
        if cached then return cached end
        assert(depth<=10,'cyclic_pose')
        local r=tiles[slot]
        -- Separate the short phase of a strike from a full swing on a
        -- neighbouring track. Legacy and non-combat clips share one clock.
        local event=cues and cues[r.impact or r.duel]
        local clock=event and (r.phase and not r.impact and event.phase_age or event.age)
        local entry=local_pose(r,clock or not r.phase and action_age or elapsed)
        if adjust then adjust(slot,r,entry) end
        local px,py=r.px or 8,r.py or 8
        entry.px,entry.py=px,py
        if r.parent and tiles[r.parent] then
            local parent=pose(r.parent,depth+1)
            local x,y=px-parent.px,py-parent.py
            local dx,dy=rotate(parent.angle,parent.scale,x+entry.dx,y+entry.dy)
            entry.dx,entry.dy=parent.dx+dx-x,parent.dy+dy-y
            entry.angle=wrap(parent.angle+entry.angle)
            entry.scale=clamp(round(parent.scale*entry.scale/100))
        end
        if entry.planted then entry.dy=entry.planted end
        out[slot]=entry
        return entry
    end
    for k in pairs(tiles) do pose(k,0) end
    return out
end

-- A rotated sprite covers an oriented rectangle. Bound candidate cells by
-- the map view, then test both local axes too. Otherwise empty corners of
-- an AABB would suppress a neighbour's visible artwork.
function project(r,q,dx,dy)
    local px,py=r.ax*16+q.px,r.ay*16+q.py
    local x,y=q.px+q.dx+dx,q.py+q.dy+dy
    local a=math.rad(q.angle)
    local c,s=math.cos(a),math.sin(a)
    local ac,as=math.abs(c),math.abs(s)
    local w,h=r.w*8*q.scale/100,r.h*8*q.scale/100
    local u,v=(r.w*8-px)*q.scale/100,(r.h*8-py)*q.scale/100
    local cx,cy=x+u*c-v*s,y+u*s+v*c
    local ex,ey=w*ac+h*as,w*as+h*ac
    local half=(ac+as)*8-1e-8
    local function cell(i,j)
        local rx,ry=i*16,j*16
        local ox,oy=rx+8-cx,ry+8-cy
        if math.abs(ox*c+oy*s)<w+half and math.abs(oy*c-ox*s)<h+half then
            return {w=r.w,h=r.h,px=px,py=py,x=x-rx,y=y-ry,angle=q.angle,scale=q.scale}
        end
    end
    return cell,math.floor((cx-ex+1e-8)/16),math.ceil((cx+ex-1e-8)/16)-1,
        math.floor((cy-ey+1e-8)/16),math.ceil((cy+ey-1e-8)/16)-1
end
