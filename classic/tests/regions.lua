-- Lua 5.3, no game. Exercise the real region scheduler and the Lua
-- projection fallback. The driver below deliberately has no project().
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local W,H,D=133,83,4 -- deliberate partial regions on the right and bottom
local corner={}
local ui={x1=0,y1=0,width=70,height=32}
local gps={dimx=70,dimy=32,screen_pixel_x=560,screen_pixel_y=392,
    tile_pixel_x=8,tile_pixel_y=12,mouse_x=-1,mouse_y=-1}
local mi={options={},squads={},bottom_mode_selected=-1,current_hover=-1}
local renderer={origin_x=0,origin_y=4,cur_w=560,cur_h=392,dispx_z=8,dispy_z=12}
local g={world={viewport={corner=corner}},gps=gps,game={main_interface=mi},
    enabler={renderer=renderer}}
local function move(x,y,z)
    corner.x,corner.y,corner.z=x,y,z
    g.window_x,g.window_y,g.window_z=x,y,z
end
-- Safe interior is screen columns 8..39, rows 7..22. At home this is
-- precisely two complete world regions x=32..63, y=32..47, z=2.
local function home() move(24,25,2) end
home()
local enabled,graphics,ready=true,false,true
local overlay={
    isOverlayEnabled=function()return enabled end,
    get_state=function()return {db={},config={}} end}
