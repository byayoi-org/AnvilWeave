-- Pure Lua. Exercise the real projector with tiny simulated DF host objects.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,m,b,reset,build,zone,attach,dirs,zones,constructions=
    assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
local names={}
local spec={format=10,columns=16,layer=6,rules={}}
local function bind(key,n)
    local s='decor['..key..']'
    names[n]=s
    assert(m.parse(s).animated==(n==163 or n==172 or n==214))
    spec.rules[s]=n
end
for j,mat in ipairs{'stone','wood','metal','soil','ice','gem'} do
    bind('kind:floor,material:'..mat,95+j)
    bind('kind:wall,material:'..mat,101+j)
end
for i,group in ipairs{'food','drink','both'} do bind('kind:serving,group:'..group,107+i) end
bind('kind:meal,action:eat',111)
bind('kind:meal,action:drink',112)
for i,kind in ipairs{'seam','border','threshold'} do
    for mask=1,15 do bind('kind:'..kind..',mask:'..mask,96+i*16+mask) end
end
for tier,index in ipairs{128,144,175}do bind('kind:trim,tier:'..tier,index) end
for i,kind in ipairs{'Workshop','Kitchen','Still','Furnace'} do
    bind('kind:shop,type:'..kind..',state:rest',({160,169,211,220})[i])
    if i~=4 then bind('kind:shop,type:'..kind..',state:working',({163,172,214})[i]) end
end
for _,bad in ipairs{'kind:wall,material:plant','kind:floor,material:stone,alpha:0','kind:trim,tier:4',
    'kind:border,mask:0','kind:seam,mask:16','kind:threshold,mask:01','kind:meal,action:eating',
    'kind:shop,type:Kitchen,state:idle','kind:meal,action:drink,extra:x','kind:floor,kind:wall,material:ice',
    'kind:serving,group:food,alpha:256','kind:shop,type:Workshop','kind:shop,type:shop,state:working'}do
    assert(not m.parse('decor['..bad..']'),bad)
end
local function reject(fmt,raw,code)
    local project,err=m.compile{format=fmt,columns=16,rules=raw}
    assert(not project and err==code)
end
reject(9,spec.rules,'unknown_rule')
reject(10,{[names[160]]=14},'rectangle_bounds')
reject(10,{[names[163]]=65520},'rectangle_bounds')
reject(10,{[names[97]]=0,['decor[material:wood,kind:floor,alpha:2]']=1},'duplicate_condition')
local project=assert(m.compile(spec))
local v={x1=6,y1=6,x2=6,y2=6,z=1}
local samples,current,visited=0,{},{}
local function check(want,unit)
    samples=samples+1
    local add,del=project(v)
    for _,id in ipairs(del or {}) do assert(current[id]);current[id]=nil end
    for _,r in ipairs(add or {}) do current[r.id]=r end
    local passes={}
    for _,r in pairs(current) do
        local p,n=r.decor_pass,r.index
        assert(r.x==v.x1 and r.y==v.y1 and r.z==v.z and r.layer==6)
        assert(want[p]==n and not passes[p],('unexpected %d/%d on #%d'):format(p,n,samples))
        passes[p]=true
        local a=({[0]=n<=101 and 80 or 255,140,180,210,200})[p] or 255
        if unit and p~=7 then a=60 end
        assert(r.opacity==a)
        visited[n]=true
    end
    for p,n in pairs(want) do assert(passes[p],('missing %d/%d on #%d'):format(p,n,samples)) end
    add,del=project(v)
    assert(not add and not del,'nonempty repeated projection')
end
for mask=0,15 do
    reset()
    local z=zone('Bedroom',0)
    for i,p in ipairs(dirs) do
        if mask&(1<<(i-1))~=0 then
            b.tiletype[p[1]][p[2]]=2
            b.designation[p[1]][p[2]].outside=true
            z.holes[p[1]*16+p[2]]=true
        end
    end
    if mask==0 then check{[0]=96}
    else check{[0]=96,[1]=112+mask,[2]=128+mask,[3]=144+mask} end
    for i,p in ipairs(dirs) do
        if mask&(1<<(i-1))~=0 then b.tiletype[p[1]][p[2]]=11 end
    end
    if mask~=0 then check{[0]=96,[1]=112+mask,[2]=128+mask} end
    for _,p in ipairs(dirs) do b.designation[p[1]][p[2]].hidden=true end
    check{[0]=96}
end
reset()
local d=b.designation[6][6]
for i,expected in ipairs{96,99,100,false,99,96,96,96,false} do
    for j=0,1 do
        b.tiletype[6][6]=i+j*10
        local want={}
        if expected then want[0]=expected+6*j end
        if (i~=4 and expected and expected~=96) or j==1 and (i==4 or expected) then want[1]=127 end
        check(want)
    end
end
for i,expected in ipairs{96,97,98,101,101} do
    constructions[102]={pos={x=6,y=6,z=1},mat_type=0,mat_index=i}
    for j=0,1 do
        b.tiletype[6][6]=4+j*10
        local want={[0]=expected+6*j}
        if j==1 or expected~=96 then want[1]=127 end
        check(want)
    end
