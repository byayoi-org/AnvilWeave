-- Stock Lua 5.3. Exercise the real retained API and inspect its native byte
-- stream without touching a game, save, renderer or filesystem outside this tree.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local c={x=32,y=64,z=5}
local mi={options={},squads={},bottom_mode_selected=-1,current_hover=-1}
local p={dimx=150,dimy=66,screen_pixel_x=1200,screen_pixel_y=800,
    tile_pixel_x=8,tile_pixel_y=12,mouse_x=-1,mouse_y=-1}
local r={origin_x=0,origin_y=4,cur_w=1200,cur_h=800,dispx_z=8,dispy_z=12}
local g={gps=p,game={main_interface=mi},world={viewport={corner=c}},enabler={renderer=r}}
local function move(x,y,z)
    c.x,c.y,c.z=x,y,z
    g.window_x,g.window_y,g.window_z=x,y,z
end
move(c.x,c.y,c.z)
local ui={x1=0,y1=0,width=150,height=66}
local overlay={isOverlayEnabled=function() return true end,
    get_state=function() return {db={},config={}} end}
local owners,service,loaded,packet={},{},{}
local driver={
    atlas=function(slot,b) loaded[slot]=#b>0 or nil end,
    clear=function()loaded={}end,
    info=function()return 'software 1 1 1 36 0' end,
    status=function()return 'ok 1200 800 0 0 0 0 0 0 0 0' end,
    submit=function(data,w,h)
        assert(data=='' or w==r.cur_w and h==r.cur_h)
        packet=data
    end,
}
local modules={
    anvilweave={API=1,check=function(id)return owners[id]~=nil end,
        mod=function(id)return owners[id] end},
    hosts={info=function()return {platform='windows',df='53.18',dfhack='53.18-r1'} end,
        dimensions=function()return 512,512,16 end},
    runtime={ready=function()return true end,has_client=function()return true end},
    registry={script_origin=function(id)return '@'..id..'.lua' end},
    render={
        attach_classic=function(s)service=s;return true end,
        stage_classic=function(frame,owner,batch)frame[#frame+1]=batch end,
        reserve_classic=function(frame,x,y,w,h)
            frame.rects[#frame.rects+1]={x,y,w,h}
            return true
        end,
    },
    sha256={digest=function()return '@DLL_SHA256@' end},
    ['media-files']={relative=function(path)return path end,
        read_file=function(_,path)
            local width=path=='small.png' and 16 or 128
            return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',width,16)..string.rep('\0',9)
        end},
}
local map=setmetatable({
    df={global=g,viewscreen_dwarfmodest={is_instance=function()return true end}},
    dfhack={
        screen={inGraphicsMode=function()return false end},
        findScript=function()return 'mock/anvilweave-ascii.lua' end,
        gui={getCurFocus=function()return {'dwarfmode/Default'} end,
            getCurViewscreen=function()return {} end,
            getDwarfmodeViewDims=function()return {map_x1=0,map_y1=0,map_x2=p.dimx-1,map_y2=p.dimy-1} end},
    },
    reqscript=function(path)return assert(modules[path:match('[^/]+$')]) end,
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
    function owner:onRender(key,fn)self.fn=fn end
    function owner:offRender()self.fn=nil end
    local h=assert(map.open(owner))
    assert(h:atlas('tiles','full.png',16,16)==8)
    return h
end
local function tile(id,index,x,y,z,layer,opacity)
    return {id=id,atlas='tiles',index=index,x=x or 53,y=y or 84,z=z or 5,layer=layer,opacity=opacity}
end
-- Independent reference encoding. Expected packets use explicit draw order
-- and explicit world positions. Never read the retained table to build them.
local function bytes(index,x,y,slot,opacity)
    local w,h=p.tile_pixel_x,p.tile_pixel_y
    return string.pack('<I2I2I2I2I2BB',r.origin_x+((x or 53)-c.x)*w,
        r.origin_y+((y or 84)-c.y)*h,w,h,index,slot or 0,opacity or 255)
end
local checks,failures=0,0
local function check(expected,late)
    local batches={rects={}}
    packet=nil
    for _,id in ipairs{'a','b','other'} do
        local owner=owners[id]
        if owner and owner.fn then owner.fn(batches) end
    end
    if late then late(batches) end
    service.present(batches,false,batches.rects)
    checks=checks+1
    assert(packet,'no frame submitted')
    if packet~=expected then
        local diff=1
        while diff<=math.min(#expected,#packet) and packet:byte(diff)==expected:byte(diff) do diff=diff+1 end
        error(('frame %d, expected %d packets, got %d, first different byte %d')
            :format(checks,#expected//12,#packet//12,diff),2)
    end
end
local function rejected(why,result,err)
    assert(result==nil and type(err)=='string' and (not why or err==why),
        ('expected %s, got %s %s'):format(why or 'failure',tostring(result),tostring(err)))
    failures=failures+1
end
local a=client('a')
local function counters(old,blocks,reused)
    local now=a:status()
    assert(now.rebuilt_blocks==old.rebuilt_blocks+blocks and
        now.reused_frames==old.reused_frames+reused,
        ('frame %d, block delta %d (expected %d), reuse delta %d (expected %d)')
        :format(checks,now.rebuilt_blocks-old.rebuilt_blocks,blocks,
            now.reused_frames-old.reused_frames,reused))
    return now
end
local legacy={tile(nil,5)}
assert(a:onFrame(function()return legacy end))
rejected('not_retained',a:patchTiles({},{}))
rejected('not_retained',a:clearTiles())
rejected('duplicate_id',a:setTiles{tile(0,2),tile(0,1)})
check(bytes(5))
assert(a:status().mode=='callback')

-- Equal numeric and string representations are distinct keys. Updates retain
-- their previous order, even when the patch lists those keys in reverse.
local maxid=2147483647
local longid=string.rep('a',61)..'_.-'
local rows={tile(0,1),tile('0',2),tile(maxid,3),tile(longid,4)}
assert(a:setTiles(rows))
rows[1].index,rows[2],rows[3].x,rows[4].atlas=7,nil,2,'gone'
local original=bytes(1)..bytes(2)..bytes(3)..bytes(4)
local prev=a:status()
check(original)
prev=counters(prev,1,0)
check(original)
prev=counters(prev,0,1)
local status=a:status()
assert(status.mode=='retained' and status.retained==4)
status.retained=100
assert(a:status().retained==4)

-- Failed sets and patches leave order, values and count unchanged.
for _,id in ipairs{'','x y','bad/key',string.rep('x',65),-1,0.5,maxid+1,false,{}} do
    rejected(nil,a:setTiles{tile(id,0)})
    rejected(nil,a:patchTiles({tile(0,6)},{id}))
end
rejected(nil,a:setTiles{tile(nil,0)})
rejected(nil,a:setTiles{[1]=tile(0,6),[3]=tile(1,1)})
rejected(nil,a:patchTiles({tile(0,6)},{[2]=maxid}))
rejected(nil,a:patchTiles({tile(0,6),tile('bad',8)},{maxid}))
local bad=tile(1,0)
bad.atlas='missing'
rejected('unknown_atlas',a:patchTiles({tile(0,6),bad},{maxid}))
rejected('duplicate_id',a:setTiles{tile('a',1),tile('a',2)})
rejected('duplicate_id',a:patchTiles({tile(0,2),tile(0,3)},{longid}))
rejected('duplicate_id',a:patchTiles({tile(0,2)},{longid,longid}))
rejected('duplicate_id',a:patchTiles({tile('x',4),tile(0,3)},{0}))
assert(a:status().retained==4)
check(original)
prev=counters(prev,0,1)
local updates={tile(maxid,7),tile(0,6)}
assert(a:patchTiles(updates,{'missing'}))
updates[1].index,updates[2].opacity=1,0
check(bytes(6)..bytes(2)..bytes(7)..bytes(4))
assert(a:patchTiles({}, {'0'}))
assert(a:patchTiles({}, {'0'}))
assert(a:patchTiles({tile('0',5)},{}))
check(bytes(6)..bytes(7)..bytes(4)..bytes(5))
assert(a:patchTiles({tile(maxid,7,nil,nil,nil,-1,128),tile(longid,4,nil,nil,nil,2)},{}))
check(bytes(7,nil,nil,nil,128)..bytes(6)..bytes(5)..bytes(4))
assert(a:clearTiles())
assert(a:status().mode=='retained' and a:status().retained==0)
check('')

-- Camera movements cross the safe boundary. A frame cache must account for
-- changes in z, pitch, centering, pointer, menu and *late* UI reservations.
assert(a:patchTiles({tile('left',1,40),tile('right',2,152),tile('upper',3,53,84,6),
    tile('center',4),tile('zero',7,nil,nil,nil,nil,0)},{}))
check(bytes(1,40)..bytes(4))
move(33,64,5)
check(bytes(2,152)..bytes(4))
move(33,64,6)
check(bytes(3))
move(32,64,5)
local function shield(frame)assert(map.reserve(frame,21,20,1,1))end
check(bytes(1,40),shield)
check(bytes(1,40),shield)
assert(a:status().occluded==1)
local function overlapping(frame)
    shield(frame)
    shield(frame)
    assert(map.reserve(frame,20,20,3,1))
end
check(bytes(1,40),overlapping)
assert(a:status().occluded==1)
prev=a:status()
check(bytes(1,40),overlapping)
counters(prev,0,1)
check(bytes(1,40)..bytes(4))
p.mouse_x,p.mouse_y=8,20
check(bytes(4))
p.mouse_x,p.mouse_y=-1,-1
mi.options.open=true
check('')
assert(a:patchTiles({tile('center',6)},{}))
mi.options.open=false
check(bytes(1,40)..bytes(6))
ui.x1,ui.width=14,122
check('')
ui.x1,ui.width=0,150
p.tile_pixel_x,p.tile_pixel_y,r.dispx_z,r.dispy_z=10,16,10,16
p.screen_pixel_x,p.screen_pixel_y,r.cur_w,r.cur_h=1500,1064,1500,1064
check(bytes(1,40)..bytes(6))
check('',function()move(33,64,5)end)
check(bytes(2,152)..bytes(6))
move(32,64,5)

-- Owners are sorted within each layer. Neither id reuse nor slot recycling
-- allows an invalid retained atlas to leak commands from another author.
assert(a:setTiles{tile(1,0),tile(2,3)})
local b=client('b')
assert(b:setTiles{tile(1,2),tile(2,7,nil,nil,nil,-3)})
local first,second=bytes(7,nil,nil,1),bytes(2,nil,nil,1)
check(first..bytes(0)..bytes(3)..second)
assert(a:atlas('tiles','small.png',16,16)==1)
check(first..second)
assert(a:status().error=='tile')
assert(a:patchTiles({tile(2,0)},{}))
check(first..bytes(0)..bytes(0)..second)
assert(a:remove('tiles'))
local other=client('other')
assert(other:setTiles{tile(1,1)})
check(first..second..bytes(1))
assert(a:status().error=='unknown_atlas')
assert(a:atlas('tiles','full.png',16,16)==8)
check(first..bytes(0,nil,nil,2):rep(2)..second..bytes(1))
assert(a:remove('tiles'))
assert(a:patchTiles({},{1,2}))
assert(a:status().retained==0)
assert(other:stop() and b:stop())
assert(a:atlas('tiles','full.png',16,16)==8)
assert(a:setTiles{tile(1,1)})
check(bytes(1))
assert(a:onFrame(function()
    rejected('drawing',a:patchTiles({},{}))
    return legacy
end))
check(bytes(5))
assert(a:status().mode=='callback' and a:status().retained==0)
legacy[1].index=7
check(bytes(7))
rejected('not_retained',a:patchTiles({},{}))

-- Full viewport crossing storage and map boundaries. The reference list
-- follows insertion order, independent of any chunk or page traversal.
local terrain={}
for y=64,127 do for x=32,159 do
    terrain[#terrain+1]=tile(y*512+x,(x+y)%8,x,y)
end end
assert(a:setTiles(terrain))
local function terrainFrame(shield_x)
    local expected={}
    for y=c.y+7,c.y+56 do for x=c.x+8,c.x+119 do
        if x>=32 and x<=159 and y>=64 and y<=127 and
            not (x==c.x+p.mouse_x and y==c.y+p.mouse_y) and
            not (shield_x and x>=shield_x+c.x and x<shield_x+c.x+4 and y==c.y+20) then
            expected[#expected+1]=bytes((x+y)%8,x,y)
        end
    end end
    check(table.concat(expected),shield_x and function(f)assert(map.reserve(f,shield_x,20,4,1))end)
end
-- Each terrain row is one 128-record block. A pointer move between
-- two rows invalidates both, leaving the other 62 blocks intact.
prev=a:status()
terrainFrame()
prev=counters(prev,64,0)
assert(a:patchTiles({tile(64*512+32,0,32,64)}, {'never_present'}))
terrainFrame()
prev=counters(prev,0,1)
p.mouse_x,p.mouse_y=30,20
terrainFrame()
prev=counters(prev,1,0)
terrainFrame()
prev=counters(prev,0,1)
p.mouse_y=21
terrainFrame()
prev=counters(prev,2,0)
p.mouse_x,p.mouse_y=-1,-1
terrainFrame()
counters(prev,1,0)
terrainFrame(31)
terrainFrame(32)
move(33,65,5)
terrainFrame(32)
move(47,73,5)
terrainFrame(30)
move(24,57,5)
terrainFrame()
move(32,64,5)
terrainFrame()

-- Saturate a frame with eight interleaved indices. Replacing the last tile
-- must not resurrect an old prefix or reorder equal-layer overlaps.
local limit=assert(map.capability()).limit
assert(limit==32768)
local bulk,unit={},{}
for i=1,8 do unit[i]=bytes((i-1)%8) end
for i=1,limit do bulk[i]=tile(i,(i-1)%8) end
assert(a:setTiles(bulk))
local full=table.concat(unit):rep(limit//8)
check(full)
prev=a:status()
rejected('capacity',a:patchTiles({tile(limit+1,1)},{}))
bulk[limit+1]=tile(limit+1,2)
rejected('capacity',a:setTiles(bulk))
check(full)
prev=counters(prev,0,1)
assert(a:patchTiles({tile(limit+1,3)},{limit}))
check(full:sub(1,-13)..bytes(3))
prev=counters(prev,2,0)
assert(a:patchTiles({tile(1,7),tile(4096,1),tile(limit+1,4)},{}))
local expected=bytes(7)..full:sub(13,4095*12)..bytes(1)..full:sub(4096*12+1,-13)..bytes(4)
check(expected)
counters(prev,3,0)
check('',shield)
check(expected)

-- Sparse deletions only touch their own spans. Deleting every other id
-- triggers compaction, after which surviving ids must still target old rows.
prev=a:status()
assert(a:patchTiles({},{1,129,limit+1}))
check(expected:sub(13,128*12)..expected:sub(129*12+1,-13))
counters(prev,3,0)
assert(a:status().retained==limit-3)
local removals,survivors={},{}
for i=2,limit-1 do
    if i%2==1 then removals[#removals+1]=i
    else survivors[#survivors+1]=bytes(i==4096 and 1 or (i-1)%8) end
end
assert(a:patchTiles({},removals))
check(table.concat(survivors))
assert(a:status().retained==#survivors)
assert(a:patchTiles({tile(4096,5),tile(129,1)},{}))
survivors[2048],survivors[#survivors+1]=bytes(5),bytes(1)
check(table.concat(survivors))
assert(a:clearTiles())
check('')
assert(a:setTiles{tile(1,1)})
assert(a:stop())
assert(a:status().closed and next(loaded)==nil and not owners.a.fn)
rejected('closed',a:setTiles{})
rejected('closed',a:patchTiles({},{}))
rejected('closed',a:clearTiles())
local fresh=client('a')
assert(fresh:setTiles{tile(1,2)})
check(bytes(2))
assert(fresh:stop() and next(loaded)==nil)
-- A format 8 actor crosses a corner. Each target carries its own clip
-- and uses the original cell for priority arbitration and mouse coverage.
local target={designation={}}
for x=0,15 do
    target.designation[x]={}
    for y=0,15 do target.designation[x][y]={hidden=false} end
end
modules.hosts.tile_block=function()return target end
modules.art={new=function(f)return {open=f,accepts_effect=function(token)return token=='FLARE' end} end}
modules.boot={track=function()end}
owners.anvilweave=owners.a
local private=map.packs().open
local m=assert(private({id='drift',kind='actors',slot=0,interpolate=true},modules['media-files'].read_file('','full.png')))
assert(m:atlas('tiles','full.png',16,16)==8)
local step=tile('step',3)
step.dx,step.dy=-8,8
local send=true
assert(m:onDelta(function()if send then send=false;return {step},{} end end))
local function shard(x,y)
    return string.pack('<I2I2I2I2I2BB',(x-32)*10,4+(y-64)*16,
        x==53 and 0xa00a or 0xe00a,y==84 and 0xe010 or 0xa010,3,0,255)
end
local lt,rt,lb,rb=shard(52,84),shard(53,84),shard(52,85),shard(53,85)
check(rt..lt..rb..lb)
step.cut,send=6,true
check(rt..lt)
step.cut,send=nil,true
target.designation[4][5].hidden=true
check(rt..lt..rb)
p.mouse_x,p.mouse_y=20,20
check(rt,function(f)assert(map.reserve(f,21,21,1,1)) end)
target.designation[4][5].hidden=false
p.mouse_x,p.mouse_y=-1,-1
check(rt..lt..rb..lb)
step.dx,step.dy,send=nil,nil,true
check(bytes(3))
-- Format 10. A transformed shard refers to a dense per-slot table,
-- including when UI masks or a hidden designation change between paints.
local calls,last=0,nil
driver.warps=function(slot,data)
    assert(slot==0)
    calls,last=calls+1,data
end
step.warp={w=1,h=1,px=8,py=8,x=8,y=8,angle=60,scale=115}
send=true
local tagged=string.pack('<I2I2I2I2I2BB',210,324,0x800a,1,3,0,255)
local function record(angle)
    return string.pack('<BBI2I2i2i2i2I2I2',1,1,8,8,8,8,angle,115,16)
end
check(tagged)
assert(calls==1 and last==record(60))
step.warp.angle=-45
check(tagged)
assert(calls==1 and last==record(60))
send=true
check(tagged)
assert(calls==2 and last==record(-45))
target.designation[5][4].hidden=true
check('')
target.designation[5][4].hidden=false
p.mouse_x,p.mouse_y=21,20
check('')
p.mouse_x,p.mouse_y=-1,-1
check('',function(f)assert(map.reserve(f,21,20,1,1)) end)
check(tagged)
assert(calls==4 and last==record(-45),calls)
step.warp,send=nil,true
check(bytes(3))
-- A fast weapon arc adds samples at fractional ages. Their depth
-- stays below the main stroke even when delta insertion order reverses.
local marks,update=true,true
local a1,a2,a3=tile('a1',0),tile('a2',1),tile('a3',2)
a1.trail_age,a2.trail_age,a3.trail_age=1,2/3,1/3
assert(m:onDelta(function()
    if update then update=false;return marks and {a3,a1,step,a2} or {a1,a3,a2},{} end
end))
check(bytes(0)..bytes(1)..bytes(2)..bytes(3))
a1.trail_age,a3.trail_age,marks,update=0.25,1.5,false,true
check(bytes(2)..bytes(1)..bytes(0)..bytes(3))
assert(m:stop() and next(loaded)==nil)

-- Drive the public emitter through the actual queue, effects provider,
-- retained deltas and clipper. Check the exact bytes submitted to the
-- mocked native driver: four fragments, all bound to a single map tile.
local tick=21
modules['host-time']={tick=function()return tick end}
for _,file in ipairs{'signals','effects'} do
    local mod=setmetatable({reqscript=map.reqscript},{__index=_G})
    assert(loadfile(dir..'/../'..file..'.lua','t',mod))()
    modules[file]=mod
end
local fx=assert(private({id='dust',kind='effects',slot=0,interpolate=true},
    modules['media-files'].read_file('','full.png')))
assert(fx:atlas('art','full.png',16,16)==8)
local provider=assert(modules.effects.compile{format=10,layer=32767,
    rules={['effect[spell:FLARE,style:burst,count:4,life:3]']=1},
    signals=modules.signals.source{FLARE=true}})
assert(fx:onDelta(provider))
local function flare()return map.emitEffect(owners.a,'FLARE',53,84,5) end
rejected('no_effect',map.emitEffect(owners.a,'MISSING',53,84,5))
rejected('not_visible',map.emitEffect(owners.a,'FLARE',53,84,4))
rejected('argument',map.emitEffect(owners.a,'bad',53,84,5))
check('')
local sid=assert(flare())
assert(flare()==sid)
local function burst(distance,alpha)
    local function fragment(w,h)
        return string.pack('<I2I2I2I2I2BB',210,324,w,h,1,0,alpha)
    end
    -- Tagged dimensions store a signed offset above the low ten bits.
    local offset=distance*1024
    return fragment(0xc00a+offset,16)..fragment(10,0xc010+offset)
        ..fragment(0xc00a-offset,16)..fragment(10,0xc010-offset)
end
check(burst(2,255))
check(burst(2,255)) -- paused
check('',function(f)assert(map.reserve(f,21,20,1,1))end)
check(burst(2,255))
tick=tick+1
check(burst(4,170))
p.mouse_x,p.mouse_y=21,20
check('')
p.mouse_x,p.mouse_y=-1,-1
tick=tick+1
check(burst(6,85))
target.designation[5][4].hidden=true
rejected('not_visible',flare())
check('')
target.designation[5][4].hidden=false
check(burst(6,85))
tick=tick+1
check('')
assert(fx:stop() and next(loaded)==nil)
print('PASS simulated emitEffect, particle packet bytes, alpha, pause, UI masks and expiry')
print(('PASS %d incremental frames, %d rejected writes, %d-tile limit'):format(checks,failures,limit))
