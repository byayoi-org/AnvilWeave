-- Exercise the actual projector and animation palette with a private, simulated
-- three-level map. No game process, save, network or third-party mod is needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,mid,clear,place,_,attach,dirs=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
local function extend(t,names)
    for name in names:gmatch('%S+') do
        if not t[name] then t[#t+1]=name;t[name]=#t end
    end
    return t
end
extend(df.tiletype_shape,'FORTIFICATION STAIR_UP STAIR_DOWN STAIR_UPDOWN EMPTY RAMP_TOP PEBBLES BOULDER')
extend(df.tiletype_material,'AIR')
extend(df.building_type,'Trap Floodgate Door Hatch')
extend(df.item_type,'TRAPPARTS')
df.trap_type=extend({},'Lever StoneFall')
df.general_ref_type=extend({},'BUILDING_TRIGGERTARGET BUILDING_TRIGGER')
df.building_bridgest={T_direction={[-1]='Retracting',Retracting=-1,[0]='Left',Left=0,
    [1]='Right',Right=1,[2]='Up',Up=2,[3]='Down',Down=3}}
local floor,rock,wall,fort,up,down,both,gap,ramp,tree=1,11,14,22,23,24,25,26,27,28
for n,t in pairs{[fort]='FORTIFICATION',[up]='STAIR_UP',[down]='STAIR_DOWN',[both]='STAIR_UPDOWN',
        [gap]='EMPTY',[ramp]='RAMP_TOP',[tree]='WALL'} do
    df.tiletype.attrs[n]={shape=df.tiletype_shape[t],material=n==tree and df.tiletype_material.TREE
        or n==gap and df.tiletype_material.AIR or df.tiletype_material.CONSTRUCTION}
end
local planes={[1]=mid}
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
function map.tile_block(x,y,z) if x>=0 and x<16 and y>=0 and y<16 then return planes[z] end end
function buildings.all() return world.buildings.all end
local at=buildings.at
function buildings.at(x,y,z) if z==1 then return at(x,y,z) end end
function host.dfhack.items.getGeneralRef(item,kind)
    local target=item.references and item.references[kind]
    if target then return {getBuilding=function()return target end} end
end
local function reset()
    clear()
    world.buildings.all,world.frame_counter,df.global.cur_year_tick={},0,0
    for z=0,2,2 do
        local b={tiletype={},designation={},occupancy={}}
        planes[z]=b
        for x=0,15 do
            b.tiletype[x],b.designation[x],b.occupancy[x]={},{},{}
            for y=0,15 do
                b.tiletype[x][y]=floor
                b.designation[x][y]={hidden=false,flow_size=0,outside=false}
                b.occupancy[x][y]={building=0,item=false}
            end
        end
    end
end
local function build(kind,x,y,r)
    local b=place(kind,x,y,r or 0)
    table.insert(world.buildings.all,b)
    if kind=='Trap' then b.trap_type,b.state,b.linked_mechanisms=df.trap_type.Lever,0,{}
    elseif kind=='Bridge' then
        b.gate_flags={raised=false,raising=false,lowering=false,collapsing=false,has_support=true}
        b.direction,b.timer=df.building_bridgest.T_direction.Left,0
    elseif kind=='Floodgate' then
        b.gate_flags={closed=true,opening=false,closing=false}
        b.timer=0
    else b.door_flags={closed=true,operated_by_mechanisms=true} end
    return b
end
local function wire(lever,target)
    local a=attach(lever,'TRAPPARTS',df.building_item_role_type.PERM)
    local b=attach(target,'TRAPPARTS',df.building_item_role_type.PERM)
    for _,item in ipairs{a,b} do
        item.flags.removed,item.flags.garbage_collect,item.flags.in_job=false,false,false
        function item:getType() return df.item_type[self.kind] end
    end
    a.id,b.id=lever.id*100+a.id,target.id*100+b.id
    a.references={[df.general_ref_type.BUILDING_TRIGGERTARGET]=target}
    b.references={[df.general_ref_type.BUILDING_TRIGGER]=lever}
    table.insert(lever.linked_mechanisms,b)
    return a,b
end
local m=setmetatable({},{__index=host})
assert(loadfile(dir..'/../citadel.lua','t',m))()
local function name(body) return 'citadel[kind:'..body..']' end
local spec={format=10,id='fixture35',columns=16,layer=6,rules={},effects={},rectangles={}}
local function bind(body,index,second)
    local key=name(body)
    spec.rules[key]=index
    if second then spec.effects[key]={frames={index,second},ticks=3} end
    local w,h=body:match('size:(%d+)x(%d+)$')
    if w then spec.rectangles[key]={w=tonumber(w),h=tonumber(h)} end
end
for mask=0,15 do
    for i,kind in ipairs{'wall','battlement','deck'} do bind(kind..',mask:'..mask,16*(i-1)+mask) end
    if mask~=0 then
        bind('shade,area:indoor,mask:'..mask,64+mask)
        bind('shade,area:outdoor,mask:'..mask,80+mask)
    end
end
for i,t in ipairs{'up','down','both'} do bind('stair,type:'..t,47+i) end
for i,t in ipairs{'base','middle','top'} do bind('storey,part:'..t,50+i) end
for i,d in ipairs{'N','E','S','W','R'} do
    if i<5 then bind('lift,direction:'..d..',state:raised',95+i) end
    bind('lift,direction:'..d..',state:raising',99+i,104+i)
    bind('lift,direction:'..d..',state:lowering',109+i,114+i)
end
for t,n in pairs{Floodgate=120,Door=126,Hatch=128} do
    bind('gate,type:'..t..',state:closed',n)
    bind('gate,type:'..t..',state:open',n+1)
end
bind('gate,type:Floodgate,state:opening',122,123)
bind('gate,type:Floodgate,state:closing',124,125)
bind('lever,state:0',130);bind('lever,state:1',131)
bind('link,state:linked',132);bind('link,state:moving',133,134)
bind('facade,type:TradeDepot,size:5x5',144)
bind('facade,type:Workshop,size:3x3',149)
bind('facade,type:Furnace,size:3x3',152)
bind('facade,type:RoadPaved,size:3x3',155)
for _,bad in ipairs{'wall,mask:16','battlement,mask:00','deck,mask:-1','stair,type:none',
        'storey,part:basement','shade,area:indoor,mask:0','shade,area:roof,mask:2',
        'lift,direction:Q,state:raising','gate,type:Hatch,state:opening','lever,state:2',
        'link,state:unverified','facade,type:Bridge,size:3x3','facade,type:Workshop,size:33x1'} do
    assert(not m.parse(name(bad)),bad)
end
assert(not m.compile{format=9,rules=spec.rules,columns=16})
assert(not m.compile{format=10,rules={[name('facade,type:Workshop,size:3x3')]=14},columns=16})
local project=assert(m.compile(spec))
local view={x1=6,x2=6,y1=6,y2=6,z=1}
local current,checks={},0
-- Apply only actual incremental updates. Validate the whole surviving scene,
-- including stale entries after a pan or a changed Z, at every checkpoint.
local function check(expected,adds,removes)
    checks=checks+1
    local add,del=project(view)
    for _,id in ipairs(del or {}) do assert(current[id],'unknown drop');current[id]=nil end
    for _,row in ipairs(add or {}) do
        local old=current[row.id]
        assert(not old or old.index~=row.index or old.opacity~=row.opacity,'redundant upsert')
        assert(row.layer==6 and row.z==view.z and row.atlas=='art')
        current[row.id]=row
    end
    if adds then assert(#(add or {})==adds,'upserts') end
    if removes then assert(#(del or {})==removes,'removals') end
    local actual={}
    local function key(pass,x,y) return ('%d/%d/%d'):format(pass,x,y) end
    for _,row in pairs(current) do
        local k=key(row.citadel_pass,row.x,row.y)
        assert(not actual[k],k)
        actual[k]=row
    end
    for _,e in ipairs(expected or {}) do
        local k=key(e[1],e[3] or 6,e[4] or 6)
        local a=actual[k]
        assert(a and a.index==e[2] and a.opacity==(e[5] or 255),
            ('checkpoint %d, %s expected index %d opacity %d, got %s/%s'):format(
            checks,k,e[2],e[5] or 255,tostring(a and a.index),tostring(a and a.opacity)))
        actual[k]=nil
    end
    local k,excess=next(actual)
    assert(not k,('checkpoint %d stale %s index %s'):format(checks,tostring(k),tostring(excess and excess.index)))
    local a,d=project(view)
    assert(not a and not d,'unstable rescan')
end
local function one(index,alpha) check(index and {{0,index,6,6,alpha}}) end

reset()
for mask=0,15 do
    for i,p in ipairs(dirs) do mid.tiletype[p[1]][p[2]]=mask&(1<<(i-1))~=0 and (i%2==1 and wall or fort) or floor end
    mid.tiletype[6][6]=wall;one(mask)
    mid.tiletype[6][6]=fort;one(16+mask)
    mid.tiletype[6][6]=floor;one(mask>0 and 64+mask or nil,100)
    mid.designation[6][6].outside=true
    df.global.cur_year_tick=599;one(mask&9~=0 and 80+(mask&9) or nil,140)
    df.global.cur_year_tick=600;one(mask&3~=0 and 80+(mask&3) or nil,140)
    mid.designation[6][6].outside=false
end
reset()
mid.tiletype[6][5]=rock;one(65,100)
mid.occupancy[6][6].item=true;one()
mid.occupancy[6][6].item=false
mid.tiletype[6][5]=tree;one()
mid.tiletype[6][6]=wall;one(0)
mid.tiletype[6][5]=wall;one(1)
mid.designation[6][5].hidden=true;one(0)
mid.designation[6][6].hidden=true;one()
mid.designation[6][6].hidden=false
world.event.fires={{pos={x=6,y=6,z=1},timer=30}};one()
world.event.fires[1].timer=0;one(0)

-- Neighbours outside the camera contribute to the mask and the storey band,
-- but never to the number of emitted commands. A one-way stair is not a link.
reset()
local lo,hi=planes[0],planes[2]
mid.tiletype[6][6]=wall;hi.tiletype[6][6]=fort
check{{0,0},{1,51}}
lo.tiletype[6][6]=wall;check({{0,0},{1,52}},1,0)
hi.designation[6][6].hidden=true;check{{0,0},{1,53}}
lo.tiletype[6][6]=rock;check({{0,0}},0,1)
hi.designation[6][6].hidden=false
for _,shape in ipairs{up,down,both} do
    mid.tiletype[6][6]=shape
    for _,above in ipairs{floor,up,down,both} do
        hi.tiletype[6][6]=above
        for _,below in ipairs{floor,up,down,both} do
            lo.tiletype[6][6]=below
            local u=shape~=down and (above==down or above==both)
            local d=shape~=up and (below==up or below==both)
            local rows={{0,shape==up and 48 or shape==down and 49 or 50}}
            if u or d then rows[2]={1,u and (d and 52 or 51) or 53} end
            check(rows)
        end
    end
end
view.z=2;check({{0,50},{1,53}},2,2)
view.z=0;check({{0,50},{1,51}},2,2)
view.z=1
world.units.active={{pos={x=6,y=6,z=1},flags1={caged=false}}}
check{{0,50,6,6,60},{1,52,6,6,60}}
world.units.active[1].hidden=true;check{{0,50},{1,52}}

-- A clipped facade stays aligned with its original atlas rectangle.
reset()
local depot=build('TradeDepot',6,6,2)
one(178)
view.x2=7;view.y2=7
check({{0,178},{0,179,7,6},{0,194,6,7},{0,195,7,7}},3,0)
mid.designation[6][6].hidden=true
check({{0,179,7,6},{0,194,6,7},{0,195,7,7}},0,1)
view.x1=7;view.y1=7;view.x2=8;view.y2=8
check({{0,195,7,7},{0,196,8,7},{0,211,7,8},{0,212,8,8}},3,2)
depot.planned=true;check({},0,4)
view={x1=6,x2=6,y1=6,y2=6,z=1}
for _,kind in ipairs{'TradeDepot','Workshop','Furnace'} do
    reset()
    build(kind,6,5)
    one(65,100)
    mid.designation[6][5].hidden=true;one()
end
reset()
local road=build('RoadPaved',6,6,1)
one(172)
road.holes={[6*16+6]=true};one()
reset()
local bridge=build('Bridge',6,6,1)
mid.tiletype[6][6]=gap
for mask=0,15 do
    bridge.holes={}
    for i,p in ipairs(dirs) do
        bridge.holes[p[1]*16+p[2]]=mask&(1<<(i-1))==0
        mid.tiletype[p[1]][p[2]]=gap
    end
    one(32+mask)
end
mid.tiletype[6][6]=ramp;one(47)
mid.tiletype[6][6]=floor;mid.designation[6][6].flow_size=6;one(47)
mid.designation[6][6].hidden=true;one()
mid.designation[6][6].hidden=false;mid.designation[6][6].flow_size=0
mid.designation[6][5].hidden=true;one(46)
mid.designation[6][5].hidden=false
for i,d in ipairs{'Up','Right','Down','Left','Retracting'} do
    bridge.direction=df.building_bridgest.T_direction[d]
    local g=bridge.gate_flags
    g.raising=true;one(99+i)
    g.raising,g.raised,bridge.timer=false,true,100
    one()
    if i<5 then
        local x,y=table.unpack(dirs[i])
        view={x1=x,x2=x,y1=y,y2=y,z=1}
        check{{0,95+i,x,y}}
        view={x1=6,x2=6,y1=6,y2=6,z=1}
    end
    g.lowering=true;one(109+i)
    g.lowering,g.raised,bridge.timer=false,false,0
    one(47)
end
bridge.gate_flags.collapsing=true;one()
bridge.gate_flags.collapsing=false
bridge.gate_flags.has_support=false;one()
bridge.gate_flags.has_support=true
bridge.gate_flags.raising,bridge.gate_flags.lowering=true,true;one()
for _,k in ipairs{'Door','Hatch'} do
    reset()
    local door=build(k,6,6)
    one(k=='Door' and 126 or 128)
    door.door_flags.closed=false;one(k=='Door' and 127 or 129)
    wire(build('Trap',11,8),door)
    check{{0,k=='Door' and 127 or 129},{2,132}}
    door.door_flags.operated_by_mechanisms=false;one(k=='Door' and 127 or 129)
end
reset()
local gate=build('Floodgate',6,6)
local lever=build('Trap',7,6)
local g=gate.gate_flags
one(120)
g.opening=true;one(122)
g.opening,g.closed,gate.timer=false,false,100;one(121)
g.closing=true;one(124)
g.closing,g.closed,gate.timer=false,true,0
view.x2=7
local disconnected={{0,120},{0,130,7,6}}
local linked={{0,120},{0,130,7,6},{2,132},{2,132,7,6}}
check(disconnected)
local a,b=wire(lever,gate)
check(linked,2,0)
for _,item in ipairs{a,b} do
    for _,flag in ipairs{'removed','garbage_collect','on_ground'} do
        item.flags[flag]=true;check(disconnected,0,2)
        item.flags[flag]=false;check(linked,2,0)
    end
    item.kind='FOOD';check(disconnected)
    item.kind='TRAPPARTS';check(linked)
end
gate.contained_items[1].use_mode=df.building_item_role_type.TEMP
check(disconnected)
gate.contained_items[1].use_mode=df.building_item_role_type.PERM
local contents=gate.contained_items
gate.contained_items={};check(disconnected)
gate.contained_items=contents;check(linked)
mid.designation[6][6].hidden=true;check{{0,130,7,6}}
mid.designation[6][6].hidden=false;check(linked)
mid.designation[7][6].hidden=true;one(120)
mid.designation[7][6].hidden=false;check(linked)
local forward,back=a.references,b.references
a.references={};check(disconnected,0,2)
a.references=forward;b.references={};check(disconnected)
b.references=back;check(linked)
lever.contained_items[1].use_mode=df.building_item_role_type.TEMP
check(disconnected)
lever.contained_items[1].use_mode=df.building_item_role_type.PERM
b.building=lever;check(disconnected)
b.building=gate;check(linked)
lever.linked_mechanisms={};check(disconnected)
lever.linked_mechanisms={b};check(linked)
lever.state=1
g.opening=true
check({{0,122},{0,131,7,6},{2,133},{2,133,7,6}},4,0)
view.x1=7
check({{0,131,7,6},{2,133,7,6}},0,2)
mid.designation[6][6].hidden=true;check{{0,131,7,6}}
mid.designation[6][6].hidden=false;check{{0,131,7,6},{2,133,7,6}}
view.x1=6;view.x2=6
check({{0,122},{2,133}},2,2)
mid.designation[7][6].hidden=true;one(122)
mid.designation[7][6].hidden=false;check{{0,122},{2,133}}

-- Advance the real compact palette without re-emitting the static projection.
local patterns=setmetatable({reqscript=function(path)
    assert(path=='internal/anvilweave/host-time')
    return {tick=function()return world.frame_counter end}
end},{__index=_G})
assert(loadfile(dir..'/../patterns.lua','t',patterns))()
local selectors,wrap,track=patterns.prepare(spec,spec.rules)
spec.selectors=assert(selectors)
local animated=wrap(assert(m.compile(spec)))
local rows=assert(animated(view))
local scene={layers={}}
for _,row in ipairs(rows) do
    scene.layers[row.citadel_pass]=string.pack('<I4I4I2I2',0,0,row.index,row.opacity)
end
local function physical(t,base,link,changes)
    world.frame_counter=t
    local layers=assert(track.apply(scene))
    assert(string.unpack('<I2',layers[0],9)==base and string.unpack('<I2',layers[2],9)==link)
    assert(track.changes==changes and not animated(view))
end
physical(0,122,133,1)
physical(2,122,133,1)
physical(3,123,134,2)
physical(3,123,134,2)
physical(6,122,133,3)
print(('PASS citadel35 simulated host, %d incremental checkpoints, 5 palette samples'):format(checks))
