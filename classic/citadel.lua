--@ module=true
-- Format 10. Read the current map only. No pointers escape the current projection.
local function set(words)
    local t={}
    for w in words:gmatch('%S+') do t[w]=true end
    return t
end
local fronts=set('Workshop Furnace TradeDepot RoadDirt RoadPaved FarmPlot')
local gates=set('Floodgate Door Hatch')
local moving=set('opening closing raising lowering')
local directions={Up='N',Right='E',Down='S',Left='W',Retracting='R'}
local stairs={U='up',D='down',B='both'}
local wall={W=true,F=true}
local fields={
    wall={'mask'},battlement={'mask'},deck={'mask'},shade={'area','mask'},stair={'type'},storey={'part'},
    facade={'type','size'},gate={'type','state'},lever={'state'},link={'state'},lift={'direction','state'},
}
local options={stair=set('up down both'),storey=set('base middle top'),lever=set('0 1'),link=set('linked moving')}
local function uint(n) return type(n)=='number' and math.tointeger(n) and n>=0 end
local function off(f) return f==false or f==0 end
local function on(f) return f==true or f==1 end
local function key(x,y) return x*65536+y end

function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^citadel%[([^%[%]]+)%]$')
    if not body then return end
    local r,count={},0
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
        count=count+1
    end
    local f=fields[r.kind]
    if not f or not r[f[1]] or f[2] and not r[f[2]] or count~=#f+(r.alpha and 2 or 1) then return end
    local a,b=r[f[1]],r[f[2]]
    if r.mask then
        if not (r.mask=='0' or r.mask:match('^[1-9]%d?$')) or tonumber(r.mask)>15 then return end
        if r.kind=='shade' and (b=='0' or a~='indoor' and a~='outdoor') then return end
    elseif r.kind=='facade' then
        local w,h=b:match('^([1-9]%d?)x([1-9]%d?)$')
        if not fronts[a] or not w or tonumber(w)>32 or tonumber(h)>32 then return end
        r.w,r.h=tonumber(w),tonumber(h)
    elseif r.kind=='gate' then
        if not gates[a] or b~='open' and b~='closed' and
            not (a=='Floodgate' and (b=='opening' or b=='closing')) then return end
    elseif r.kind=='lift' then
        if not a:match('^[NESWR]$') or b~='raising' and b~='lowering'
            and not (a~='R' and b=='raised') then return end
    elseif not options[r.kind][a] then return end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or (r.kind=='shade' and (a=='indoor' and 100 or 140) or 255)
    if r.alpha>255 then return end
    r.key=b and a..'/'..b or a
    r.animated=moving[r.state] or r.state=='moving'
    return r
end

