-- PNG bindings, dynamic texture lifetimes and UI-only input.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,errors,calls,timers={},{},{},{}
local loaded,graphics=true,true
local uploads,deleted,offset,broken,decode,reads=0,0,0,nil,nil,0
local function ready() return loaded end
df={global={world={frame_counter=0},game={main_interface={view_sheets={}}}}}
dfhack={getDFHackVersion=function() return '53.17-r2' end,onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,fallback) return fallback end},
    printerr=function(s) errors[#errors+1]=s end,
    gui={getCurFocus=function() return {'dwarfmode/Default'} end},
    screen={
        getWindowSize=function() return 80,30 end,
        getMousePos=function() return -1,-1 end,
        inGraphicsMode=function() return graphics end,
        paintString=function(_,x,y,s) calls[#calls+1]={x=x,y=y,s=s} end,
        paintTile=function(_,x,y,_,pos,map)
            assert(not map)
            calls[#calls+1]={x=x,y=y,pos=pos}
        end,
    },textures={
        createTileset=function(pixels,width,height,w,h,permanent)
            assert(#pixels==34*34 and width==34 and height==34 and permanent==false)
            assert(pixels[1]==0 and pixels[14]==0xff242124 and pixels[14*34+12]==0xfff8fdff)
            if decode=='fail' then error('decode failed') end
            uploads=uploads+1
            local handles={}
            for i=1,decode=='short' and 1 or (34//w)*(34//h) do handles[i]=uploads*100+i end
            return handles
        end,
        getTexposByHandle=function(handle)
            if handle~=broken then return handle+offset end
        end,
        deleteHandle=function(handles)
            assert(#handles>=1)
            deleted=deleted+1
        end,
    },
    timeout=function(delay,unit,fn)
        assert(delay==2 and unit=='frames')
        timers[fn]=true
        return fn
    end,
    timeout_active=function(fn) timers[fn]=nil end}
package.loaded.gui={get_interface_rect=function() return {x1=10,y1=2,width=60,height=26} end}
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
local function after()
    local current=timers
    timers={}
    for fn in pairs(current) do fn() end
end
local function draw()
    local n=reads
    calls={}
    render.draw()
    assert(n==reads and #errors==0,errors[1])
end
local file=assert(io.open('assets/logo.png','rb'))
local png=file:read('a')
file:close()
local files={['03']=png,copy=png,empty='',bad='wrong',short=png:sub(1,-5),
    huge=png:sub(1,16)..string.pack('>I4',1025)..png:sub(21),oversize=string.rep('x',524289)}
local original=io.open
io.open=function(path,mode)
    local key=path:match('^tests/art/(%w+)%.png$')
    if not key then return original(path,mode) end
    assert(mode=='rb')
    reads=reads+1
    if files[key] then return {read=function(_,n) return files[key]:sub(1,n) end,close=function() end} end
end
assert(aw.ASSET_API==1 and aw.assetStatus().cache.tiles==0)
aw.register('alpha',{version='1.0.0'})
local a,b=aw.mod('alpha'),aw.mod('beta')
local grid={tile_width=17,tile_height=17,fallback='03'}
local function failed(key,why,opts)
    local ok,err=a:registerImage('bad','art/'..key..'.png',opts)
    assert(not ok and err==why,err)
end
for _,path in ipairs{'C:/03.png','/a.png','a/../a.png','..\\a.png','a//b.png',
        'x./a.png','./a.png','art/nul.png','art/COM1.png','art/a\0.png','x.jpg','x:1.png'} do
    assert(not pcall(a.registerImage,a,'bad',path))
end
for _,opts in ipairs{{tile_width=1},{tile_width=0,tile_height=2},{fallback='月'},{x=1}} do
    assert(not pcall(a.registerImage,a,'bad','art/03.png',opts))
end
assert(reads==0 and #aw.assetStatus().entries==0)
failed('missing','missing')
for _,key in ipairs{'empty','bad','short'} do failed(key,'invalid_png') end
for _,key in ipairs{'huge','oversize'} do failed(key,'too_large') end
failed('03','grid_mismatch',{tile_width=5,tile_height=1})
failed('03','too_many_tiles',{tile_width=1,tile_height=1})
graphics=false
failed('03','graphics_off')
graphics=true
decode='fail'
failed('03','decode_failed')
decode=nil
assert(uploads==0 and a:removeImage('bad') and not a:removeImage('bad'))
-- Registered paths follow the declaration, even from another helper.
local helper=assert(load("return function(a,opts) return a:registerImage('logo','art/03.png',opts) end",'@other/helper.lua'))()
assert(helper(a,grid))
assert(b:registerImage('logo','art\\copy.png',grid))
assert(uploads==1 and aw.assetStatus().cache.reuses==1)
local report=aw.assetStatus()
assert(#report.entries==2 and report.entries[1].owner=='alpha' and report.entries[1].refs==2)
assert(not report.entries[1].handles and not report.cache.handles and report.cache.tiles==4)
report.entries[1].key='oops'
assert(aw.assetStatus('alpha').entries[1].key=='logo')
local clicks=0
a:onRender('draw',function(f)
    f:imageButton('hit',-1,-1,'logo',function(e) if e.kind=='activate' then clicks=clicks+1 end end)
    assert(not pcall(a.removeImage,a,'logo') and not pcall(a.registerImage,a,'logo','art/03.png'))
end)
b:onRender('draw',function(f)
    f:image(1,1,'logo',3)
    f:image(59,25,'logo')
end)
draw()
assert(#calls==6 and calls[1].x==68 and calls[1].y==26 and calls[4].pos==104)
assert(calls[5].pos==103 and calls[6].pos==101 and calls[6].x==69 and calls[6].y==27)
assert(aw.inputStatus('alpha')[1].height==2 and a:activateInput('draw','hit') and clicks==1)
broken=104
draw()
assert(#calls==3 and calls[1].s=='03' and calls[2].pos==103 and calls[3].s=='0')
assert(aw.inputStatus('alpha')[1].height==1 and aw.assetStatus('alpha').entries[1].last_fallback=='texture_unavailable')
assert(a:activateInput('draw','hit') and clicks==2)
broken,offset=nil,1000
draw()
assert(calls[1].pos==1101 and not aw.assetStatus('alpha').entries[1].last_fallback)
graphics=false
draw()
assert(calls[1].s=='03' and aw.assetStatus('alpha').entries[1].last_fallback=='graphics_off')
graphics=true
local ok,why=a:registerImage('logo','art/missing.png')
assert(not ok and why=='missing' and aw.assetStatus('alpha').entries[1].reload_error==why)
draw()
assert(#calls==6 and calls[1].pos==1101)
assert(a:registerImage('logo','art/03.png'))
assert(uploads==2 and aw.assetStatus().cache.tiles==5 and aw.assetStatus('beta').entries[1].refs==1)
a:clear()
assert(#aw.inputStatus()==0 and aw.assetStatus().cache.retiring==1 and deleted==0)
after()
draw()
assert(#calls==2 and calls[1].pos==1103 and deleted==1)
assert(b:removeImage('logo') and aw.assetStatus().cache.retiring==1)
assert(b:registerImage('logo','art/copy.png',grid))
after()
assert(deleted==1 and uploads==2 and aw.assetStatus().cache.retiring==0)
draw()
assert(calls[1].pos==1103)
assert(not b:registerImage('lost','art/missing.png',{fallback='LOST'}))
b:onRender('draw',function(f)
    f:image(1,1,'lost')
    f:image(1,2,'logo',5)
    f:image(1,3,'not_registered')
end)
draw()
assert(calls[1].s=='LOST' and calls[2].s=='03' and calls[3].s=='?')
assert(aw.assetStatus('beta').entries[1].last_fallback=='index_out_of_range')
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#aw.assetStatus().entries==0 and aw.assetStatus().cache.retiring==1)
after()
assert(deleted==2 and aw.assetStatus().cache.tiles==0 and aw.assetStatus().cache.pixels==0)
loaded=true
local c=aw.mod('gamma')
decode='short'
local short,err=c:registerImage('logo','art/03.png',grid)
assert(not short and err=='decode_failed' and deleted==3 and aw.assetStatus().cache.tiles==0)
decode=nil
assert(c:registerImage('logo','art/03.png',grid))
dfhack.textures.deleteHandle=function() error('lost device') end
c:clear()
after()
local cache=aw.assetStatus().cache
assert(cache.release_errors==1 and cache.sheets==0 and cache.tiles==4)
assert(c:registerImage('logo','art/03.png',grid) and uploads==5)
-- An entry still within its release grace period counts against both caps.
local pool=reqscript('internal/anvilweave/assets').new(function(v) return v end)
local function attempt(key,origin)
    return pool:register(c,origin,key,'art/03.png',grid)
end
local origin='@tests/client.lua'
local loaded_here,reason=attempt('origin',nil)
assert(not loaded_here and reason=='no_origin')
pool.tiles=4093
assert(select(2,attempt('tiles',origin))=='limit')
pool.tiles=0
pool.pixels=4*1024*1024-34*34+1
assert(select(2,attempt('pixels',origin))=='limit')
assert(uploads==5)
pool.pixels=0
local create=dfhack.textures.createTileset
dfhack.textures.createTileset=nil
assert(select(2,attempt('unsupported',origin))=='unsupported')
dfhack.textures.createTileset=create
assert(attempt('a',origin))
pool.tiles=4096
assert(attempt('b',origin) and uploads==6)
dfhack.timeout=function() error('no timer on shutdown') end
pool:clear(c)
assert(pool:report().cache.release_errors==1 and pool:report().cache.sheets==0)
assert(select(2,attempt('retry',origin))=='limit' and uploads==6)
io.open=original
print('AnvilWeave PNG validation, isolation, shared grids, fallback, buttons and deferred release passed')
