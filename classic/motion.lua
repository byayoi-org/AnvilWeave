--@ module=true
-- Read-only visual motion for format 10. Previous and current observations
-- are adjacent, visible samples of one unit in a single provider.
local shapes={FLOOR='floor',PEBBLES='floor',BOULDER='floor',RAMP='ramp',
    STAIR_UP='stairs',STAIR_DOWN='stairs',STAIR_UPDOWN='stairs'}
local lift={0,2,4,2,0,0,0,0}
local function support(x,y,z)
    local flags=dfhack.maps.getTileFlags(x,y,z)
    if not flags or not (flags.hidden==false or flags.hidden==0) then return end
    local depth=flags.flow_size
    if type(depth)~='number' or not math.tointeger(depth) or depth<0 or depth>3 then return end
    if depth>0 and not (flags.liquid_type==false or flags.liquid_type==0) then return end
    local id=dfhack.maps.getTileType(x,y,z)
    if type(id)~='number' or not math.tointeger(id) or id<0 then return end
    local a=df.tiletype.attrs[id]
    local kind=a and df.tiletype_shape[a.shape]
    local shape=shapes[kind]
    if not shape then return end
    -- The stair symbol describes its opening. Never infer a real ascent
    -- or sample the adjacent z-level. Shallow water lowers the drawn sole.
    local rise=shape=='ramp' and 4 or kind=='STAIR_DOWN' and -2 or shape=='stairs' and 2 or 0
    return {ground=true,[shape]=true,dry=depth==0,shallow=depth>0,height=rise-depth}
end

local function stride(s,old,role)
    -- Real walking can have stationary samples between adjacent moves.
    -- Stop the lift at rest but remember which foot goes next for one cycle.
    local last=old and old.role==role and old.last_stride
    if last and last<=s.tick and s.tick-last<=#lift+1 then
        s.last_stride,s.gait=last,old.gait
    end
    if not s.move or s.move=='idle' then return end
    if not s.last_stride then
        s.gait=s.tick
    elseif s.tick-s.last_stride>1 then
        local previous=(s.last_stride-s.gait)%#lift
        s.gait=s.tick-(previous<4 and 4 or 0)
    end
    s.last_stride=s.tick
    return (s.tick-s.gait)%#lift
end

-- The maps are top-down. The slope/step values are a visual convention,
-- not a sub-tile elevation measurement or a request to move the actor.
function footfall(s,old,pose,role)
    if not s or pose~='stand' or role=='rider' or role=='passenger' then return end
    local ground=support(s.x,s.y,s.z)
    if not ground then return end
    if s.step then
        -- Interpolate over the same revealed source as the movement tween.
        local from=support(s.ox,s.oy,s.z)
        if not from then return end
        local remaining=math.max(math.abs(s.dx),math.abs(s.dy))
        local delta=from.height-ground.height
        -- The hind pair stays on the source until the centre crosses
        -- the cell boundary. Both pairs arrive together, even diagonally.
        ground.rear=ground.height+(delta*math.min(16,remaining*2)+8)//16
        ground.height=ground.height+(delta*remaining+8)//16
    end
    ground.step=stride(s,old,role)
    return ground
end

local function same_mount(p,r,item)
    return p and p.parent==r.parent and p.px==(r.px or 8) and p.py==(r.py or 8)
        and p.w==r.w and p.h==r.h and p.ax==r.ax and p.ay==r.ay
        and p.bone==r.bone and p.missing==r.missing and p.contact==r.contact
        and p.duel==r.duel and p.impact==r.impact
        and item~=false and p.item==item
end

-- The fade retains only a value snapshot of the last local pose. Interrupting
-- a transition never creates a chain of references to previous observations.
function adjust(rig,actor,blend)
    local s,old,ground=actor.state,actor.old,actor.ground
    if not s or not ground and blend==0 then return end
    if blend>0 then s.frames={} end
    local changing=old and old.role==s.role and old.since~=s.since
    return function(slot,r,q)
        if blend>0 then
            local item=actor.items and actor.items[slot]
            local p=old and old.role==s.role and old.frames and old.frames[slot]
            local start,source
            if same_mount(p,r,item) then
                if changing then start,source=s.tick,p.value
                elseif r.order==p.order then start,source=p.start,p.source end
            end
            if source and s.tick-start<blend then
                local t=s.tick-start+1
                rig.tween(source,q,t,blend+1)
                if source.index~=q.index then
                    q.from,q.mix=source.index,t/(blend+1)
                end
            else start,source=nil,nil end
            s.frames[slot]={order=r.order,parent=r.parent,px=r.px or 8,py=r.py or 8,ax=r.ax,ay=r.ay,
                w=r.w,h=r.h,bone=r.bone,missing=r.missing,contact=r.contact,item=item,duel=r.duel,impact=r.impact,
                start=start,source=source,
                value={dx=q.dx,dy=q.dy,index=q.index,angle=q.angle,scale=q.scale}}
        end
        if r.contact and ground then
            local phase=ground.step
            local up=phase and lift[(phase+(slot=='hindlegs' and 4 or 0))%8+1] or 0
            local height=slot=='hindlegs' and ground.rear or ground.height
            q.planted=q.dy-height-up
        end
    end
