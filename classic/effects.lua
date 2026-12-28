--@ module=true
-- Independent format 10 effect channel. All positions and clocks are
-- observations, never writes to DF. No native pointer survives a callback.
local root='internal/anvilweave/'
local events={'wound','parry','block','dodge','strike','shot','attack'}
local known={}
for _,k in ipairs(events) do known[k]=true end
local styles={still=true,burst=true,ring=true,rise=true,glow=true}
local bounds={track={1,4},delay={0,15},life={1,16},count={1,8},reach={1,3},radius={1,4},alpha={1,255}}

function parse(key)
    local body=type(key)=='string' and key:match('^effect%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([%w_]+)$')
        if not k or r[k] then return end
        if k=='event' then
            if not known[v] then return end
        elseif k=='flow' then
            if not v:match('^[A-Z][a-zA-Z0-9_]*$') or v=='NONE' then return end
        elseif k=='spell' then
            if #v>48 or not v:match('^[A-Z][A-Z0-9_]*$') then return end
        elseif k=='style' then
            if not styles[v] then return end
        elseif k=='occlude' then
            if v~='walls' then return end
        elseif k=='front' then
            if v~='new' and v~='edge' then return end
        elseif bounds[k] then
            if not v:match('^%d+$') or v:match('^0%d') then return end
            v=tonumber(v)
            if not v or v<bounds[k][1] or v>bounds[k][2] then return end
        else return end
        r[k]=v
    end
    if (r.event and 1 or 0)+(r.flow and 1 or 0)+(r.spell and 1 or 0)~=1 then return end
    if r.front and r.flow~='Fire' and r.flow~='Dragonfire' then return end
    r.style=r.style or 'still'
    if r.style~='glow' and (r.radius or r.occlude) then return end
    if r.style=='still' or r.style=='glow' then
        if r.count or r.reach then return end
        r.count=1
        if r.style=='glow' then
            r.radius,r.life,r.alpha=r.radius or 2,r.life or 8,r.alpha or 96
        else
            -- Unscheduled 0.18 stills follow a live cue for its whole duration.
            r.follow=not r.life and not r.delay and not r.spell and r.front~='new'
            r.life=r.life or 1
        end
    else
        if r.life==1 then return end
        r.count,r.life=r.count or 4,r.life or 4
    end
    r.track,r.delay,r.alpha=r.track or 1,r.delay or 0,r.alpha or 255
    if r.delay+r.life>16 then return end
    return r
end

local function uint(n)
    return type(n)=='number' and n>=0 and n<=2147483647 and math.tointeger(n)~=nil
end
local function off(b) return b==false or b==0 end
local function inside(v,x,y,z)
    return z==v.z and uint(x) and uint(y) and x<65536 and y<65536
        and x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2
end
local function shown(block,x,y)
    return block and off(block.designation[x%16][y%16].hidden)
end