end
b.tiletype[6][6]=1
d.hidden=true;check{}
d.hidden=false;d.flow_size=1;check{}
d.flow_size=0;d.outside=true;check{}
d.outside=false;b.occupancy[6][6].item=true;check{}
b.occupancy[6][6].item=false
world.event.fires={{pos={x=6,y=6,z=1},timer=10}};check{}
world.event.fires[1].timer=0;check{[0]=96}
local z=zone('Bedroom',12)
z.x1=6
local bed=build('Cabinet',10,8,0)
local perm=attach(bed,'WOOD',1,0)
z.contained_buildings={bed}
for n=0,6 do
    perm.quality=n
    check{[0]=96,[2]=136,[4]=n==0 and 128 or n<=3 and 144 or 175}
end
for _,bad in ipairs{-1,7,1.1,false} do perm.quality=bad;check{[0]=96,[2]=136} end
perm.quality=5
bed.contained_items[1].use_mode=0;check{[0]=96,[2]=136}
bed.contained_items[1].use_mode=1;b.designation[10][8].hidden=true;check{[0]=96,[2]=136}
b.designation[10][8].hidden=false
zone('Bedroom',13);check{[0]=96}
zones[2].spec_sub_flag.active=false;check{[0]=96,[2]=136,[4]=175}
z.spec_sub_flag.active=false;check{[0]=96}
reset()
local u={pos={x=6,y=6,z=1},flags1={caged=false}}
local j={kind='PrepareMeal',worker=u,completion_timer=14,flags={suspend=false,item_lost=false}}
u.current=j
local shop=build('Workshop',6,6,1)
shop.subtype='Kitchen'
shop.jobs={j}
j.holder=shop
check{[5]=172+17}
for _,name in ipairs{'Kitchen','Still','Loom','Furnace'} do
    shop.kind=name=='Furnace' and name or 'Workshop'
    shop.subtype=name
    local function test(rest,work)
        j.completion_timer=-1;check{[5]=rest+17}
        j.completion_timer=9;check{[5]=work+17}
        u.pos.x=8;check{[5]=rest+17};u.pos.x=6
        j.flags.suspend=true;check{[5]=rest+17};j.flags.suspend=false
        j.flags.item_lost=true;check{[5]=rest+17};j.flags.item_lost=false
        shop.jobs={};check{[5]=rest+17};shop.jobs={j}
        j.holder=nil;check{};j.holder=shop
        u.current=nil;check{};u.current=j
        shop.planned=true;check{};shop.planned=false
        shop.x2=6;check{};shop.x2=7
    end
    local pair=({Kitchen={169,172},Still={211,214},Loom={160,163},Furnace={220,220}})[name]
    test(pair[1],pair[2])
end
shop.kind='Workshop';shop.subtype='Kitchen'
for x=5,7 do for y=5,7 do
    v.x1,v.x2,v.y1,v.y2=x,x,y,y
    check{[5]=172+(x-5)+(y-5)*16}
end end
v.x1,v.x2,v.y1,v.y2=6,6,6,6
reset()
local t=build('Table',7,6,0)
local meal=attach(t,'FOOD',0)
local drink=attach(t,'DRINK',0)
local reference={role=1,item=meal}
j.kind='Eat';j.pos={x=6,y=6,z=1};j.items={reference}
world.units.active={u}
check({[0]=96,[7]=111},true)
for _,flag in ipairs{'visitor','off','hidden','dead'} do
    u[flag]=true;check({[0]=96},flag=='visitor');u[flag]=false
end
for _,flag in ipairs{'hidden','spider_web','on_ground'} do
    meal.flags[flag]=true;check({[0]=96},true);meal.flags[flag]=false
end
j.pos.y=7;check({[0]=96},true);j.pos.y=6
j.flags.suspend=true;check({[0]=96},true);j.flags.suspend=false
j.completion_timer=-1;check({[0]=96},true);j.completion_timer=9
j.worker=nil;check({[0]=96},true);j.worker=u
reference.role=0;check({[0]=96},true);reference.role=1
j.kind='Drink';check({[0]=96},true)
reference.item=drink;check({[0]=96,[7]=112},true)
j.kind='DrinkItem';check({[0]=96,[7]=112},true)
drink.building=nil;check({[0]=96},true)
drink.flags.in_inventory=true;drink.owner=u;check({[0]=96,[7]=112},true)
drink.flags.in_inventory=false;drink.building=t
v.x1,v.x2=7,7;check{[6]=110}
t.contained_items[1].use_mode=1;check{[6]=109}
t.contained_items[2].use_mode=1;check{}
t.contained_items[1].use_mode=0;check{[6]=108}
v.z=2;check{};v.z=1;check{[6]=108}
-- The palette wrapper remaps private selectors in-place. A second projection
-- at identical coordinates must be empty even after this conversion.
reset()
shop=build('Workshop',6,6,1)
shop.subtype='Kitchen';shop.jobs={j};j.holder=shop;j.kind='PrepareMeal'
spec.selectors={[names[172]]=196608}
local projection=assert(m.compile(spec))
local changes=assert(projection(v))
assert(#changes==1 and changes[1].index==196608+18)
changes[1].index=1
assert(not projection(v))
print(('PASS decor33 %d projections, %d stable repeats, 3x3 remap and 4-way halo'):format(samples,samples))