local function index(spec)
    local out,names,lines={},{},spec.lines or {}
    for name in pairs(spec.rules) do names[#names+1]=name end
    table.sort(names,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,name in ipairs(names) do
        local r=parse(name)
        if not r or spec.format~=10 then return nil,'unknown_rule',name end
        local n=spec.rules[name]
        if r.w then
            local c=spec.columns
            if not uint(c) or c<r.w or c>65536 or not uint(n) or n%c+r.w>c or n+(r.h-1)*c+r.w-1>65535 then
                return nil,'rectangle_bounds',name
            end
        end
        local list=out[r.kind] or {}
        if list[r.key] then return nil,'duplicate_condition',name end
        list[r.key]={index=spec.selectors and spec.selectors[name] or n,
            opacity=((spec.opacity or 255)*r.alpha+127)//255}
        out[r.kind]=list
    end
    return out
end

-- A wall can cast shade without joining a constructed parapet.
local forms={STAIR_UP='U',STAIR_DOWN='D',STAIR_UPDOWN='B',FORTIFICATION='F',
    EMPTY='x',RAMP_TOP='x',RAMP='p',BROOK_TOP='p',BOULDER='.',PEBBLES='.',FLOOR='.'}
local function classify(cache,tt)
    if cache[tt]==nil then
        local a=df.tiletype.attrs[tt]
        local s=a and df.tiletype_shape[a.shape]
        local m=a and df.tiletype_material[a.material]
        cache[tt]=m and m~='TREE' and df.tiletype[tt]~='Fire' and (s=='WALL' and (m=='CONSTRUCTION' and 'W' or 'r') or forms[s]) or false
    end
    return cache[tt]
end

local function survey(host,v,w,h,d)
    local lo,hi=math.max(0,v.x1-1),math.min(w-1,v.x2+1)
    local top,bot=math.max(0,v.y1-1),math.min(h-1,v.y2+1)
    local grid,cache,fire,shade,blocks={},{},{},{},{}
    local fires=df.global.world.event.fires
    if #fires>65536 then return end
    for _,f in ipairs(fires) do
        local p=f.pos
        if f.timer>0 and math.abs(v.z-p.z)<=1 then fire[(p.z<<32)|key(p.x,p.y)]=true end
    end
    local area={x1=lo,x2=hi,y1=top,y2=bot,z=v.z}
    for bx=lo//16,hi//16 do for by=top//16,bot//16 do
        local b=host.tile_block(16*bx,16*by,v.z)
        if b then
            local y0,y1=math.max(top,by*16),math.min(bot,by*16+15)
            for x=math.max(lo,bx*16),math.min(hi,bx*16+15) do
                local ds,os,ts=b.designation[x%16],b.occupancy[x%16],b.tiletype[x%16]
                for y=y0,y1 do
                    local j,k=y%16,key(x,y)
                    local t=ds[j]
                    if off(t.hidden) and not fire[(v.z<<32)|k] then
                        local s=classify(cache,ts[j])
                        if t.flow_size>0 and df.tiletype[ts[j]]~='Fire' and df.tiletype_material[df.tiletype.attrs[ts[j]].material]~='TREE' then s='x' end
                        if s=='.' then
                            local o=os[j]
                            s=o.building==0 and off(o.item) and (on(t.outside) and 'o' or off(t.outside) and 'i') or 'p'
                        end
                        if s then grid[k]=s end
                        if wall[s] or s=='r' then shade[k]=true end
                    end
                end
            end
        end
    end end
    -- Adjacent Z levels are sampled only at visible stairs and wall segments.
    local function vertical(x,y,z,k)
        if z<0 or z>=d or fire[(z<<32)|k] then return end
        local n=(z<<32)|key(x//16,y//16)
        if blocks[n]==nil then blocks[n]=host.tile_block(x,y,z) or false end
        local b=blocks[n]
        if not b then return end
        local des=b.designation[x%16][y%16]
        if off(des.hidden) and des.flow_size==0 then return classify(cache,b.tiletype[x%16][y%16]) end
    end
    return grid,shade,area,vertical
end

local function motion(a,b,rest,first,second)
    if on(a) and off(b) then return first end
    if off(a) and on(b) then return second end
    if off(a) and off(b) then return rest end
end

local function device(b,t)
    if t=='Bridge' then
        local g=b.gate_flags
        local dir=directions[df.building_bridgest.T_direction[b.direction]]
        if dir and off(g.collapsing) and on(g.has_support) then
            return motion(g.raising,g.lowering,on(g.raised) and 'raised' or off(g.raised) and 'down','raising','lowering'),dir
        end
    elseif t=='Floodgate' then
        local g=b.gate_flags
        return motion(g.opening,g.closing,on(g.closed) and 'closed' or off(g.closed) and 'open','opening','closing')
    elseif t=='Door' or t=='Hatch' then
        local c=b.door_flags.closed
        return on(c) and 'closed' or off(c) and 'open'
    elseif t=='Lever' and (b.state==0 or b.state==1) then
        return tostring(b.state)
    end
end

local function hinge(s,x,y)
    return s.dir=='N' and y==s.y1 or s.dir=='E' and x==s.x2 or
        s.dir=='S' and y==s.y2 or s.dir=='W' and x==s.x1
end
local function record(b,t)
    local state,dir=device(b,t)
    if not state and not fronts[t] then return end
    local x,y=(b.x1+b.x2)//2,(b.y1+b.y2)//2
    if state=='raised' then
        if dir=='W' then x=b.x1 elseif dir=='E' then x=b.x2
        elseif dir=='S' then y=b.y2 elseif dir=='N' then y=b.y1 end
    end
    return {id=b.id,t=t,state=state,dir=dir,anchor=key(x,y),x1=b.x1,y1=b.y1,x2=b.x2,y2=b.y2,
        face=fronts[t] and t..'/'..(b.x2-b.x1+1)..'x'..(b.y2-b.y1+1)}
end

-- Check both physical mechanisms and both references. A lever setting alone
-- never supplies a gate state. Omit the indicator if a reference is missing.
local function known(host,b)
    local x,y=(b.x1+b.x2)//2,(b.y1+b.y2)//2
    local block=host.tile_block(x,y,b.z)
    return block and off(block.designation[x%16][y%16].hidden)
end

local function mechanism(i)
    return i and i:getType()==df.item_type.TRAPPARTS and not on(i.flags.removed)
        and not on(i.flags.garbage_collect) and not on(i.flags.on_ground)
end

local function installed(b,i,budget)
    budget.left=budget.left-#b.contained_items
    if budget.left<0 then return false end
    for _,e in ipairs(b.contained_items) do
        if e.item==i and e.use_mode==df.building_item_role_type.PERM then return true end
    end
end

local function links(lever,sites,linked,budget,host)
    if #lever.linked_mechanisms==0 or not known(host,lever) then return end
    budget.left=budget.left-#lever.contained_items-#lever.linked_mechanisms
    if budget.left<0 then return end
    local items,refs=dfhack.items,df.general_ref_type
    local forward={}
    for _,e in ipairs(lever.contained_items) do
        if e.use_mode==df.building_item_role_type.PERM and mechanism(e.item) and items.getHolderBuilding(e.item)==lever then
            local a=items.getGeneralRef(e.item,refs.BUILDING_TRIGGERTARGET)
            local target=a and a:getBuilding()
            if target then forward[target.id]=target end
        end
    end
    for _,i in ipairs(lever.linked_mechanisms) do
        local target=items.getHolderBuilding(i)
        local s=target and sites[target.id]
        if s and s.state and s.t~='Lever' and forward[target.id]==target and known(host,target)
            and mechanism(i) and installed(target,i,budget)
            and (s.t~='Door' and s.t~='Hatch' or on(target.door_flags.operated_by_mechanisms)) then
            local back=items.getGeneralRef(i,refs.BUILDING_TRIGGER)
            if back and back:getBuilding()==lever then
                local label=moving[s.state] and 'moving' or 'linked'
                linked[s.id]=label
                if linked[lever.id]~='moving' then linked[lever.id]=label end
            end
        end
    end
end

local function structures(buildings,area,grid,shade,wires,host)
    local all=buildings.all()
    if #all>65536 then return end
    local sites,levers,members,linked={},{},{},{}
    local checks=0
    for _,b in ipairs(all) do
        local t=df.building_type[buildings.kind(b)]
        if t=='Trap' and b.trap_type==df.trap_type.Lever then t='Lever' end
        local in_view=b.z==area.z and b.x1<=area.x2 and b.x2>=area.x1 and b.y1<=area.y2 and b.y2>=area.y1
        local machine=gates[t] or t=='Bridge' or t=='Lever'
        if (machine and (in_view or wires) or fronts[t] and in_view) and uint(b.id)
            and buildings.is_actual(b) and buildings.complete(b) then
            local s=record(b,t)
            if s then
                sites[s.id]=s
                if wires and t=='Lever' then levers[#levers+1]=b end
                if in_view then
                    local solid=t=='Workshop' or t=='Furnace' or t=='TradeDepot'
                        or s.state=='closed' or s.state=='opening'
                    for x=math.max(s.x1,area.x1),math.min(s.x2,area.x2) do
                        for y=math.max(s.y1,area.y1),math.min(s.y2,area.y2) do
                            checks=checks+1
                            if checks>131072 then return end
                            local k=key(x,y)
                            local c=grid[k]
                            if (c=='p' or c=='o' or c=='i' or c=='x' and t=='Bridge') and buildings.contains(b,x,y)
                                and (t=='Bridge' or buildings.at(x,y,b.z)==b) then
                                if members[k]==nil then members[k]=s else members[k]=false end
                                if solid or s.state=='raised' and hinge(s,x,y) then shade[k]=true end
                            end
                        end
                    end
                end
            end
        end
    end
    local budget={left=16384}
    for _,l in ipairs(levers) do
        pcall(links,l,sites,linked,budget,host)
        if budget.left<0 then linked={};break end
    end
    return members,linked
end

local function mask(map,k,expected)
    local function test(n)
        local c=map[n]
        if expected==wall then return wall[c] end
        return c==expected
    end
    return (k%65536>0 and test(k-1) and 1 or 0) | (test(k+65536) and 2 or 0)
        | (k%65536<65535 and test(k+1) and 4 or 0) | (test(k-65536) and 8 or 0)
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local root='internal/anvilweave/'
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local last={}
    local function project(v)
        local w,h,d=host.dimensions()
        if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.y1)
            and uint(v.x2) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
            or v.x2>=w or v.y2>=h or v.z>=d or v.x1>v.x2 or v.y1>v.y2
            or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
        local grid,shade,area,vertical=survey(host,v,w,h,d)
        if not grid then return end
        local members,linked=structures(buildings,area,grid,shade,r.link,host)
        if not members then return end
        local active=df.global.world.units.active
        if #active>32768 then return end
        local faded={}
        local function protect(u)
            local x,y,z=host.unit_position(u)
            if z==v.z and off(u.flags1.caged) and host.is_alive(u) and host.is_active(u)
                and dfhack.units.isVisible(u) then faded[key(x,y)]=true end
        end
        for _,u in ipairs(active) do pcall(protect,u) end
        local stamps,added,n={},{},0
        local function paint(k,pass,kind,label,offset)
            local rule=r[kind] and r[kind][label]
            if not rule or rule.opacity==0 then return end
            n=n+1
            if n>32768 then error('citadel_capacity') end
            local id=(pass<<48)|(v.z<<32)|k
            local index=rule.index+(offset or 0)
            local alpha=faded[k] and pass~=2 and math.min(60,rule.opacity) or rule.opacity
            local stamp=(index<<8)|alpha
            stamps[id]=stamp
            if last[id]~=stamp then
                added[#added+1]={id='c'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',
                    index=index,layer=spec.layer or 0,citadel_pass=pass,opacity=alpha}
            end
        end
        local function draw(k,x,y,s)
            if s.face then
                if r.facade then paint(k,0,'facade',s.face,(y-s.y1)*spec.columns+x-s.x1) end
                return
            elseif s.t=='Bridge' then
                if s.state=='down' then
                    paint(k,0,'deck',tostring(mask(members,k,s)))
                elseif s.state=='raised' and not hinge(s,x,y) then return
                else paint(k,0,'lift',s.dir..'/'..s.state) end
            elseif s.t=='Lever' then paint(k,0,'lever',s.state)
            else paint(k,0,'gate',s.t..'/'..s.state) end
            if k==s.anchor and linked[s.id] then paint(k,2,'link',linked[s.id]) end
        end
        local tick=df.global.cur_year_tick
        local sun=uint(tick) and (tick%1200<600 and 9 or 3) or 0
        for k,c in pairs(grid) do
            local x,y=k//65536,k%65536
            if x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 then
                if members[k] then
                    draw(k,x,y,members[k])
                elseif wall[c] or stairs[c] then
                    if wall[c] then paint(k,0,c=='W' and 'wall' or 'battlement',tostring(mask(grid,k,wall)))
                    else paint(k,0,'stair',stairs[c]) end
                    if r.storey then
                        local a,b=vertical(x,y,v.z+1,k),vertical(x,y,v.z-1,k)
                        local up=wall[c] and wall[a] or (c=='U' or c=='B') and (a=='D' or a=='B')
                        local down=wall[c] and wall[b] or (c=='D' or c=='B') and (b=='U' or b=='B')
                        if up or down then paint(k,1,'storey',up and (down and 'middle' or 'base') or 'top') end
                    end
                elseif r.shade and (c=='i' or c=='o') and members[k]==nil then
                    local m=mask(shade,k,true) & (c=='i' and 15 or sun)
                    if m>0 then paint(k,0,'shade',(c=='i' and 'indoor/' or 'outdoor/')..m) end
                end
            end
        end
        return stamps,added
    end
    return function(v)
        local ok,now,added=pcall(project,v)
        if not ok or not now then now,added={},{} end
        local removed={}
        for id in pairs(last) do if not now[id] then removed[#removed+1]='c'..id end end
        last=now
        if #added>0 or #removed>0 then return added,removed end
    end
end
