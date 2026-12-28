-- Simulated host only. No writes to game state or saves.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,block,clear,build,zone,_,_,zones=
    assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
local m=setmetatable({},{__index=host})
assert(loadfile(dir..'/../purpose.lua','t',m))()
local map=host.reqscript('hosts')
local other=world.buildings.other
local site={id=77,buildings={}}
df.abstract_building_type={'INN_TAVERN','HOSPITAL','LIBRARY','TEMPLE','GUILDHALL'}
host.dfhack.world={getCurrentSite=function() return site end}
local reads=0
function map.tile_block(x,y,z)
    reads=reads+1
    assert(x>=4 and x<=10 and y>=4 and y<=6 and (z==1 or z==2))
    return block
end
local rows={'#####','#ooo#','#ooo#','#ooo#','##+##'}
local a={x=0,y=0,z=0,width=5,height=5,levels={rows,rows},group=1}
local b={x=4,y=0,z=0,width=5,height=5,levels={rows},group=1}
local data={format='aw-fort-1',width=9,height=5,depth=2,buildings={a,b}}
local count=0
local function check(first,second,third,code)
    reads=0
    local snapshot,err=m.annotate(data,3,3,1)
    assert(snapshot==data and err==code,err)
    assert(#a.uses==2 and #b.uses==1 and a.uses[1]==(first or 'Unknown')
        and a.uses[2]==(second or 'Unknown') and b.uses[1]==(third or 'Unknown'),
        table.concat(a.uses,'/')..'/'..b.uses[1])
    assert(reads<=2 and not data.site_id and a.levels[1]==rows)
    count=count+1
end
local function area(name,left,right,z)
    local t=zone(name,#zones+1)
    t.x1,t.x2,t.y1,t.y2,t.z=left,right,4,6,z or 1
    return t
end
clear()
build('Bed',5,5,0)
check()
assert(reads==0)
local dining=area('DiningHall',4,6)
local bed=area('Bedroom',8,10)
local meeting=area('MeetingHall',4,6,2)
check('DiningHall','MeetingArea','Bedroom')
dining.spec_sub_flag.active=false
bed.z=3
check(nil,'MeetingArea')
dining.spec_sub_flag.active=1
bed.z=1
local p=area('Office',7,7) -- wall
check('DiningHall','MeetingArea','Bedroom')
p.x1=6
check(nil,'MeetingArea','Bedroom')
p.holes={[6*16+4]=true,[6*16+5]=true,[6*16+6]=true}
check('DiningHall','MeetingArea','Bedroom')

-- Resolve only unambiguous, current-site locations. Suppress stale links.
meeting.site_id,meeting.location_id=77,12
local def={id=12,site_id=77,getType=function(t)return t.kind end}
site.buildings={def}
for i,name in ipairs{'Tavern','Hospital','Library','Temple','Guildhall'} do
    def.kind=i
    check('DiningHall',name,'Bedroom')
end
site.buildings={def,def}
check('DiningHall',nil,'Bedroom')
site.buildings={def}
meeting.site_id=75
check('DiningHall',nil,'Bedroom')
meeting.site_id,meeting.location_id=77,42
check('DiningHall',nil,'Bedroom')

clear()
local partial=area('Barracks',4,4)
area('Barracks',4,4)
check() -- duplicate coverage never adds up
partial.x2=5
check('Barracks')
partial.holes={[5*16+5]=true}
check('Barracks')
block.designation[5][6].flow_size=1
check()
block.designation[5][6].flow_size=0
block.designation[4][5].hidden=true
check()

clear()
local station=build('Workshop',5,5,1)
other.WORKSHOP_ANY={station}
check('Workshop')
station.planned=true
check()
station.planned,station.abstract=false,true
check()
station.abstract=false
block.designation[5][5].hidden=true
check()
block.designation[5][5].hidden=false
build('Chair',5,5,0)
check() -- stale building reference
other.FURNACE_ANY={build('Furnace',9,5,1)}
other.STOCKPILE={build('Stockpile',5,5,1)}
check('Stockpile',nil,'Furnace')
area('Tomb',4,6)
check(nil,nil,'Furnace')
local furnace=other.FURNACE_ANY[1]
furnace.holes={[9*16+5]=true}
check()

-- Oversized or unavailable host data must not leave half-applied annotations.
clear()
other.WORKSHOP_ANY,other.FURNACE_ANY={},{}
area('Office',8,10)
check('Stockpile',nil,'Office')
other.FURNACE_ANY=setmetatable({},{__len=function()return 8193 end})
check(nil,nil,nil,'purpose_limit')
other.FURNACE_ANY={}
local good=map.tile_block
map.tile_block=function()error('mock missing API')end
check(nil,nil,nil,'purpose_unavailable')
map.tile_block=good
check('Stockpile',nil,'Office')
assert(not m.annotate({format='aw-layout-1'},3,3,1))

-- A sliced scan may span many ticks. Vectors, places and map blocks from
-- the previous tick must be collectible before the next one begins.
local tick,live=0,setmetatable({},{__mode='k'})
local function handle(value)
    local now=tick
    local obj=setmetatable({},{__index=function(_,k)
        assert(now==tick,'expired reference')
        return value[k]
    end,__len=function()return #value end})
    live[obj]=true
    return obj
end
local function vector(rows)
    -- Match DF's zero-based vectors without mutating the host fixture.
    return handle(setmetatable({},{__len=function()return #rows end,
        __index=function(_,i)return rows[i+1] and handle(rows[i+1])end}))
end
clear()
local hall=area('DiningHall',4,6)
area('Bedroom',8,10)
local linked=area('MeetingHall',4,6,2)
linked.site_id,linked.location_id=77,12
for i=1,300 do area('Office',4,6,0) end
local places={}
for i=1,250 do places[i]={id=i,site_id=77,getType=function()return 3 end} end
host.dfhack.world.getCurrentSite=function()return handle({id=77,buildings=vector(places)})end
world.buildings.other=setmetatable({},{__index=function(_,k)
    if k=='ACTIVITY_ZONE' then return vector(zones) end
end})
map.tile_block=function()return handle(block)end
local function sliced(budget,invalidate)
    local work={}
    function work:charge(phase,cost)
        assert(phase=='purpose' and cost<=256)
        if self.spent+cost>budget*256 then coroutine.yield() end
        self.spent=self.spent+cost
    end
    local co=coroutine.create(function()return m.annotate(data,3,3,1,work)end)
    for i=1,128 do
        tick=tick+1
        work.entries,work.spent,work.blocks,work.cache=0,0,0,{}
        local ok,layout,err=coroutine.resume(co)
        assert(ok,layout)
        work.cache=nil
        assert(work.entries<=128*budget and work.blocks<=budget and work.spent<=256*budget)
        collectgarbage()
        assert(not next(live),'native reference retained during a suspended scan')
        if coroutine.status(co)=='dead' then
            assert(layout==data)
            if invalidate then
                assert(err=='purpose_unavailable' and a.uses[1]=='Unknown' and b.uses[1]=='Unknown')
            else
                assert(not err,err)
                assert(a.uses[1]=='DiningHall' and a.uses[2]=='Library' and b.uses[1]=='Bedroom')
            end
            count=count+1
            return i
        end
        if invalidate and work.entries>0 then hall.id=987654 end
    end
    error('sliced scan did not finish')
end
assert(sliced(1)>sliced(32))
sliced(1,true)
print('pass purpose41 simulated '..count)
