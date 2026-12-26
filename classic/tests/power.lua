-- Stock Lua 5.3. Isolated machine and building adapters, no DF or save data.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local gear={id=0,kind=0,x1=15,y1=4,x2=15,y2=4,z=1,stage=3,jobs={},
    machine={machine_id=0,flags={frozen=false}},gear_flags={disengaged=false}}
local axle={id=42,kind=1,x1=16,y1=4,x2=18,y2=4,z=1,stage=3,jobs={},
    machine={machine_id=0,flags={frozen=false}}}
local mill={id=77,kind=2,x1=19,y1=4,x2=19,y2=4,z=1,stage=3,jobs={}}
local sites={[15]=gear,[16]=axle,[17]=axle,[18]=axle,[19]=mill}
local m={id=0,flags={active=true,frozen=false},cur_power=10,min_power=10}
local nodes={{building_id=0},{building_id=42},{building_id=77}}
m.components=nodes
local lookups,missing,failed=0,false,false
local df={
    building_type={GearAssembly=0,AxleHorizontal=1,Workshop=2,[0]='GearAssembly',
        [1]='AxleHorizontal',[2]='Workshop'},
    job_type={[0]='MillPlants'},
    machine={find=function(id)
        lookups=lookups+1
        if failed then error('missing host data') end
        if id==0 and not missing then return m end
    end},
}
local cells,blocks={},{}
for x in pairs(sites) do
    local i=x//16
    local block=blocks[i] or {designation={},occupancy={}}
    blocks[i]=block
    cells[x]={hidden=false}
    block.designation[x%16]={[4]=cells[x]}
    block.occupancy[x%16]={[4]={building=1}}
end
local adapters={
    hosts={dimensions=function()return 32,32,2 end,
        tile_block=function(x,y,z)return blocks[x//16] end},
    ['host-buildings']={kind=function(b)return b.kind end,
        at=function(x)assert(not cells[x].hidden);return sites[x] end,
        contains=function(b,x,y)return sites[x]==b and y==4 end,
        stages=function(b)return b.stage,3 end,is_actual=function()return true end},
    ['host-jobs']={kind=function(j)return j.kind end,worker=function(j)return j.worker end},
    ['host-units']={assigned=function(u,j)return u.current==j end},
}
local env=setmetatable({df=df,reqscript=function(path)
    return assert(adapters[path:match('([^/]+)$')])
end},{__index=_G})
assert(loadfile(dir..'/../buildings.lua','t',env))()
local function spec(keys,format)
    local t={rules={},lines={},columns=128,format=format or 6}
    for i,key in ipairs(keys) do
        key='building.'..key
        t.rules[key],t.lines[key]=3*i,i
    end
    return t
end
local active='any[size:1x1,power:active]'
for _,format in ipairs{4,5} do assert(not env.compile(spec({active},format))) end
for _,key in ipairs{'any[size:1x1,power:on]','any[size:1x1,power:ACTIVE]',
    'any[power:active]','GearAssembly[size:1x1,power:inactive,power:active]',
    'any[size:1x1,power:inactive,stage:planned]','any[power:active,stage:3,size:1x1]',
    'any[size:1x1,stage:any,power:active]'} do
    assert(not env.compile(spec{key}),key)
end
local f,why=env.compile(spec{active,'any[power:active,size:1x1]'})
assert(not f and why=='duplicate_condition')
local paint=assert(env.compile(spec{
    active,'any[size:1x1,power:inactive]','any[size:1x1]',
    'AxleHorizontal[power:active,stage:complete,size:3x1]',
    'AxleHorizontal[size:3x1,power:inactive]','AxleHorizontal[size:3x1]',
    'Workshop[size:1x1,state:working,power:active]',
    'Workshop[size:1x1,state:idle,power:active]',
    'Workshop[size:1x1,power:inactive]',
    'Workshop[size:1x1,power:active]',
    'Workshop[size:1x1]'}))
local view={x1=15,y1=4,x2=19,y2=4,z=1}
local retained,passes={},0
local function check(g,a,w,reads,n)
    passes=passes+1
    lookups=0
    local changes,removed=paint(view)
    assert(lookups==(reads or 1),passes)
    if n then assert((changes and #changes or 0)==n,passes) end
    for _,id in ipairs(removed or {}) do assert(retained[id]);retained[id]=nil end
    for _,t in ipairs(changes or {}) do retained[t.id]=t.index end
    for x,b in pairs(sites) do
        local expected
        if x==15 then expected=g elseif x==19 then expected=w else expected=a end
        if expected and not cells[x].hidden then expected=expected*3+x-b.x1 else expected=nil end
        assert(retained[x*32768+4]==expected,('sample %d x=%d'):format(passes,x))
    end
end

check(1,4,11,1,5)
check(1,4,11,1,0)
m.min_power=11;check(2,5,11)
m.min_power=0;m.cur_power=0;check(2,5,11)
m.cur_power=90;check(1,4,11)
m.flags.active=false;check(2,5,11)
m.flags.active=1;m.flags.frozen=1;check(2,5,11)
m.flags.frozen=0;gear.gear_flags.disengaged=true;check(2,4,11)
gear.gear_flags.disengaged=0;axle.machine.flags.frozen=true;check(1,5,11)
axle.machine.flags.frozen=false
mill.machine={machine_id=0,flags={frozen=0}}
check(1,4,8)
local j={kind=0,completion_timer=10,flags={suspend=false}}
j.worker={current=j,pos={x=19,y=4,z=1}}
mill.jobs={j}
check(1,4,7)
m.flags.active=false;check(2,5,9)
m.flags.active=true;j.completion_timer=-1;check(1,4,10)
gear.stage=0;axle.stage=1;mill.stage=2
check(nil,nil,nil,0,0)
gear.stage=3;axle.stage=3;mill.stage=3
check(1,4,10,1,5)

-- Inconsistent or absent evidence must never select the inactive artwork.
missing=true;check(3,6,11)
missing=false;failed=true;check(3,6,11)
failed=false;m.id=8;check(3,6,11)
m.id=0;m.cur_power=-1;check(3,6,11)
m.cur_power=12;m.min_power=1.5;check(3,6,11)
m.min_power=1;m.flags.active=nil;check(3,6,11)
m.flags.active=2;check(3,6,11)
m.flags.active=true;nodes[1].building_id=93;check(3,4,10)
nodes[1].building_id=42;check(3,6,11)
nodes[1].building_id=0;m.components={};check(3,6,11)
m.components=setmetatable({},{__len=function()return 32769 end,
    __ipairs=function()error('oversized vector must not be traversed')end})
check(3,6,11)
m.components=nodes;gear.gear_flags=nil;check(3,4,10)
gear.gear_flags={disengaged=false};axle.machine.flags=nil;check(1,6,10)
axle.machine.flags={frozen=false};mill.machine.machine_id=-1;check(1,4,11)
mill.machine.machine_id=0;check(1,4,10)
for _,cell in pairs(cells) do cell.hidden=true end
check(nil,nil,nil,0,0)
for _,cell in pairs(cells) do cell.hidden=false end
-- The original behavior is unchanged for rules that omit power.
paint=assert(env.compile(spec{'any[size:1x1]','any[size:3x1]'}))
check(1,2,1,0,5)
print('PASS '..passes..' power scans, shared membership, local disconnect, frozen, job independence, unknown, fallback and budget')
