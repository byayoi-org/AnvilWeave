-- Isolated DF host doubles for format 5. No game, public saves or native pointers.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(...)
    local out={}
    for i,v in ipairs{...} do out[i-1],out[v]=v,i-1 end
    return setmetatable(out,{__index=function()error('invalid enum')end})
end
local raw={all={[0]={code='SOAP_MAKER'},{code='unused'}}}
local df={
    building_type=enum('Workshop','Furnace','Door','Construction','Stockpile'),
    workshop_type=enum('Carpenters','Masons','Custom'),
    furnace_type=enum('Smelter','Kiln','Custom'),
    construction_type=enum('Wall','Floor'),
    job_type=enum('CustomReaction','ConstructBuilding','DestroyBuilding'),
    global={world={raws={buildings=raw}}},
}
local b={kind=0,sub=0,id=10,x1=15,y1=15,x2=17,y2=17,z=1,mat_type=0,mat_index=3,
         stage=3,max=3,jobs={}}
local block={designation={},occupancy={}}
for x=0,15 do
    local flags,occ={},{}
    block.designation[x],block.occupancy[x]=flags,occ
    for y=0,15 do flags[y]={hidden=false};occ[y]={building=1} end
end
local calls={sub=0,stage=0,custom=0,mat=0,worker=0}
local host={
    dimensions=function()return 32,32,2 end,
    tile_block=function()return block end,
}
local buildings={
    kind=function(obj)return obj.kind end,
    stages=function(obj)
        calls.stage=calls.stage+1
        return obj.stage,obj.max
    end,
    subtype=function(obj)
        calls.sub=calls.sub+1
        if obj.bad_sub then error('not available') end
        return obj.sub
    end,
    custom=function(obj)calls.custom=calls.custom+1;return obj.raw end,
    is_actual=function(obj)return obj==b end,
    at=function()return b end,
    contains=function(obj,x,y)return x~=b.hole or y~=16 end,
}
local token,mat='INORGANIC:BASALT',{flags={IS_STONE=true}}
local items={
    decode=function(t,i)
        calls.mat=calls.mat+1
        assert(t==b.mat_type and i==b.mat_index)
        if b.decode_error then error('decode unavailable') end
        if not b.no_material then return {material=mat} end
    end,
    material_token=function()return token end,
}
local jobs={
    kind=function(job)return job.kind end,
    worker=function(job)calls.worker=calls.worker+1;return job.worker end,
}
local units={assigned=function(u,j)return u.current==j.id end}
local adapters={hosts=host,['host-buildings']=buildings,['host-items']=items,
                ['host-jobs']=jobs,['host-units']=units}
local env=setmetatable({df=df,reqscript=function(path)
    return assert(adapters[path:match('^internal/anvilweave/([^/]+)$')])
end},{__index=_G})
assert(loadfile(dir..'/../buildings.lua','t',env))()
local function spec(keys)
    local s={rules={},lines={},columns=128,format=5}
    for i,key in ipairs(keys) do
        key='building.'..key
        s.rules[key],s.lines[key]=(i-1)*3,i
    end
    return s
end
for _,key in ipairs{
    'Workshop[size:3x3,subtype:carpenters]','Workshop[subtype:Carpenters]',
    'Workshop[size:3x3,subtype:Smelter]','Workshop[size:3x3,subtype:Custom.]',
    'Door[size:3x3,subtype:Carpenters]','any[size:3x3,subtype:Carpenters]',
    'Workshop[size:3x3,stage:3,state:idle]','Workshop[size:3x3,state:working,stage:building]',
    'Workshop[size:3x3,state:waiting]','Workshop[size:3x3,stage:01]',
    'Workshop[size:3x3,stage:65536]','Workshop[size:3x3,stage:ALL]',
    'Workshop[size:3x3,material:inorganic.basalt]','Workshop[size:3x3,material:INORGANIC..IRON]',
    'Workshop[size:3x3,material:STONE,material:METAL]','Workshop[size:3x3,size:3x3]',
    'Workshop[size:3x3,]','Workshop[,size:3x3]','Workshop[size:3x3,,state:idle]',
} do assert(not env.compile(spec{key}),key) end
local old=spec{'Workshop[size:3x3,state:idle]'}
old.format=4
assert(not env.compile(old))
local f,why,key=env.compile(spec{'Workshop[size:3x3,material:PLANT.OAK.WOOD]',
                                 'Workshop[material:PLANT_MAT.OAK.WOOD,size:3x3]'})
