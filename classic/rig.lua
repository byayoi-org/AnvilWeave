--@ module=true
-- Local transforms on a directed, acyclic hierarchy. Offsets are expressed
-- in sixteenths of a map cell. Never cache a native unit or a pose here.
local function local_pose(rule,elapsed)
    local t=rule.track
    if not t then return rule.index,0,0 end
    local keys=t.keys
    local once=rule.play=='once'
    local time=once and math.min(elapsed,t.duration-1) or elapsed%t.duration
    for i,key in ipairs(keys) do
        if time<key.ticks then
            local nextkey=keys[i+1] or (once and key or keys[1])
            local function blend(a,b)
                return a+((b-a)*time*2+key.ticks)//(2*key.ticks)
            end
            -- Palette preparations may have shifted the first frame into
            -- the private rectangle range. Keep the same atlas stride.
            return rule.index+key.index-t.frames[1],blend(key.dx,nextkey.dx),blend(key.dy,nextkey.dy)
        end
        time=time-key.ticks
    end
    error('invalid_timeline')
end

function sample(tiles,elapsed)
    if type(elapsed)~='number' or not math.tointeger(elapsed) or elapsed<0 then elapsed=0 end
    local out={}
    local function pose(slot,depth)
        local cached=out[slot]
        if cached then return cached end
        assert(depth<=10,'cyclic_pose')
        local r=tiles[slot]
        local index,x,y=local_pose(r,elapsed)
        if r.parent and tiles[r.parent] then
            local parent=pose(r.parent,depth+1)
            x,y=x+parent.dx,y+parent.dy
        end
        local entry={index=index,dx=x,dy=y}
        out[slot]=entry
        return entry
    end
    for k in pairs(tiles) do pose(k,0) end
    return out
end