local owners,loaded,service,packet={},{},nil,nil
local driver={
    atlas=function(slot,data)loaded[slot]=#data>0 or nil end,
    clear=function()loaded={} end,
    info=function()return 'software 1 1 1 36 0' end,
    status=function()return 'ok 560 392 0 0 0 0 0 0 0 0' end,
    submit=function(data,w,h)
        assert(data=='' or w==renderer.cur_w and h==renderer.cur_h)
        packet=data
    end,
}
local mods={
    anvilweave={API=1,check=function(id)return owners[id]~=nil end,
        mod=function(id)return owners[id] end},
    hosts={info=function()return {platform='windows',df='53.18',dfhack='53.18-r1'} end,
        dimensions=function()return W,H,D end},
    runtime={ready=function()return ready end,has_client=function(id)return owners[id]~=nil end},
    registry={script_origin=function(id)return '@'..id..'.lua' end},
    render={
        attach_classic=function(s)service=s;return true end,
        stage_classic=function(frame,owner,batch)
            assert(batch.state.owner==owner)
            frame[#frame+1]=batch
        end,
        reserve_classic=function(frame,x,y,w,h)
            frame.rects[#frame.rects+1]={x,y,w,h}
            return true
        end,
    },
    sha256={digest=function()return '@DLL_SHA256@' end},
    ['media-files']={relative=function(path)return path end,
        read_file=function()
            return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',128,16)..string.rep('\0',9)
        end},
}
local map=setmetatable({
    df={global=g,viewscreen_dwarfmodest={is_instance=function()return true end}},
    dfhack={
        screen={inGraphicsMode=function()return graphics end},
        findScript=function()return 'mock/anvilweave-ascii.lua' end,
        gui={getCurFocus=function()return {'dwarfmode/Default'} end,
            getCurViewscreen=function()return {} end,
            getDwarfmodeViewDims=function()
                return {map_x1=0,map_y1=0,map_x2=gps.dimx-1,map_y2=gps.dimy-1}
            end},
    },
    reqscript=function(path)
        if path=='internal/anvilweave/ascii-v1/composition' then
            local composition=setmetatable({},{__index=_G})
            assert(loadfile(dir..'/../composition.lua','t',composition))()
            return composition
        elseif path=='internal/anvilweave/ascii-v1/spatial' then
            local spatial=setmetatable({},{__index=_G})
            assert(loadfile(dir..'/../spatial.lua','t',spatial))()
            return spatial
        end
        return assert(mods[path:match('[^/]+$')])
    end,
    require=function(name)
        if name=='plugins.overlay' then return overlay end
        assert(name=='gui')
        return {get_interface_rect=function()return ui end}
    end,
    io={open=function()return {read=function()return 'fixture' end,close=function()end} end},
    package={loadlib=function()return function()return driver end end},
},{__index=_G})
assert(loadfile(dir..'/../anvilweave-ascii.lua','t',map))()
local function client(id)
    local owner={id=id}
    owners[id]=owner
    function owner:onRender(_,fn)self.fn=fn end
    function owner:offRender()self.fn=nil end
    local handle=assert(map.open(owner))
    assert(handle:atlas('tiles','full.png',16,16)==8)
    return handle
end
local function tile(x,y,z,index)
    return {x=x,y=y,z=z,index=index,atlas='tiles'}
end
local function bytes(x,y,index,slot)
    return string.pack('<I2I2I2I2I2BB',8*(x-corner.x),4+12*(y-corner.y),8,12,index,slot or 0,255)
end
local frames,failures=0,0
local function frame(late)
    local batches={rects={}}
    packet=nil
    for _,id in ipairs{'a','b'} do
        local owner=owners[id]
        if owner and owner.fn then owner.fn(batches) end
    end
    if late then late(batches) end
    service.present(batches,false,batches.rects)
    frames=frames+1
    assert(packet and #packet%12==0,'missing or malformed frame')
    return packet
end
-- Region traversal order is immaterial for distinct world cells.
local function canonical(data)
    local rows={}
    for i=1,#data,12 do rows[#rows+1]=data:sub(i,i+11) end
    table.sort(rows)
    return table.concat(rows)
end
local function check(expected,late)
    local actual=frame(late)
    assert(canonical(actual)==canonical(expected),
        ('frame %d: expected %d commands, got %d'):format(frames,#expected//12,#actual//12))
end
local function rejected(why,ok,err)
    assert(ok==nil and type(err)=='string' and (not why or err==why),
        ('expected rejection %s, got %s %s'):format(tostring(why),tostring(ok),tostring(err)))
    failures=failures+1
end

enabled=false
rejected('overlay_disabled',map.capability())
enabled=true
graphics=true
rejected('graphics_mode',map.capability())
graphics=false
rejected('not_registered',map.open{id='absent'})
local a=client('a')
local capability=assert(map.capability())
assert(capability.regions and capability.region_size==16 and not capability.native_projection)
rejected('stale_session',map.open{id='a'})
rejected('not_regions',a:invalidateRegions())
rejected('not_regions',a:invalidateRegion(32,32,2))
local loadedKeys,calls,epoch={},0,0
local function key(x,y,z)return ('%d,%d,%d'):format(x,y,z) end
local function marker(r)
    assert(r.size==16 and r.x1%16==0 and r.y1%16==0)
    assert(r.x1>=0 and r.y1>=0 and r.x1<W and r.y1<H and r.z>=0 and r.z<D)
    assert(r.x2==math.min(r.x1+15,W-1) and r.y2==math.min(r.y1+15,H-1))
    local id=key(r.x1,r.y1,r.z)
    loadedKeys[id]=(loadedKeys[id] or 0)+1
    calls=calls+1
    return {tile(r.x1+4,r.y1+2,r.z,(r.x1//16+r.z+epoch)%8)}
end
local function mark(x,y,z,offset)
    return bytes(x+4,y+2,(x//16+z+(offset or 0))%8)
end
local function options(max,limit,prefetch)
    return {max_regions=max,loads_per_frame=limit,prefetch=prefetch or 0}
end
local two=mark(32,32,2)..mark(48,32,2)
local one=mark(32,32,2)
local right=mark(48,32,2)
assert(a:onRegion(marker,options(4,4)))
check(two)
assert(a:status().mode=='regions' and a:status().regions==2 and a:status().pending==0)
assert(a:status().region_loads==2 and calls==2)
rejected('callback',a:onRegion(false))
for _,opts in ipairs{{prefetch=-1},{prefetch=3},{prefetch=0.5},
    {loads_per_frame=0},{loads_per_frame=65},{max_regions=0},{max_regions=257},
    {prefetch=false},{prefetch='1'},{max_regions=math.huge},{preftech=1},setmetatable({},{}),42} do
    rejected('argument',a:onRegion(marker,opts))
end
rejected('argument',a:invalidateRegion(-1,32,2))
rejected('argument',a:invalidateRegion(32,0.5,2))
rejected('argument',a:invalidateRegion(32,32,0/0))
rejected('argument',a:invalidateRegion(32,32))
rejected('not_retained',a:patchTiles({},{}))
rejected('not_retained',a:clearTiles())
check(two)
assert(calls==2) -- invalid bindings did not replace the provider

-- Reproject existing regions on every camera or mask change. Do not fetch
-- again until a new region appears or the author explicitly invalidates it.
move(25,25,2)
check(mark(32,32,2)..mark(48,32,2))
assert(calls==3 and loadedKeys[key(64,32,2)]==1)
move(30,25,2)
check(mark(48,32,2)..mark(64,32,2))
assert(calls==3)
home()
check(two)
check(right,function(f)assert(map.reserve(f,12,9,1,1))end)
assert(a:status().occluded==1)
gps.mouse_x,gps.mouse_y=28,9
check(one)
gps.mouse_x,gps.mouse_y=-1,-1
check(two)
check('',function()move(40,25,2)end) -- transition after staging
check(mark(48,32,2)..mark(64,32,2))
assert(calls==3)
home()
epoch=1
assert(a:invalidateRegion(47,47,2))
check(mark(32,32,2,1)..right)
assert(calls==4)
assert(a:invalidateRegion(47,47,1)) -- another floor, not this cache key
check(mark(32,32,2,1)..right)
assert(calls==4)
assert(a:invalidateRegions())
check(mark(32,32,2,1)..mark(48,32,2,1))
assert(calls==6)
epoch=0
assert(a:invalidateRegions())
mi.options.open=true
check('')
mi.options.open=false
graphics=true
check('')
graphics=false
ready=false
check('')
ready=true
gps.top_in_use=true
check('')
gps.top_in_use=false
assert(calls==6)
check(two)
assert(calls==8)
move(24,25,1)
check(mark(32,32,1)..mark(48,32,1))
home()
check(two)
assert(calls==10) -- both floors fit

-- Request one region per frame. Prefetch must never displace visible
-- regions or outrank outstanding visible requests.
calls,loadedKeys=0,{}
assert(a:onRegion(marker,options(12,1,1)))
local partial=frame()
assert((partial==one or partial==right) and calls==1 and a:status().pending>0)
check(two)
assert(calls==2)
for i=1,10 do
    check(two)
    assert(calls==i+2 and a:status().regions<=12)
end
check(two)
assert(calls==12 and a:status().regions==12 and a:status().pending==0)
move(40,25,2)
check(mark(48,32,2)..mark(64,32,2))
assert(loadedKeys[key(64,32,2)]==1)
assert(a:status().region_evictions>0 and a:status().regions<=12)
home()

-- A cold provider's default budget is four. Switching floors mid-prefetch
-- cancels the old queue immediately. The two visible cells always come first.
calls,loadedKeys=0,{}
assert(a:onRegion(marker))
check(two)
assert(calls==4 and a:status().pending==8)
move(24,25,1)
check(mark(32,32,1)..mark(48,32,1))
assert(calls==8 and a:status().pending==8)
for i=1,2 do check(mark(32,32,1)..mark(48,32,1)) end
assert(calls==16 and a:status().pending==0 and a:status().regions==16)
home()
check(two)
assert(calls==20 and a:status().pending==4)
check(two)
assert(calls==24 and a:status().pending==0)
local stable=a:status()
check(two)
assert(a:status().projections==stable.projections and a:status().reused_frames==stable.reused_frames+1)
-- Invalidation between staging and presentation retires the whole batch.
check('',function()assert(a:invalidateRegion(32,32,2))end)
check(two)
assert(calls==25)

-- A failed prefetch must remain silent until its own region enters view.
local faults=0
assert(a:onRegion(function(r)
    if r.x1==64 and r.y1==32 then
        faults=faults+1
        if faults==1 then error('cold region failure') end
    end
    return marker(r)
end,options(12,12,1)))
check(two)
assert(faults==1 and not a:status().error)
move(40,25,2)
check(mark(48,32,2))
assert(faults==1 and a:status().error=='callback_failed')
assert(a:invalidateRegion(66,36,2))
check(mark(48,32,2)..mark(64,32,2))
assert(faults==2 and not a:status().error)
home()

-- Camera coordinates can be negative while the map remains partly visible.
-- Prefetch is clipped before issuing requests to a provider.
move(-16,-8,0)
assert(a:onRegion(marker,options(256,64,2)))
check(mark(0,0,0)..mark(16,0,0))
assert(a:status().regions==12 and not a:status().error)
move(-41,-8,0)
check('')
assert(a:status().error=='no_area' and a:status().region_loads==12)
home()

-- A budget that fits the current two regions cannot cover three when the
-- camera straddles the next column. Evict a cold region after an aligned pan.
assert(a:onRegion(marker,options(2,4)))
check(two)
local before=calls
move(25,25,2)
check('')
assert(a:status().error=='region_capacity')
move(40,25,2)
check(mark(48,32,2)..mark(64,32,2))
assert(calls==before+1 and a:status().regions==2 and a:status().region_evictions>0)
home()
check(two)
assert(calls==before+2)
-- Refresh the first pair, then visit the previous column. Only the coldest
-- member of the three cached regions should be evicted.
calls,loadedKeys=0,{}
assert(a:onRegion(marker,options(3,4)))
check(two)
move(40,25,2)
check(mark(48,32,2)..mark(64,32,2))
home()
check(two)
move(8,25,2)
check(mark(16,32,2)..mark(32,32,2))
home()
check(two)
assert(calls==4 and a:status().region_evictions==1)
move(40,25,2)
check(mark(48,32,2)..mark(64,32,2))
assert(calls==5 and loadedKeys[key(64,32,2)]==2)
-- A 16x16 region may end early at the world's right or bottom edge.
move(104,73,2)
check(mark(112,80,2)..mark(128,80,2))
assert(loadedKeys[key(128,80,2)])
home()

-- A second author remains visible when a provider fails. Restrict a to a
-- single region so no partial-publish policy is assumed for other regions.
move(120,73,2)
local b=client('b')
local other=bytes(132,82,7,1)
assert(b:onFrame(function()return {tile(132,82,2,7)} end))
local function valid()return tile(132,82,2,1)end
local good=bytes(132,82,1)
local broken={
    function()error('fixture error') end,
    function()return nil end,
    function()return {valid(),[3]=valid()} end,
    function()return {valid(),tile(127,82,2,1)} end, -- outside region
    function()return {valid(),tile(133,82,2,1)} end, -- outside world
    function()return {valid(),tile(132,83,2,1)} end,
    function()return {valid(),tile(132,82,1,1)} end,
    function()return {valid(),tile(132,82,2,8)} end,
    function()local t=valid();t.atlas='gone';return {valid(),t} end,
    function()local t=valid();t.layer=32768;return {valid(),t} end,
    function()local t=valid();t.opacity=-1;return {valid(),t} end,
    function()return setmetatable({valid()},{}) end,
    function()return {valid(),setmetatable(valid(),{})} end,
    function(r)r.x1=0;return {tile(127,82,2,1)} end, -- cannot widen own request
    function()
        local rows={}
        for i=1,1025 do rows[i]=valid() end
        return rows
    end,
}
for _,bad in ipairs(broken) do
    local fail,attempts=false,0
    assert(a:onRegion(function(r)
        attempts=attempts+1
        if fail then return bad(r) end
        return {valid()}
    end,options(1,1)))
    assert(frame()==good..other)
    fail=true
    assert(a:invalidateRegion(132,82,2))
    check(other)
    assert(a:status().error and not b:status().error and attempts==2)
    fail=false
    check(other)
    assert(attempts==2) -- no retry storm
    assert(a:invalidateRegions())
    check(good..other)
    assert(not a:status().error and attempts==3)
end
local shared=valid()
assert(a:onRegion(function()
    rejected('drawing',a:invalidateRegions())
    rejected('drawing',a:invalidateRegion(132,82,2))
    return {shared}
end,options(1,1)))
check(good..other)
shared.x,shared.index=130,4
check(good..other)
assert(a:invalidateRegion(132,82,2))
check(bytes(130,82,4)..other)
assert(b:stop())
-- Painter order, transparent skips, and alpha bytes survive screen caching.
-- Region-local rows may carry duplicate IDs. The order of equal layers wins.
do
    local function row(index,layer,alpha)
        local t=valid()
        t.id,t.index,t.layer,t.opacity='same',index,layer,alpha
        return t
    end
    assert(a:onRegion(function()
        return {row(3,32767,255),row(2,0,0),row(1,0,255),row(5,-32768,127),row(4,0,255)}
    end,options(1,1)))
    local expected=bytes(132,82,5):sub(1,-2)..string.char(127)..good..bytes(132,82,4)..bytes(132,82,3)
    assert(frame()==expected and frame()==expected and a:status().candidates==4)
    assert(a:atlas('tiles','full.png',16,16)==8)
    assert(frame()==expected and a:status().region_loads==1)
    assert(a:atlas('tiles','half.png',32,16)==4)
    check('')
    assert(a:status().error=='tile')
    assert(a:remove('tiles'))
    check('')
    assert(a:status().error=='unknown_atlas')
    assert(a:atlas('tiles','full.png',16,16)==8)
    assert(frame()==expected and not a:status().error)
end
assert(a:onRegion(function()
    local rows={}
    for i=1,1024 do rows[i]=valid() end
    return rows
end,options(1,1)))
check(good:rep(1024))

-- The limit applies after projection. Feed 48 complete batches into one
-- layer, then hide 16 of them. Exactly 32768 rows should survive across
-- both projection chunks, with no stale submission once the mask is gone.
do
    local function resize(cols,rows)
        gps.dimx,gps.dimy,ui.width,ui.height=cols,rows,cols,rows
        renderer.cur_w,renderer.cur_h=8*cols,8+12*rows
        gps.screen_pixel_x,gps.screen_pixel_y=renderer.cur_w,renderer.cur_h
    end
    resize(166,97)
    move(-8,-7,2)
    assert(a:onRegion(function(r)
        local t=tile(r.x1,r.y1,r.z,3)
        local rows={}
        for i=1,1024 do rows[i]=t end
        return rows
    end,options(48,64)))
    check('')
    assert(a:status().error=='capacity' and a:status().region_loads==48)
    local expected={}
    for y=32,80,16 do for x=0,112,16 do
        expected[#expected+1]=bytes(x,y,3):rep(1024)
    end end
    check(table.concat(expected),function(f)assert(map.reserve(f,8,7,128,32))end)
    local s=a:status()
    assert(s.candidates==49152 and s.visible==32768 and s.occluded==16384 and not s.error)
    check('')
    assert(a:status().error=='capacity' and a:status().region_loads==48)
    resize(70,32)
    move(120,73,2)
end

-- The same region key can denote a different clipped rectangle after
-- a map size change. Old requests, even cached empty ones, are obsolete.
do
    local function edge(r)
        return {tile(r.x2,r.y2,r.z,D)}
    end
    assert(a:onRegion(edge,options(1,1)))
    check(bytes(W-1,H-1,D))
    W,H=132,82
    check(bytes(W-1,H-1,D))
    D=3
    check(bytes(W-1,H-1,D))
    assert(a:invalidateRegion(0,0,0)) -- also exercise a discarded plan
    W,H,D=133,83,4
    check(bytes(W-1,H-1,D))
    assert(a:status().region_loads==4)
end

-- Switching modes and clearing an owner must dispose of its region records.
local keep=valid()
keep.id=1
assert(a:setTiles{keep})
assert(a:status().mode=='retained' and a:status().regions==0)
check(good)
rejected('not_regions',a:invalidateRegions())
-- An empty result is cacheable. Replacing its provider must release even
-- the closure's upvalues while the original handle stays open.
local weak=setmetatable({},{__mode='v'})
local emptyCalls=0
do
    local resource={}
    weak[1]=resource
    assert(a:onRegion(function()
        emptyCalls=emptyCalls+1
        return resource
    end,options(1,1)))
end
check('')
check('')
assert(emptyCalls==1)
assert(a:onFrame(function()return {valid()} end))
assert(a:status().mode=='callback' and a:status().regions==0)
collectgarbage('collect')
assert(weak[1]==nil,'obsolete provider retained')
check(good)
assert(a:onRegion(marker,options(1,1)))
check(mark(128,80,2))
assert(a:stop())
assert(a:status().closed and a:status().regions==0 and not owners.a.fn and next(loaded)==nil)
rejected('closed',a:invalidateRegions())
rejected('closed',a:onRegion(marker))
a=client('a')
assert(a:onRegion(marker,options(4,4)))
check(mark(128,80,2))

-- Deterministic churn with one and two-region rows, all Z levels, and
-- repeated eviction. The visible origin skips by at least one region.
local start=calls
for i=1,2048 do
    local x=16*(1+i%7)
    local y=16*(1+(i//7)%5)
    local z=(i//35)%D
    move(x-8,y-7,z)
    local expected=mark(x,y,z)
    if x+16<W then expected=expected..mark(x+16,y,z) end
    check(expected)
    local info=a:status()
    assert(not info.error and info.pending==0 and info.regions<=4)
end
assert(calls>start+1024)
assert(a:stop() and next(loaded)==nil)
print(('PASS %d Lua region frames including 2048 churn frames, %d refused API writes, %d invalid providers')
    :format(frames,failures,#broken))
home()
assert(loadfile(dir..'/dynamic-cases.lua'))(map,driver,client,frame,move,home,tile,bytes,rejected,check)
