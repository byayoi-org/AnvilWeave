-- Deterministic clocks, real PNG decoding and simulated host textures.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local ms,loaded,graphics=0,true,true
local calls,errors,timers,modules={},{},{},{}
local uploads,released,reads=0,0,0
local fail
local function ready() return loaded end
df={global={world={frame_counter=0},game={main_interface={view_sheets={}}}}}
dfhack={getDFHackVersion=function() return '53.17-r2' end,onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    getTickCount=function() return ms end,printerr=function(s) errors[#errors+1]=s end,
    persistent={getSiteData=function(_,fallback) return fallback end},
    gui={getCurFocus=function() return {'dwarfmode/Default'} end},
    screen={getWindowSize=function() return 80,30 end,getMousePos=function() return -1,-1 end,
        inGraphicsMode=function() return graphics end,
        paintString=function(_,x,y,s) calls[#calls+1]={x=x,y=y,text=s} end,
        paintTile=function(_,x,y,_,pos,map)
            assert(not map and x>=0 and y>=0 and x<80 and y<30)
            calls[#calls+1]={x=x,y=y,tile=pos}
        end},
    textures={
        createTileset=function(pixels,w,h,tw,th,permanent)
            if fail then error('texture allocation failed') end
            assert(#pixels==w*h and not permanent and w==34)
            if h==34*7 then
                for k=1,7 do
                    local first=(k-1)*34*34
                    assert(pixels[first+1]==0)
                    assert(pixels[first+14]==(0x242124|(((255*k+4)//8)<<24)))
                end
            else assert(h==34) end
            uploads=uploads+1
            local handles={}
            for i=1,(w//tw)*(h//th) do handles[i]=uploads*100+i end
            return handles
        end,
        getTexposByHandle=function(h) return h end,
        deleteHandle=function(h) released=released+#h end},
    timeout=function(n,unit,fn)
        assert(n==2 and unit=='frames')
        timers[fn]=true
        return fn
    end,
    timeout_active=function(fn) timers[fn]=nil end}
package.loaded.gui={get_interface_rect=function() return {x1=0,y1=0,width=80,height=30} end}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local render=reqscript('internal/anvilweave/render')
assert(aw.ANIMATION_API==1 and #aw.animationStatus()==0)
local a,b=aw.mod('alpha'),aw.mod('beta')
local function draw()
    calls={}
    local n=reads
    render.draw()
    assert(reads==n,'unexpected file access in a draw')
    return #calls
end
local function advance(delta,ticks)
    ms=(ms+delta)&0xffffffff
    df.global.world.frame_counter=df.global.world.frame_counter+(ticks or 0)
    return draw()
end
local function drain()
    local pending=timers
    timers={}
    for fn in pairs(pending) do fn() end
end
local function status(client) return assert(aw.animationStatus((client or a).id)[1]) end
local open=io.open
io.open=function(path,mode)
    if path=='tests/art/03.png' then
        reads=reads+1
        return open('assets/logo.png',mode)
    end
    return open(path,mode)
end
local grid={tile_width=17,tile_height=17,fallback='03'}
assert(a:registerImage('logo','art/03.png',grid) and b:registerImage('logo','art/03.png',grid))
local events={}
local function capture(e)
    events[#events+1]=e
    render.draw() -- attempts to recurse while dispatching must be inert
end
local frames={1,2,4,3}
local spec={image='logo',frames=frames,x=-1,y=-1,duration=400,dx=-12,dy=-4,
    loop=true,fade_in=100,fade_out=100,easing='linear',on_event=capture}
assert(a:playAnimation('spin',spec))
assert(uploads==2 and aw.assetStatus().cache.tiles==32 and aw.assetStatus().entries[2].fade_ready)
frames[2]=4
spec.dx=0
assert(draw()==0 and events[1].kind=='start' and status().opacity==0)
assert(advance(50)==1 and calls[1].tile==213 and calls[1].x==77 and calls[1].y==28)
assert(status().opacity==0.5 and #events==1)
assert(advance(50)==1 and calls[1].tile==102 and calls[1].x==76)
assert(events[2].kind=='frame' and events[2].frame==2 and events[2].tile==2)
events[2].frame=99
status().frame=77
assert(status().frame==2)
assert(advance(1300)==1 and events[3].kind=='loop' and events[3].loops==3 and #events==3)
assert(calls[1].tile==104 and status().cycle==3)
assert(a:pauseAnimation('spin') and not a:pauseAnimation('spin'))
assert(advance(8000)==1 and status().state=='paused' and status().elapsed==200)
assert(a:seekAnimation('spin',350) and draw()==1 and calls[1].tile==215)
assert(events[4].kind=='seek' and status().opacity==0.5)
assert(a:resumeAnimation('spin') and not a:resumeAnimation('spin'))
assert(advance(50)==0 and events[5].kind=='loop' and events[5].loops==1)
assert(b:playAnimation('spin',{image='logo',clock='ticks',duration=10,dx=10,fade_in=2}))
assert(uploads==2 and advance(200)==1 and status(b).elapsed==0)
assert(advance(0,5)==5 and status(b).dx==5 and status(b).opacity==1)
assert(advance(0,5)==5 and #aw.animationStatus(b.id)==0 and calls[2].x==10)
assert(a:stopAnimation('spin') and not a:stopAnimation('spin') and draw()==0)
-- A visible fallback clips at the left edge. It must not wrap to the right edge.
assert(not a:registerImage('missing','art/missing.png',{fallback='ABC'}))
assert(a:playAnimation('fallback',{image='missing',dx=-3,duration=30}))
assert(advance(10)==1 and calls[1].x==0 and calls[1].text=='BC')
assert(advance(20)==0 and #aw.animationStatus()==0)
assert(a:playAnimation('clip',{image='logo',dx=-2,duration=20}))
assert(advance(10)==2 and calls[1].x==0 and calls[1].tile==102)
assert(advance(10)==0)
-- Clock rollover, backward corrections, same-key replacement from a finish callback.
ms=0xfffffffa
local fired=0
assert(a:playAnimation('chain',{image='logo',duration=10,on_event=function(e)
    if e.kind=='finish' then
        fired=fired+1
        assert(a:playAnimation(e.key,{image='logo',duration=25,frames={4},loop=true}))
    end
end}))
assert(advance(8)==4 and status().elapsed==8)
ms=1
assert(draw()==4 and status().elapsed==8)
assert(advance(2)==4 and fired==1 and status().duration==25)
assert(draw()==1 and calls[1].tile==104 and fired==1)
for _,bad in ipairs{{duration=0},{frames={}},{frames={1,0}},{frames={[2]=2}},
        {frames={1,2,x=3}},{loop=1},{clock='days'},{dx=1.5},{easing='bad'},
        {on_event=true},{bogus=true},{duration=10,fade_in=6,fade_out=5}} do
    bad.image='logo'
    assert(not pcall(a.playAnimation,a,'chain',bad))
end
assert(not pcall(a.seekAnimation,a,'chain',26) and status().duration==25)
assert(a:stopAnimation('chain'))
-- Post-commit events recheck identity, client liveness and resource claims.
local stale=0
assert(a:playAnimation('first',{image='logo',layer=-1,on_event=function()
    assert(b:stopAnimation('last'))
end}))
assert(b:playAnimation('last',{image='logo',on_event=function() stale=stale+1 end}))
assert(draw()==8 and stale==0 and #aw.animationStatus()==1)
assert(a:stopAnimation('first'))
assert(a:playAnimation('held',{image='logo',resource='caption',on_event=capture}))
assert(status().state=='waiting' and draw()==0)
assert(a:claim('caption',1))
b:onRender('take',function() b:claim('caption',10) end,{layer=10})
assert(draw()==0 and status().draws==0)
b:clear()
assert(a:stopAnimation('held'))
-- A broken event callback only stops its animation. Normal render keys can match.
a:onRender('bad',function(f) f:image(1,1,'logo',1) end)
assert(a:playAnimation('bad',{image='logo',on_event=function() error('event failure') end}))
assert(draw()==5 and #errors==1 and status().state=='failed')
assert(draw()==1 and #errors==1 and status().last_error:find('event failure'))
assert(a:playAnimation('bad',{image='logo',frames={1},loop=true,fade_in=50}))
assert(a:offRender('bad') and draw()==0)
assert(a:registerImage('logo','art/03.png')) -- replacement while a fade is active
assert(uploads==4 and aw.assetStatus('alpha').entries[1].fade_ready)
assert(advance(25)==1 and calls[1].tile==404)
drain()
assert(released==32 and aw.assetStatus().cache.tiles==8)
fail=true
assert(not a:registerImage('logo','art/03.png',grid))
assert(draw()==1 and calls[1].tile==404)
fail=nil
a:clear()
drain()
assert(released==40 and #aw.animationStatus()==0 and aw.assetStatus().cache.tiles==0)
assert(a:registerImage('logo','art/03.png',grid))
assert(a:playAnimation('hold',{image='logo',loop=true}))
fail=true
local ok,why=a:playAnimation('hold',{image='logo',fade_in=25})
assert(not ok and why=='decode_failed' and status().loop)
fail=nil
assert(a:stopAnimation('hold'))
-- Owner limits and atomic replacement at capacity. No ticking while idle.
for i=1,8 do assert(a:playAnimation('all'..i,{image='logo'})) end
assert(select(2,a:playAnimation('all9',{image='logo'}))=='animation_limit')
assert(a:playAnimation('all1',{image='logo'}))
a:clear()
for i=1,16 do assert(b:playAnimation('tile'..i,{image='other',frames={1}})) end
assert(select(2,b:playAnimation('tile17',{image='other',frames={1}}))=='animation_limit')
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
drain()
loaded=true
assert(not pcall(b.stopAnimation,b,'tile1') and #aw.animationStatus()==0)
assert(aw.assetStatus().cache.tiles==0 and not render.visible() and not next(timers))
-- Global limits apply across unrelated owners. Reclaim slots immediately.
local clients={}
for i=1,9 do clients[i]=aw.mod('budget_'..i) end
for i=1,8 do
    for j=1,16 do
        assert(clients[i]:playAnimation('a'..j,{image='missing',frames={1},loop=true}))
    end
end
assert(#aw.animationStatus()==128)
assert(select(2,clients[9]:playAnimation('extra',{image='missing',frames={2}}))=='animation_limit')
clients[5]:clear()
assert(clients[9]:playAnimation('extra',{image='missing',frames={2}}))
for _,c in ipairs(clients) do c:clear() end
for i=1,4 do
    for j=1,8 do assert(clients[i]:playAnimation('grid'..j,{image='missing'})) end
end
assert(select(2,clients[5]:playAnimation('extra',{image='missing'}))=='animation_limit')
for _,c in ipairs(clients) do c:clear() end
-- Replacing a later callback from an earlier event invalidates its pending event.
local first,second=clients[1],clients[2]
local old_count,new_count=0,0
assert(first:playAnimation('one',{image='missing',layer=-10,on_event=function()
    assert(second:playAnimation('two',{image='missing',on_event=function() new_count=new_count+1 end}))
end}))
assert(second:playAnimation('two',{image='missing',on_event=function() old_count=old_count+1 end}))
assert(draw()==2 and old_count==0 and new_count==0)
assert(draw()==2 and old_count==0 and new_count==1)
first:clear()
second:clear()
assert(not render.visible())
-- The unsafe native entry point must never run for r1 or an unknown host.
local assets=reqscript('internal/anvilweave/assets')
local ui=reqscript('internal/anvilweave/host-ui')
local deletes=0
dfhack.textures.deleteHandle=function() deletes=deletes+1 error('native entry must not be called') end
dfhack.getDFHackVersion=function() return '53.17-r1' end
local pool=assets.new(function(v) return v end)
local before=uploads
local owner={id='isolated'}
local function load_logo()
    assert(pool:register(owner,'@tests/host.lua','a','art/03.png',grid,true))
end
for i=1,24 do
    load_logo()
    assert(pool:report().cache.tiles==32)
    pool:clear(owner)
    drain()
    local c=pool:report().cache
    assert(c.lifetime=='process' and c.retained_tiles==32 and c.tiles==0 and c.retired==i)
    assert(c.retained_pixels==34*34*8 and c.released==0 and c.release_errors==0)
    assert(uploads==before+2 and deletes==0)
end
dfhack.getDFHackVersion=nil
assert(assets.new(function(v) return v end)==pool and ui.texture_lifetime()=='process')
assert(not ui.release_sheet({}) and deletes==0)
pool.tiles=4096
assert(select(2,pool:register(owner,'@tests/host.lua','b','art/03.png'))=='limit')
load_logo()
assert(uploads==before+2 and deletes==0)
io.open=open
print('AnvilWeave animations, clocks, fades, sequence, controls, lifecycle, event isolation and limits passed')