end

-- Keep at most four preceding samples in world coordinates. A repeated
-- render during pause updates the current point and cannot extend the trail.
local function follows(old,s)
    if not old or not old.attack or old.role~=s.role or old.attack_item~=s.attack_item then return false end
    if s.attack==old.attack then return s.action_id==old.action_id end
    return s.attack=='recover' and s.attack_kind==old.attack
end

local function mix(a,b,t)
    return math.floor(a+(b-a)*t+0.5)
end
local function arc(a,b)
    local d=(b-a+180)%360-180
    return d==-180 and b>a and 180 or d
end

function trail(actor,slot,r,q,pose,opacity,stamp)
    local s,old=actor.state,actor.old
    local item=actor.items and actor.items[slot]
    if not s or not s.attack or not item or s.attack_item~=item then return end
    local prev=follows(old,s) and old.traces and old.traces[slot]
    if prev and (prev.item~=item or prev.w~=r.w or prev.h~=r.h or prev.duel~=r.duel or prev.impact~=r.impact
        or prev.ax~=r.ax or prev.ay~=r.ay) then prev=nil end
    if prev and r.duel then
        local now,before=s.cues and s.cues[r.duel],old.cues and old.cues[r.duel]
        if not now or not before or now.since~=before.since or now.other~=before.other then prev=nil end
    end
    -- Recovery fades the attack's actual samples. It must not generate a
    -- new trail from idle motion or from a previously unseen weapon.
    local n=s.cooling and prev and prev.n or r.trail
    if not n or s.cooling and not prev then return end
    local x,y=s.x*16+(pose.dx or 0),s.y*16+(pose.dy or 0)
    local point={tick=s.tick,x=x+q.dx,y=y+q.dy,index=q.index,px=q.px,py=q.py,
        angle=q.angle,scale=q.scale,ox=s.x,oy=s.y}
    local trace={item=item,w=r.w,h=r.h,ax=r.ax,ay=r.ay,n=n,duel=r.duel,impact=r.impact}
    if not s.cooling then trace[1]=point end
    s.traces=s.traces or {}
    s.traces[slot]=trace
    if not prev then return end
    local function emit(age,p,sample,sub)
        local alpha=math.floor(opacity*(n+1-sample)/(n+1)/2+0.5)
        if alpha>0 then
            stamp(age,alpha,p.ox,p.oy,{index=p.index,px=p.px,py=p.py,
                dx=p.x-x,dy=p.y-y,angle=p.angle,scale=p.scale},sub,sample)
        end
    end
    local last=point
    for _,p in ipairs(prev) do
        local age=s.tick-p.tick
        if age>n then break end
        if age>0 then
            trace[#trace+1]=p
            local delta=arc(last.angle,p.angle)
            local aligned=p.index==last.index and p.px==last.px and p.py==last.py
            local changed=not aligned or p.x~=last.x or p.y~=last.y or delta~=0 or p.scale~=last.scale
            if changed then
                emit(age,p,age)
                -- Fill fast rotations on the short arc. ID suffixes are
                -- stable integers; only the opacity/layer age is fractional.
                if aligned and last.tick==p.tick+1 and not (s.cooling and last==point) then
                    local cuts=math.abs(delta)>120 and 2 or math.abs(delta)>60 and 1 or 0
                    for j=1,cuts do
                        local t=j/(cuts+1)
                        local angle=mix(last.angle,last.angle+delta,t)
                        if angle>180 then angle=angle-360 elseif angle< -180 then angle=angle+360 end
                        emit(age,{index=p.index,px=p.px,py=p.py,ox=p.ox,oy=p.oy,
                            x=mix(last.x,p.x,t),y=mix(last.y,p.y,t),angle=angle,
                            scale=mix(last.scale,p.scale,t)},age-1+t,j)
                    end
                end
            end
            last=p
        end
    end
end