local function round(n) return math.floor(n+.5) end
-- Bake offsets in sixteenths. Old rules stay in a single source cell.
-- A moving sprite is split only at presentation, preserving the native
-- renderer's independent camera, mouse and HUD mask on every fragment.
local function split(n)
    local cell=n<0 and -((-n)//16) or n//16
    return cell,n-cell*16
end

local function particles(rule,opacity)
    local phases={}
    local base=round(opacity*rule.alpha/255)
    for age=0,rule.life-1 do
        local u=(age+1)/rule.life
        local p={opacity=round(base*(rule.life-age)/rule.life)}
        if rule.style=='still' then
            p.opacity=base
            p[1]={0,0,0,0}
        elseif rule.style=='glow' then
            p.opacity=base*(3+math.cos(2*math.pi*age/rule.life))/4
        else
            local reach=rule.reach
            for i=0,rule.count-1 do
                local theta=2*math.pi*i/rule.count
                local x,y
                if rule.style=='rise' then
                    x=round(4*(reach or 1)*math.sin(theta+u*math.pi))
                    y=round(reach and (-16*reach*u+2*math.cos(theta)*(1-u))
                        or (3-9*u+1.5*math.cos(theta)))
                else
                    local radius=(reach and 16*reach or 6)*u
                    if rule.style=='ring' then
                        radius,theta=reach and reach*(8+8*u) or 5+u,theta+u*math.pi/2
                    end
                    x,y=round(radius*math.cos(theta)),round(radius*math.sin(theta))
                end
                local tx,dx=split(x)
                local ty,dy=split(y)
                p[i+1]={tx,ty,dx,dy}
            end
        end
        phases[age]=p
    end
    return phases
end

-- Per-callback cache, including negative results. No designation, block or
-- native reference is kept in the flow history or in retained commands.
local function visibility(host,v,walls)
    local cache={}
    local function read(x,y)
        local b=host.tile_block(x,y,v.z)
        if not shown(b,x,y) then return false end
        if not walls then return true end
        local t=b.tiletype[x%16][y%16]
        local kind=df.tiletype_shape[df.tiletype.attrs[t].shape]
        return type(kind)=='string' and kind~='WALL' and kind~='NONE'
    end
    return function(x,y)
        if not inside(v,x,y,v.z) then return false end
        local k=x*65536+y
        if cache[k]==nil then
            local ok,value=pcall(read,x,y)
            cache[k]=ok and value or false
        end
        return cache[k]
    end
end

-- Supercover from source to the destination cell. A diagonal may not leak
-- around an unrevealed corner, even when the particle moves several cells
-- per tick. The maximum distance is four cells.
local function path(visible,x,y,dx,dy)
    local sx,sy=dx<0 and -1 or 1,dy<0 and -1 or 1
    local w,h=math.abs(dx),math.abs(dy)
    local i,j=0,0
    while i<w or j<h do
        local delta=(2*i+1)*h-(2*j+1)*w
        if delta==0 and not (visible(x+sx,y) and visible(x,y+sy)) then return false end
        if delta<=0 then i=i+1;x=x+sx end
        if delta>=0 then j=j+1;y=y+sy end
        if not visible(x,y) then return false end
    end
    return true
end

local function clip(visible,x,y,p)
    local tx,ty,dx,dy=p[1],p[2],p[3],p[4]
    if not path(visible,x,y,tx,ty) then return end
    local nx,ny=tx+(dx<0 and -1 or 1),ty+(dy<0 and -1 or 1)
    local a=dx~=0 and path(visible,x,y,nx,ty)
    local b=dy~=0 and path(visible,x,y,tx,ny)
    local c=a and b and path(visible,x,y,nx,ny)
    return (a and 0 or 1)+(b and 0 or 2)+(c and 0 or 4)
end


-- One source per cell. Priorities do not depend on map iteration order.
local function claim(cells,x,y,r,age,id,weight)
    local key=x*65536+y
    local old=cells[key]
    if old then
        if old.r.priority>r.priority then return end
        if old.r.priority==r.priority then
            if old.weight>weight then return end
            if old.weight==weight then
                if r.spell then
                    if old.id>=id then return end
                elseif old.r.order<=r.order then return end
            end
        end
    end
    cells[key]={x=x,y=y,r=r,age=age,id=id,weight=weight}
    return cells[key]
end

local function record(map,x,y,level)
    local key=x*65536+y
    local old=map[key]
    if old then old.weight=math.max(old.weight,level)
    else map[key]={x=x,y=y,weight=level} end
end

local function flow_sample(maps,block,f,bx,by,v)
    local map=maps[f.type]
    if not map or not off(f.flags.DEAD) then return end
    local p=f.pos
    local x,y=p.x,p.y
    if not inside(v,x,y,p.z) or x//16~=bx or y//16~=by or not shown(block,x,y) then return end
    local level=f.density
    if uint(level) and level>0 then record(map,x,y,level) end
end

local function ground_fire(map,f,v,visible)
    local p=f.pos
    if uint(f.timer) and f.timer>0 and inside(v,p.x,p.y,p.z) and visible(p.x,p.y) then
        record(map,p.x,p.y,100)
    end
end
local neighbours={{0,-1},{1,0},{0,1},{-1,0}}
local function scan_flows(host,v,flows,tick,previous,visible)
    local cells,maps,next_state={},{},{}
    for k in pairs(flows) do maps[k]={} end
    local x1,x2,y1,y2=math.max(0,v.x1)//16,v.x2//16,math.max(0,v.y1)//16,v.y2//16
    if (x2-x1+1)*(y2-y1+1)>1024 then return {},{} end
    local total=0
    for bx=x1,x2 do
        for by=y1,y2 do
            local block=host.tile_block(bx*16,by*16,v.z)
            local list=block and block.flows
            if list then
                total=total+#list
                if total>8192 then return {},{} end
                for _,f in ipairs(list) do pcall(flow_sample,maps,block,f,bx,by,v) end
            end
        end
    end
    -- Some hosts report burning ground separately from airborne Fire.
    -- Merge coincident records before calculating the fire perimeter.
    local fire=maps[df.flow_type.Fire]
    if fire then
        local ok,list=pcall(function()return df.global.world.event.fires end)
        if ok and list and #list<=8192 then
            for _,f in ipairs(list) do pcall(ground_fire,fire,f,v,visible) end
        end
    end
    for k,map in pairs(maps) do
        local r=flows[k]
        local prior=previous[k]
        if not tick or not prior or prior.z~=v.z or tick<prior.tick or tick>prior.tick+1 then prior=nil end
        local state
        if r.front and tick then
            state={tick=tick,z=v.z,open={},first={}}
            next_state[k]=state
        end
        for key,p in pairs(map) do
            if state then
                -- Only a known, revealed, previously empty neighbour of a
                -- flame can become a new front. Entering the viewport or
                -- resuming after a skipped tick never fabricates a spread.
                local since=prior and prior.first[key]
                if not since and prior and tick==prior.tick+1 and prior.open[key] then since=tick end
                if since and tick-since<r.life then state.first[key]=since end
                for _,d in ipairs(neighbours) do
                    local x,y=p.x+d[1],p.y+d[2]
                    local adjacent=x*65536+y
                    if not map[adjacent] and visible(x,y) then
                        state.open[adjacent]=true
                        p.edge=true
                    end
                end
                p.since=state.first[key]
            end
            if (tick or r.follow) and (r.any or (p.edge and r.edge) or (p.since and r.fresh)) then
                local cell=claim(cells,p.x,p.y,r,(tick or 0)%r.life,'f'..r.order..'.'..key,p.weight)
                if cell then
                    cell.edge,cell.fresh,cell.no_clock=p.edge,p.since and tick-p.since,not tick
                end
            end
        end
    end
    return cells,next_state
end


local function consecutive(old,s)
    if old and old.z==s.z then
        local dt=s.tick-old.tick
        if dt>=0 and dt<=1 and math.abs(s.x-old.x)<=dt and math.abs(s.y-old.y)<=dt then return old end
    end
end

local function cue_for(cues,k)
    if k=='strike' then
        local a=cues.attack
        if a and a.kind=='attack' and a.phase=='strike' then return a,a.phase_age end
    elseif k=='shot' or k=='attack' then
        local a=cues.attack
        if a and a.kind==(k=='shot' and 'shoot' or 'attack') then return a,a.age end
    else
        local a=cues[k]
        if a then return a,a.age end
    end
end

local function observe_actor(host,v,owners,u)
    local x,y,z=host.unit_position(u)
    if not inside(v,x,y,z) or not uint(u.id) or host.is_active(u)~=true or host.is_alive(u)~=true
        or not off(u.flags1.caged) or dfhack.units.isVisible(u)~=true
        or not shown(host.tile_block(x,y,z),x,y) then return end
    local key=x*65536+y
    local rank=host.is_citizen(u)==true and 4 or 3
    local old=owners[key]
    if not old or rank>old.rank or rank==old.rank and u.id<old.id then
        owners[key]={x=x,y=y,id=u.id,rank=rank,index={unit=u}}
    end
end

local function scan_actors(host,observer,v,tick,want,rules,prior,cells)
    local owners,state={},{}
    local roster=df.global.world.units.active
    if #roster>32768 then return {} end
    for _,u in ipairs(roster) do pcall(observe_actor,host,v,owners,u) end
    for _,c in pairs(owners) do state[c.id]={x=c.x,y=c.y,z=v.z,tick=tick} end
    observer.observe(owners,state,prior,want,consecutive)
    for id,s in pairs(state) do
        local old=consecutive(prior[id],s)
        local burst
        for _,key in ipairs(events) do
            local r=rules[key]
            if r and s.cues then
                local cue,age=cue_for(s.cues,key)
                if cue and (r.follow or age<r.life) then
                    burst={r=r,since=tick-age,id='u'..id..'.'..r.order..'.'..cue.id,other=cue.other}
                    break
                end
            end
        end
        -- The tail of a single burst may outlive its action, but never
        -- follows a missing or displaced actor, nor survives a discontinuity.
        if not burst and old and old.x==s.x and old.y==s.y then
            local last=old.burst
            if last and tick-last.since<last.r.life
                and (not last.other or state[last.other]) then
                burst={r=last.r,since=last.since,id=last.id,other=last.other,tail=true}
            end
        end
        if burst then
            s.burst=burst
            local cell=claim(cells,s.x,s.y,burst.r,tick-burst.since,burst.id,0)
            if cell then cell.tail=burst.tail end
        end
    end
    return state
end

local function scan_signals(host,v,tick,provider,spells,cells)
    local list=provider(v,tick)
    if type(list)~='table' or #list>4096 then return end
    local seen={}
    for _,p in ipairs(list) do
        if type(p)=='table' and uint(p.id) then
            if seen[p.id] then return end
            seen[p.id]=true
        end
    end
    for _,p in ipairs(list) do
        local r=type(p)=='table' and spells[p.token]
        if r and uint(p.id) and uint(p.age) and p.age<r.life and inside(v,p.x,p.y,p.z)
            and shown(host.tile_block(p.x,p.y,p.z),p.x,p.y) then
            claim(cells,p.x,p.y,r,p.age,p.id,-p.age)
        end
    end
end

-- Shared radial weights, independent of the per-track animation period.
local discs={}
local function disc(r)
    if not discs[r] then
        local d={}
        for x=-r,r do for y=-r,r do
            local m=x*x+y*y
            if m<=r*r then d[#d+1]={x,y,1-math.sqrt(m)/(r+1)} end
        end end
        discs[r]=d
    end
    return discs[r]
end

local function active(cell,r)
    if r.front=='edge' and not cell.edge then return end
    if r.front=='new' and not cell.fresh then return end
    if r.follow then
        if not cell.tail then return r.phases[0] end
    elseif not cell.no_clock then
        local age=r.front=='new' and cell.fresh or cell.age
        return r.phases[age-r.delay]
    end
end

local function draw(cells,last,z,layer,visible,unobstructed)
    local order={}
    for k in pairs(cells) do order[#order+1]=k end
    -- Admission is stable even with a crowded view. Explicit requests
    -- precede actor cues, then ambient flow, then the merged light field.
    table.sort(order,function(a,b)
        local p,q=cells[a].r.priority,cells[b].r.priority
        if p~=q then return p>q end
        return a<b
    end)
    local current,edits,removed,lights={},{},{},{}
    local budget,checks=32768,32768
    local function emit(id,group,r,x,y,alpha,dx,dy,cut,i)
        local prev=last[id]
        if not prev or prev.x~=x or prev.y~=y or prev.z~=z or prev.rule~=r.order
                or prev.opacity~=alpha or prev.dx~=dx or prev.dy~=dy or prev.cut~=cut then
            local t={id=id,variant_id=group,x=x,y=y,z=z,atlas='art',index=r.index,fx_track=r.track,
                layer=layer,opacity=alpha,dx=dx,dy=dy,cut=cut,glow=r.style=='glow',
                trail_age=i and (9-i)/8 or nil}
            edits[#edits+1]=t
            -- patterns.prepare may replace t.index with a variant.
            current[id]={x=x,y=y,z=z,rule=r.order,opacity=alpha,dx=dx,dy=dy,cut=cut}
        else current[id]=prev end
    end
    for j=1,math.min(#order,4096) do
        local cell=cells[order[j]]
        local x,y=cell.x,cell.y
        local group=cell.r.spell and 's'..cell.id or cell.id
        for _,r in ipairs(cell.r.tracks) do
            local phase=active(cell,r)
            if phase and phase.opacity>0 then
                if r.style=='glow' then
                    local offsets=disc(r.radius)
                    local pass=r.occlude and unobstructed or visible
                    if checks>=#offsets then
                        checks=checks-#offsets
                        for _,p in ipairs(offsets) do
                            local tx,ty=x+p[1],y+p[2]
                            local key=(r.track*65536+tx)*65536+ty
                            local light=lights[key]
                            local alpha=round(phase.opacity*p[3])
                            if alpha>0 and (not light or light.alpha<alpha)
                                    and (not r.occlude or pass(x,y)) and path(pass,x,y,p[1],p[2]) then
                                lights[key]={x=tx,y=ty,alpha=alpha,r=r}
                            end
                        end
                    end
                else
                    -- Bound the actual output of the native split primitive
                    -- even when every particle intersects four cells.
                    local cost=r.count*(r.reach and 4 or 1)
                    if cost<=budget then
                        budget=budget-cost
                        local prefix=group..(r.track==1 and '.' or '.t'..r.track..'.')
                        for i,p in ipairs(phase) do
                            local cut
                            if r.reach then cut=clip(visible,x,y,p) else cut=7 end
                            if cut then emit(prefix..i,group,r,x+p[1],y+p[2],phase.opacity,p[3],p[4],cut,
                                r.style~='still' and i or nil) end
                        end
                    end
                end
            end
        end
    end
    local keys={}
    for k in pairs(lights) do keys[#keys+1]=k end
    table.sort(keys)
    for i=1,math.min(#keys,budget) do
        local k=keys[i]
        local q=lights[k]
        local id='g'..k
        emit(id,id,q.r,q.x,q.y,q.alpha,0,0,7)
    end
    for id in pairs(last) do if not current[id] then removed[#removed+1]=id end end
    if #edits>0 or #removed>0 then return current,edits,removed end
    return current
end


function compile(spec)
    local lines,keys=spec.lines or {},{}
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time').tick
    local flows,actors,spells,want={},{},{},{}
    local check_walls=false
    for i,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        local dest,name
        if r.flow then
            local ok,k=pcall(function()return df.flow_type[r.flow]end)
            if not ok or not uint(k) or df.flow_type[k]~=r.flow then return nil,'unknown_rule',key end
            dest,name,r.priority=flows,k,1
        elseif r.event then
            dest,name,r.priority=actors,r.event,2
            if name=='attack' or name=='strike' or name=='shot' then want.duel=true
            else want[name]=true end
        else dest,name,r.priority=spells,r.spell,3 end
        local source=dest[name]
        if not source then
            source={order=i,priority=r.priority,spell=r.spell,life=0,tracks={}}
            dest[name]=source
        end
        for _,track in ipairs(source.tracks) do
            if track.track==r.track then return nil,'duplicate_condition',key end
        end
        if r.occlude then check_walls=true end
        r.index,r.order=spec.rules[key],i
        r.phases=particles(r,spec.opacity or 255)
        source.tracks[#source.tracks+1]=r
        source.life=math.max(source.life,r.delay+r.life)
        if r.follow then source.follow=true end
        if r.front then
            source.front=true
            if r.front=='edge' then source.edge=true else source.fresh=true end
        else source.any=true end
    end

    want.actions=want.duel or want.parry or want.block or want.dodge
    local observer=next(actors) and reqscript(root..'ascii-v1/encounter')
    local prior,last,history={},{},{}
    return function(view)
        local ok,tick=pcall(clock)
        if not ok or not uint(tick) then tick=nil end
        local cells={}
        local visible=visibility(host,view)
        if next(flows) then
            local valid,res,state=pcall(scan_flows,host,view,flows,tick,history,visible)
            if valid then cells,history=res,state else history={} end
        end
        if observer and tick then
            local valid,res=pcall(scan_actors,host,observer,view,tick,want,actors,prior,cells)
            prior=valid and res or {}
        else prior={} end
        if spec.signals and next(spells) and tick then
            pcall(scan_signals,host,view,tick,spec.signals,spells,cells)
        end
        local clear=check_walls and visibility(host,view,true)
        local current,edits,removed=draw(cells,last,view.z,spec.layer or 0,visible,clear)
        last=current
        return edits,removed
    end
end