assert(not f and why=='duplicate_condition' and key=='building.Workshop[material:PLANT_MAT.OAK.WOOD,size:3x3]')

local view={x1=15,y1=15,x2=17,y2=17,z=1}
local function run(keys,selectors)
    local input=spec(keys)
    input.selectors=selectors
    local provider=assert(env.compile(input))
    local atlas={}
    return function(line,n,r)
        local add,remove=provider(view)
        if n then assert((add and #add or 0)==n and (remove and #remove or 0)==r) end
        for _,k in ipairs(remove or {}) do assert(atlas[k]);atlas[k]=nil end
        for _,t in ipairs(add or {}) do atlas[t.id]=t.index end
        local start=line and ((selectors and selectors['building.'..keys[line]]) or (line-1)*3)
        for x=15,17 do for y=15,17 do
            local visible=line and (x~=b.hole or y~=16) and not block.designation[x%16][y%16].hidden
            local expected=visible and start+(x-15)+(y-15)*input.columns or nil
            local actual=atlas[x*32768+y]
            assert(actual==expected,('line %s at %d,%d got %s expected %s'):format(
                tostring(line),x,y,tostring(actual),tostring(expected)))
        end end
    end
end

local sub=run{
    'any[size:3x3,material:STONE,stage:complete,state:idle]',
    'Workshop[size:3x3]','Furnace[size:3x3]',
    'Workshop[subtype:Carpenters,size:3x3]','Furnace[subtype:Smelter,size:3x3]',
    'Workshop[size:3x3,subtype:Custom.SOAP_MAKER]','Workshop[size:3x3,subtype:Custom]',
    'Construction[size:3x3,subtype:Wall]',
}
sub(4,9,0)
assert(calls.stage==1 and calls.sub==1 and calls.mat==0 and calls.custom==0)
sub(4,0,0)
b.kind=1;sub(5,9,0)
b.sub=1;sub(3,9,0)
b.kind=0;sub(2,9,0)
b.raw,b.sub=0,2;sub(6,9,0)
raw.all[0].code='OTHER';sub(7,9,0)
b.raw=99;sub(7,0,0)
b.bad_sub=true;sub(2,9,0)
b.bad_sub,b.kind=false,2;sub(1,9,0)
b.kind,b.sub=3,0;sub(8,9,0)
b.kind,b.sub=0,0
local stage=run{
    'Workshop[size:3x3,stage:planned]','Workshop[size:3x3,stage:2]',
    'Workshop[size:3x3,stage:building]','Workshop[size:3x3,stage:unfinished]',
    'Workshop[size:3x3]','Workshop[size:3x3,stage:complete]',
}
b.stage=0;stage(1)
b.stage=1;stage(3)
b.stage=2;stage(2)
b.stage=3;stage(6)
b.stage=4;stage(nil,0,9)
b.stage,b.max=0,0;stage(6)
local fallback=run{'Workshop[stage:unfinished,size:3x3]','Workshop[size:3x3,stage:any]'}
fallback(2)
b.stage,b.max=0,3;fallback(1)
b.stage=2;fallback(1)
b.stage=3;fallback(2)
local materials=run{
    'Workshop[size:3x3,material:INORGANIC.BASALT]','Workshop[size:3x3,material:PLANT.OAK.WOOD]',
    'Workshop[size:3x3,material:WOOD]','Workshop[size:3x3,material:METAL]',
    'Workshop[size:3x3,material:GLASS]','Workshop[size:3x3,material:CLAY]',
    'Workshop[size:3x3,material:STONE]','Workshop[size:3x3]',
}
calls.mat=0;materials(1,9,0)
assert(calls.mat==1)
token='INORGANIC:GRANITE';materials(7)
token,mat='PLANT_MAT:OAK:WOOD',{flags={WOOD=true}};materials(2)
token='PLANT:MACADAMIA:WOOD';materials(3)
token,mat='INORGANIC:IRON',{flags={IS_METAL=1}};materials(4)
token,mat='GLASS_GREEN',{flags={IS_GLASS=true}};materials(5)
token,mat='INORGANIC:CLAY',{flags={},reaction_product={id={'FIRED_MAT'}}};materials(6)
mat.reaction_product.id={};materials(8)
b.decode_error=true;materials(8)
b.decode_error,b.no_material=false,true;materials(8)
b.no_material,b.mat_type=false,-1;materials(8)
b.mat_type=0
local k='Workshop[size:3x3,subtype:Carpenters,state:working]'
local live=run({k,'Workshop[size:3x3,state:idle]','Workshop[size:3x3]'},
               {['building.'..k]=131072+65536})
live(2,9,0)
local job={kind=0,id=40,flags={suspend=false},completion_timer=10}
b.jobs={job};live(3,9,0)
local u={current=41,pos={x=16,y=16,z=1}}
job.worker=u;live(3,0,0)
u.current=40;live(1,9,0)
live(1,0,0)
u.pos.x=14;live(3,9,0)
u.pos.x=16;u.pos.z=0;live(3,0,0)
u.pos.z=1;b.hole=16;live(3,0,1)
b.hole=nil;live(1,9,0)
job.flags.suspend=true;live(3,9,0)
job.flags.suspend=false;job.completion_timer=0;live(3,0,0)
job.completion_timer=10;live(1,9,0)
b.jobs[2]={kind=2};live(3,9,0)
b.jobs[2]=nil;job.kind=1;live(3,0,0)
job.kind=0;live(1,9,0)
b.stage=1;live(nil,0,9)
b.stage=3;b.jobs={};live(2,9,0)
b.jobs=nil;live(3,9,0)

-- Real parser, animation preparation, format-5 selectors and fallback LUT.
-- Even two animations with the same first frame must not share a timeline.
local function script(file)
    local m=setmetatable({reqscript=env.reqscript},{__index=_G})
    assert(loadfile(dir..'/../'..file..'.lua','t',m))()
    return m
end
local clock=0
adapters['host-time']={tick=function()return clock end}
local parser,patterns=script('manifest'),script('patterns')
local s=assert(parser.parse([[
format=5
building.Workshop[size:3x3,state:working,material:INORGANIC.IRON,subtype:Carpenters]=0,3@4
building.Workshop[size:3x3,state:idle]=0,6@8
building.Workshop[size:3x3]=9
building.Workshop[size:3x3,stage:planned]=36
]],'machine'))
local header='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',12*16,6*16)..string.rep('\0',9)
assert(parser.check_image(s,header)==72)
local wrap,track
s.selectors,wrap,track=patterns.prepare(s,s.rules)
local paint=wrap(assert(env.compile(s)))
local scene={}
local function check(tick,start,dirty)
    clock=tick
    local added,removed=paint(view)
    if dirty then
        assert(#added==9 and #removed==0)
        local bytes={}
        for _,tile in ipairs(added) do
            local n=(tile.y-15)*3+tile.x-15+1
            bytes[n]=string.pack('<I4I4I2I2',0,0,tile.index,0)
        end
        scene.layers={[1]=table.concat(bytes)}
    else
        assert(not added and not removed)
    end
    local out=assert(track.apply(scene))[1]
    for n=0,8 do
        assert(string.unpack('<I2',out,12*n+9)==start+(n//3)*12+n%3)
    end
end
token,mat='INORGANIC:IRON',{flags={IS_METAL=true}}
b.jobs={job};b.stage=0
check(0,36,true)
b.stage=3
check(0,0,true)
check(4,3,false)
check(8,0,false)
b.jobs={}
check(8,6,true)
check(16,0,false)
b.jobs={job}
job.flags.suspend=true
check(20,9,true)
job.flags.suspend=false
check(20,3,true)
token='INORGANIC:STEEL'
check(20,9,true)
print('PASS building subtypes, raw codes, stages, active workers, 5 material families, token aliases, live fallback and 9 full-footprint animation checks')
