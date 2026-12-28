-- Run the actual projection and scalar API against a simulated host.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,m,b,reset,build,zone,attach,dirs=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
local rules={}
local function bind(selector,n)
    rules['decor[kind:'..selector..']']=n
end
local names={'Bedroom','DiningHall','Dormitory','Office','Tomb','Barracks','MeetingHall'}
for i,label in ipairs(names) do bind('style,type:'..label,255+i) end
for i=1,3 do bind('value,tier:'..i,263+i) end
local areas={'Stockpile','FarmPlot','Bridge','RoadPaved','RoadDirt'}
for i,name in ipairs(areas) do
    for mask=0,15 do bind('footprint,type:'..name..',mask:'..mask,256+16*i+mask) end
end
bind('facade,type:TradeDepot,size:5x5',352)
for i,k in ipairs{'sleep','eat','rest','drink'} do bind('use,action:'..k,414+2*i) end
for _,bad in ipairs{'style,type:Pen','value,tier:0','value,tier:4','use,action:work','use,action:Sleep',
    'footprint,type:Stockpile,mask:00','footprint,type:FarmPlot,mask:16','footprint,type:Chair,mask:1',
    'facade,type:TradeDepot,size:33x4','facade,type:Chair,size:5x5','facade,type:Workshop,size:04x3',
    'facade,type:Workshop,mask:1','footprint,type:RoadPaved,size:1x1'} do
    assert(not m.parse('decor[kind:'..bad..']'),bad)
end
local v={x1=6,x2=6,y1=6,y2=6,z=1}
local project=assert(m.compile{format=10,rules=rules,columns=16})
local current,samples={},0
local function check(pass,index,opacity)
    samples=samples+1
    local add,del=project(v)
    for _,id in ipairs(del or {}) do assert(current[id]);current[id]=nil end
    for _,row in ipairs(add or {}) do current[row.id]=row end
    local count=0
    for _,row in pairs(current) do
        count=count+1
        assert(row.x==6 and row.y==6 and row.z==1 and row.decor_pass==pass and row.index==index
            and row.opacity==(opacity or 255),('sample %d got %s/%s'):format(samples,row.decor_pass,row.index))
    end
    assert(count==(index and 1 or 0),samples)
    local a,d=project(v)
    assert(not a and not d,'not stable')
end
for i,name in ipairs(names) do
    reset()
    zone(name,i)
    check(8,255+i,125)
    zone('Bedroom',i+10)
    check()
end
reset()
local z=zone('MeetingHall',9)
z.site_id,z.location_id,z.x1=8,4,6
local loc={id=4,site_id=8,getType=function()return 1 end,contents={location_value=345}}
local site={id=8,buildings={loc}}
df.abstract_building_type={'TEMPLE','GUILDHALL','HOSPITAL'}
local settings={temple_value=500,temple_complex_value=1000,guildhall_value=200,grand_guildhall_value=800}
df.global.plotinfo={main={custom_difficulty=settings}}
m.dfhack.world={getCurrentSite=function() return site end}
local val=assert(m.compile{format=10,columns=16,rules={
    ['decor[kind:value,tier:1]']=264,['decor[kind:value,tier:2]']=265,['decor[kind:value,tier:3]']=266}})
project=val
for _,entry in ipairs{{0,1},{499,1},{500,2},{999,2},{1000,3}} do
    loc.contents.location_value=entry[1]
    local a=assert(m.room_value(9))
    assert(a.value==entry[1] and a.tier==entry[2] and a.site_id==8 and a.zone_id==9 and a.location_id==4)
    a.value=-1
    assert(m.room_value(9).value==entry[1])
    check(4,263+entry[2],215)
end
loc.contents.location_value=-1;check()
loc.contents.location_value=400
loc.getType=function()return 2 end
check(4,265,215)
loc.site_id=10;check();loc.site_id=8
site.buildings[2]=loc;check();site.buildings[2]=nil
settings.grand_guildhall_value=199;check();settings.grand_guildhall_value=800
loc.getType=function()return 3 end
check()
assert(select(2,m.room_value(9))=='unavailable')
assert(select(2,m.room_value(99))=='invalid_zone')
z.spec_sub_flag.active=false
assert(select(2,m.room_value(9))=='invalid_zone')
project=assert(m.compile{format=10,rules=rules,columns=16})
for i,name in ipairs(areas) do
    reset()
    local obj=build(name,6,6,1)
    obj.abstract=name=='Stockpile'
    obj.holes={}
    for mask=0,15 do
        for bit,p in ipairs(dirs) do obj.holes[p[1]*16+p[2]]=mask&(1<<(bit-1))==0 end
        check(5,256+16*i+mask,150)
    end
    b.occupancy[6][5].item=true;check(5,256+16*i+15,150)
    b.occupancy[6][6].item=true;check();b.occupancy[6][6].item=false
    b.designation[6][5].hidden=true;check(5,256+16*i+14,150)
    build(name,7,6,0);check(5,256+16*i+12,150)
    obj.planned=true;check()
end
reset()
local depot=build('TradeDepot',4,4,2)
check(5,352+16*4+4)
depot.holes={[102]=true};check()
depot.holes=nil;depot.x1=1;check()
reset()
local bed=build('Bed',6,6,0)
local u={pos={x=6,y=6,z=1},flags1={caged=false,on_ground=true}}
local j={kind='Sleep',completion_timer=1,worker=u,flags={suspend=false,item_lost=false},pos=u.pos,items={}}
world.units.active={u}
u.current=j
check(7,416)
u.flags1.on_ground=false;check();u.flags1.on_ground=true
u.visitor=true;check();u.visitor=false
j.kind='Rest';check(7,420)
j.worker=nil;check();j.worker=u
j.flags.item_lost=true;check();j.flags.item_lost=false
j.completion_timer=0;check();j.completion_timer=1
bed.kind='Chair';check()
local desk=build('Table',7,6,0)
local i=attach(desk,'FOOD',0)
j.kind='Eat';j.items={{item=i,role=1}}
check(7,418)
i.kind='DRINK';check()
j.kind='DrinkItem';check(7,422)
bed.planned=true;check()
print(('PASS estate34 %d projections plus stable repeats, scoped location values, masks, furniture and 5x5 culling'):format(samples))
