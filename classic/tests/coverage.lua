-- Run with stock Lua 5.3. Fake the DF host and native boundary only.
-- Inspect the exact bytes sent by the real Classic compositor.
local folder=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')
local mi={options={},squads={},bottom_mode_selected=-1,current_hover=-1}
local r={origin_x=0,origin_y=4,cur_w=1200,cur_h=800,dispx_z=8,dispy_z=12}
local c={x=40,y=60,z=2}
local p={dimx=150,dimy=66,screen_pixel_x=1200,screen_pixel_y=800,
    tile_pixel_x=8,tile_pixel_y=12,mouse_x=-1,mouse_y=-1}
local g={game={main_interface=mi},gps=p,enabler={renderer=r},world={viewport={corner=c}},
    window_x=c.x,window_y=c.y,window_z=c.z,pause_state=true}
local ui={x1=0,y1=0,width=150,height=66}
local focus={'dwarfmode/Default'}
local state={db={},config={}}
local overlay={get_state=function()return state end,isOverlayEnabled=function()return true end}
local banner=false
local service,packet,submits
local driver={
    atlas=function()end,clear=function()end,
    info=function()return 'software 1 2 3 4 0' end,
    status=function()return 'ok 1200 800 0 1 1 1 0 0 0 128' end,
    submit=function(data,w,h)
        if #data>0 then assert(w==r.cur_w and h==r.cur_h) end
        packet,submits=data,submits+1
    end,
}
local owners={}
local modules={
    anvilweave={API=1,check=function(id)return owners[id]~=nil end,
        mod=function(id)return owners[id] end},
    hosts={info=function()return {platform='windows',df='53.18',dfhack='53.18-r1'} end,
        dimensions=function()return 300,300,10 end},
    runtime={ready=function()return true end,has_client=function()return true end},
    registry={script_origin=function(id)return '@'..id..'.lua' end},
    glyphs={visible=function()return banner end},
    render={
        attach_classic=function(s) service=s;return true end,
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
            -- Header only. Image decoding belongs to the SDL readback tests.
            return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',128,16)..string.rep('\0',9)
        end},
}
local map=setmetatable({
    df={global=g,viewscreen_dwarfmodest={is_instance=function()return true end}},
    dfhack={
        screen={inGraphicsMode=function()return false end},
        findScript=function()return 'mock/anvilweave-ascii.lua' end,
        gui={getCurFocus=function()return focus end,getCurViewscreen=function()return {} end,
            matchFocusString=function(name)return name==focus[1] end,
            getDwarfmodeViewDims=function()
                return {map_x1=0,map_y1=0,map_x2=p.dimx-1,map_y2=p.dimy-1}
            end},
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
assert(loadfile(folder..'/../anvilweave-ascii.lua','t',map))()

local function tile(i,layer)
    return {x=60+i,y=80,z=2,atlas='tiles',index=i,layer=layer}
end
local function client(id,tiles)
    local owner={id=id}
    owners[id]=owner
    function owner:onRender(key,fn) self.fn=fn end
    function owner:offRender() self.fn=nil end
    local h=assert(map.open(owner))
    assert(h:atlas('tiles','fixture.png',16,16)==8)
    assert(h:onFrame(function(v)
        v.ox=-9000 -- a provider must never mutate AW's projection
        return tiles
    end))
    return h
end
local tiles={}
for i=0,7 do tiles[i+1]=tile(i) end
local a=client('a',tiles)
local checks=0
local function check(indices,reason,late,covered)
    local batches={rects={}}
    packet,submits=nil,0
    for _,id in ipairs{'a','b'} do
        local owner=owners[id]
        if owner and owner.fn then owner.fn(batches) end
    end
    if late then late(batches) end
    service.present(batches,covered,batches.rects)
    assert(submits==1,'expected one submit or clear per frame')
    local actual={}
    for i=1,#packet,12 do
        local x,y,w,h,index,slot,opacity=string.unpack('<I2I2I2I2I2BB',packet,i)
        assert(w==p.tile_pixel_x and h==p.tile_pixel_y)
        assert(x==r.origin_x+(60+index-c.x)*w and y==r.origin_y+(80-c.y)*h)
        assert(opacity==255)
        actual[#actual+1]=(slot==1 and 'b' or '')..index
    end
    assert(table.concat(actual)==indices,'expected '..indices..', got '..table.concat(actual))
    local stats=assert(map.stats())
    assert(stats.last_batch==(reason or 'submitted'),stats.last_batch)
    checks=checks+1
end

local full='01234567'
check(full)
local function blocked(obj,key,value,why)
    local saved=obj[key]
    obj[key]=value
    local view,reason=map.viewport()
    assert(not view and reason==why)
    check('',why)
    local snapshot,guard=map.coverage()
    assert(#snapshot==0 and guard==why and map.stats().guard==why)
    obj[key]=saved
end
blocked(mi.options,'open',true,'ui')
blocked(mi.squads,'open',true,'ui')
blocked(mi,'bottom_mode_selected',0,'ui')
blocked(focus,2,'dwarfmode/Squads','ui')
blocked(mi,'hover_instructions_on',true,'hover')
blocked(mi,'current_hover_alert',true,'hover')
blocked(mi,'hover_announcement_alert',true,'hover')
blocked(mi,'current_hover',0,'hover')
blocked(p,'top_in_use',true,'ui_layer')
blocked(r,'cur_w',1280,'transition')
check('','aw_ui',nil,true)
p.mouse_x,p.mouse_y=21,20
check('0234567')
p.mouse_x,p.mouse_y=-1,-1

local function widget(name,x,w)
    local obj={viewscreens={'other','viewscreen_dwarfmodest/Default'},
        visible=function()error('foreign visibility callback invoked') end,
        frame_rect={x1=x-5,y1=17,width=w,height=1},frame_parent_rect={x1=5,y1=3}}
    state.db[name]={widget=obj}
    state.config[name]={enabled=true}
    return obj
end
local hud=widget('third.party',21,3)
check('04567')
assert(a:status().occluded==3 and a:status().visible==5)
local snapshot=map.coverage()
assert(#snapshot==1 and snapshot[1].x==21 and snapshot[1].y==20)
snapshot[1].x=0
snapshot[2]={}
assert(#map.coverage()==1 and map.coverage()[1].x==21)
local function reserve(frame) assert(map.reserve(frame,23,20,3,1)) end
check('067',nil,reserve)
assert(a:status().occluded==5 and #map.coverage()==2)
state.config['third.party'].enabled=false
check(full)
assert(#map.coverage()==0)
state.config['third.party'].enabled=true
hud.viewscreens='title'
check(full)
hud.viewscreens='all'
hud.visible=false
check(full)
hud.visible=true
hud.frame_rect=nil
check('','overlay_layout')
state.db,state.config={},{}

local note=widget('notes.map_notes',0,0)
note.visible_notes={{screen_pos={x=20,y=20}},{screen_pos={x=27,y=20}}}
local suspend=widget('suspendmanager.overlay',0,0)
suspend.screen_buildings={[56]={x=21,y=20}}
widget('anvilweave-text.translations',23,2)
check('23456')
local building={centerx=61,centery=80,z=2,jobs={[0]={job_type=7,flags={suspend=false}},[1]=true}}
modules['host-buildings']={find=function(id) assert(id==56);return building end,
    complete=function() return true end}
modules.hosts.tile_block=function(x,y,z) return {designation={[x%16]={[y%16]={hidden=false}}}} end
map.df.job_type={ConstructBuilding=7}
check('123456')
building.jobs[0].flags.suspend=true
check('23456')
building.jobs={}
check('123456')
modules.hosts.tile_block=nil
check('23456')
banner=true
check('256')
banner=false
g.pause_state=false
check(full)
state.db,state.config={},{}

-- Move between collection and flush, then check the new frame independently.
check('','transition',function() c.x,g.window_x=41,41 end)
check(full)
ui.x1=15
ui.width=120
check('4567')
ui.x1,ui.width=0,150
p.tile_pixel_x,p.tile_pixel_y,r.dispx_z,r.dispy_z=10,16,10,16
p.screen_pixel_x,p.screen_pixel_y,r.cur_w,r.cur_h=1500,1064,1500,1064
check(full)
check('','transition',function()c.z,g.window_z=1,1 end)
check('','empty')
c.z,g.window_z=2,2
check(full)

-- Distinct layers are sorted globally. Equal layers retain provider and
-- insertion order. The same masked screen cell drops both authors' tiles.
tiles[1].layer=2
tiles[3].layer=-1
local b=client('b',{tile(2,-1),tile(1,2),tile(3,0)})
check('2b2134567b30b1')
check('34567b30',nil,function(frame)assert(map.reserve(frame,20,20,2,1))end)
assert(a:status().occluded==2 and b:status().occluded==2)
assert(b:stop() and a:stop())
assert(#map.coverage()==0 and map.stats().last_batch=='idle')
-- The map is already unavailable in SC_MAP_UNLOADED. Client:offRender
-- requires an active fortress, regardless of state callback ordering.
assert(a:status().closed and not owners.a.fn and not owners.b.fn)
for _,runtime_first in ipairs{false,true} do
    modules.runtime.ready=function()return true end
    local handle=client('loaded',tiles)
    local owner=owners.loaded
    function owner:offRender() error('inactive fortress session') end
    modules.runtime.ready=function()return false end
    if runtime_first then service.release(owner) end
    local done,why=handle:stop()
    assert((runtime_first and not done and why=='closed') or (not runtime_first and done))
    service.release(owner)
    assert(handle:status().closed and map.stats().last_batch=='idle')
end
print('PASS both unload orders with an active Classic channel')
print(('PASS %d simulated Classic frames, UI coverage, snapshot isolation, viewport changes and layer order'):format(checks))
