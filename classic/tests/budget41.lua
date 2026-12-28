-- Simulated host only. Reject references to expired DF-like handles, even if
-- a bad handle is retained without being dereferenced in the next frame.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,empty,clear=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
local map,api=host.reqscript('hosts'),host.reqscript('host-buildings')
local site,modules=7,{}
modules['host-site']={world_origin=function() return 'test' end,id=function() return site end}
local function script(name) return modules[name:match('[^/]+$')] or host.reqscript(name) end
for _,name in ipairs{'purpose','ward','keep'} do
    local scope=setmetatable({reqscript=script},{__index=host})
    assert(loadfile(dir..'/../'..name..'.lua','t',scope))()
    modules[name]=scope
end
local keep=modules.keep
local live=setmetatable({},{__mode='k'})
local reads,blocks,list,size,clock=0,{},{},192,0
local function handle(value)
    local tick=clock
    local obj=setmetatable({},{__index=function(_,k)
        assert(tick==clock,'reused DF handle')
        return value[k]
    end,__len=function() return #value end})
    live[obj]=true
    return obj
end
df.construction={get_vector=function() return handle(list) end}
function map.dimensions() return size,size,4 end
function api.all() return {} end
local function blockkey(x,y,z) return (z<<32)|((x//16)<<16)|(y//16) end
function map.tile_block(x,y,z)
    reads=reads+1
    return handle(blocks[blockkey(x,y,z)] or empty)
end
local function box(x,y,z,width)
    for tx=x,x+width-1 do for ty=y,y+width-1 do
        if tx==x or tx==x+width-1 or ty==y or ty==y+width-1 then
            local k=blockkey(tx,ty,z)
            local b=blocks[k]
            if not b then
                b={tiletype={},designation=empty.designation,occupancy=empty.occupancy}
                for i=0,15 do b.tiletype[i]=setmetatable({},{__index=empty.tiletype[i]}) end
                blocks[k]=b
            end
            b.tiletype[tx%16][ty%16]=14
            list[#list+1]={pos={x=tx,y=ty,z=z}}
        end
    end end
end
local function equal(a,b)
    if type(a)~='table' then assert(a==b,tostring(a)..' ~= '..tostring(b));return end
    for k,x in pairs(a) do equal(x,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function next_frame()
    clock,reads=clock+1,0
    world.frame_counter=clock
end
local function check(p)
    assert(p.blocks==reads and p.blocks<=p.used and p.used<=p.budget and p.entries<=p.budget*128)
    collectgarbage()
    assert(not next(live),'host handle survived suspension at '..p.phase)
end
for _,n in ipairs{0,-1,513,0.5,'1',false} do
    assert(select(2,keep.scan_job{blocks_per_step=n})=='invalid_budget')
end
world.buildings.other.ACTIVITY_ZONE={{id=12,spec_sub_flag={active=true},
    type=df.civzone_type.Office,location_id=-1,x1=4,y1=6,x2=42,y2=44,z=1}}
for z=1,2 do
    box(3,5,z,41)
    box(168,160,z,21)
end
local reference,_,origin=assert(keep.scan_fort())
assert(origin.x==3 and origin.y==5 and origin.z==1)
local salt=modules.ward.tag_source()
assert(reference.anchor.site==modules.ward.pin(0,0,0,salt))
assert((reference.anchor.x-salt)%4096==3)
assert((reference.anchor.y-(salt>>12))%4096==5)
assert((reference.anchor.z-(salt>>24))%4096==1)
assert(#reference.buildings==2 and reference.buildings[1].uses[1]=='Office')
assert(reference.buildings[1].uses[2]=='Unknown')
local function scan(budget)
    local job=assert(keep.scan_job{blocks_per_step=budget})
    local seen={}
    for i=1,8192 do
        next_frame()
        local data,why,p,at=job:step()
        assert(p.steps==i and p.budget==budget)
        check(p)
        seen[p.phase]=true
        if data then
            assert(not why and not p.pending and p.phase=='done' and i>1)
            equal(reference,data)
            equal(origin,at)
            assert(select(2,job:step())=='done')
            if budget==1 then
                assert(seen.index and seen.blocks and seen.rooms and seen.export and seen.purpose)
            end
            return i
        end
        assert(why=='pending' and p.pending and not at,why)
        p.steps,p.budget=-1,-1
    end
    error('no progress')
end
local single,multi=scan(1),scan(32)
assert(single>multi)
local j=assert(keep.scan_job())
assert(select(2,j:step())=='pending' and j:cancel() and select(2,j:step())=='cancelled')
j=assert(keep.scan_job())
assert(select(2,j:step())=='pending')
site=site+1
assert(select(2,j:step())=='stale_scan')
j=assert(keep.scan_job())
assert(select(2,j:step())=='pending')
list[#list+1]=list[1]
assert(select(2,j:step())=='stale_scan')
list[#list]=nil
j=assert(keep.scan_job())
keep.cancel_jobs()
assert(select(2,j:step())=='stale_scan')
local read=map.tile_block
map.tile_block=function() coroutine.yield() end
j=assert(keep.scan_job())
assert(select(2,j:step())=='host_error')
map.tile_block=read

local rules={['keep[kind:ward,part:floor]']=32}
for i=0,15 do
    rules['keep[kind:ward,part:wall,mask:'..i..']']=i
    rules['keep[kind:ward,part:roof,mask:'..i..']']=16+i
end
local function compile()
    return assert(keep.compile{format=10,columns=16,rules=rules})
end
local draw,other=compile(),compile()
local function frame(fn,x,y,z)
    next_frame()
    local added,removed=fn{x1=x,y1=y,x2=x+35,y2=y+25,z=z,map_w=size,map_h=size,depth=4}
    local p=keep.projection_status()
    check(p)
    if p.pending then assert(not added and not removed) end
    return p,added,removed
end
local function finish(fn,x,y,z,expect)
    for _=1,64 do
        local p,add,del=frame(fn,x,y,z)
        if not p.pending then
            assert(p.phase=='done' and p.steps>=2,p.phase)
            if expect then
                local result=assert(compile(){x1=x,y1=y,x2=x+35,y2=y+25,z=z})
                local actual={}
                for _,row in ipairs(assert(add)) do actual[row.id]=row end
                assert(#add==#result)
                for _,row in ipairs(result) do equal(row,actual[row.id]) end
            end
            return p.steps,add,del
        end
    end
    error('projection starvation')
end
assert(frame(draw,1,2,1).pending)
assert(frame(other,5,8,2).steps==1)
assert(frame(draw,2,2,1).steps==2)
local steps,first=finish(draw,3,2,1,true)
assert(steps<=6)
finish(other,5,8,2,true)
local _,add,del=finish(draw,3,2,1)
assert(not add and not del)
assert(frame(draw,4,2,1).pending)
assert(frame(draw,149,159,1).steps==1)
assert(frame(draw,149,159,2).steps==1)
local _,second,removed=finish(draw,149,159,2,true)
assert(#removed==#first and #second>0)
assert(frame(draw,149,159,2).pending)
keep.cancel_jobs()
assert(keep.projection_status().phase=='idle')
assert(frame(draw,149,159,2).steps==1)
finish(draw,149,159,2,true)
size=1024
local large=finish(compile(),154,154,1,true)
print(('PASS budget41 simulated scan 1/32 budgets in %d/%d steps, projection 192/1024 in %d/%d steps, pointer release, atomic deltas, pan and isolation'):format(single,multi,steps,large))

-- Four million candidate tiles, 512 four-storey buildings. Exercise a
-- zero-based DF-style construction vector against the synchronous result.
blocks,list={},{}
world.buildings.other.ACTIVITY_ZONE={}
for z=0,3 do for x=0,31 do for y=0,15 do
    box(x*32,y*65,z,9)
end end end
reference=assert(keep.scan_fort())
assert(#reference.buildings==512 and reference.depth==4 and #list==65536)
df.construction.get_vector=function()
    return setmetatable({},{__len=function()return #list end,
        __index=function(_,i) return list[i+1] end})
end
j=assert(keep.scan_job{blocks_per_step=32})
local steps,total=0,0
while true do
    next_frame()
    local result,why,p=j:step()
    steps,total=steps+1,total+reads
    assert(steps<4096 and p.used<=32 and p.blocks==reads and p.entries<=4096)
    if result then
        equal(result,reference)
        break
    end
    assert(why=='pending',why)
end
assert(total>=4*63*62)
print(('PASS budget41 simulated 512 rooms x 4 levels, %d reads in %d steps, identical export'):format(total,steps))
