-- A map with a negative viewport origin and a narrower, offset UI grid.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,graphics=false,false
local w,h=100,34
local view={x1=-2,y1=10,x2=27,y2=36,z=3}
local calls,errors,modules={},{},{}
local function ready() return loaded end
df={global={world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,fallback) return fallback end},
    printerr=function(s) errors[#errors+1]=s end,
    maps={getTileSize=function() return 25,30,5 end},
    screen={
        getWindowSize=function() return w,h end,
        inGraphicsMode=function() return graphics end,
        paintString=function(p,x,y,s,map)
            assert(not map and x>=0 and y>=0 and x+#s<=w and y<h)
            if s=='bad paint' then error('simulated UI error') end
            calls[#calls+1]={x=x,y=y,s=s,pen=p}
        end,
        paintTile=function(p,x,y,ch,t,map)
            calls[#calls+1]={x=x,y=y,ch=ch,t=t,map=map,pen=p}
        end,
    }}
package.loaded.gui={get_interface_rect=function() return {x1=4,y1=1,width=w-8,height=h-2} end}
package.loaded['gui.dwarfmode']={Viewport={get=function() return view end}}
package.loaded['gui.dialogs']={showMessage=function()
    return {open=true,isActive=function(self) return self.open end,
        dismiss=function(self) assert(self.open) self.open=false end}
end}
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
assert(aw.RENDER_API==1 and not render.visible() and #aw.renderStatus()==0)
loaded=true
local a,b=aw.mod('alpha'),aw.mod('beta')
local v=a:viewport()
assert(v.width==92 and v.height==32 and v.screen_width==100 and v.left==4)
v.map.x1=120
local pos={x=0,y=13,z=3}
local p=a:mapToScreen(pos)
assert(p.x==2 and p.y==3)
assert(not a:mapToScreen{x=1,y=13,z=2} and not a:mapToScreen{x=25,y=12,z=3})
assert(not a:screenToMap(1,0) and not a:screenToMap(3,20) and not a:screenToMap(.5,1))
assert(a:screenToMap(26,19).x==24)
local function draw()
    calls={}
    render.draw()
    return #calls
end
local stale
b:onRender('a',function(f)
    assert(f.width==w-8 and f.height==h-2)
    f:text(-1,-1,'END',12)
end)
a:onRender('b',function(f)
    stale=f
    assert(not render.visible())
    render.draw() -- reentrant paint is ignored
    assert(f:screenToMap(2,3).y==pos.y and f:mapToScreen(pos).x==2)
    assert(f:mark(pos,'!',11) and not f:mark{x=25,y=12,z=3})
    f:text(f.width-2,0,'clip')
    f:text(0,f.height,'outside')
end)
a:onRender('a',function(f) f:text(0,0,'first') end)
b:onRender('under',function(f) f:icon(1,1,'warning') end,{layer=-1})
assert(render.visible() and draw()==5)
assert(calls[1].s=='!' and calls[2].s=='first' and calls[2].x==4)
assert(calls[3].map and calls[3].x==2 and calls[3].y==3 and calls[3].ch==33)
assert(calls[4].s=='cl' and calls[5].s=='END' and calls[5].x==93 and calls[5].y==32)
assert(calls[5].pen.fg==4 and calls[5].pen.bold and not pcall(stale.text,stale,0,0,'late'))
local row=aw.renderStatus('beta')[1]
assert(row.fallbacks==1 and row.state=='active')
row.state='failed'
assert(aw.renderStatus('beta')[1].state=='active')
w,h=21,9
assert(draw()==5 and calls[5].x==14 and calls[5].y==7)
assert(a:offRender('b') and not a:offRender('b'))
view=nil
assert(not a:viewport().map and not a:mapToScreen(pos) and draw()==3)
w=0
assert(not a:viewport() and draw()==0)
w=100
a:clear()
b:clear()
assert(not render.visible() and #aw.renderStatus()==0)

-- Recheck leases at flush time, even for commands staged by an earlier layer.
local count=0
a:onRender('held',function(f) count=count+1;f:text(0,0,'held') end,{resource='caption'})
assert(not render.visible() and aw.renderStatus()[1].state=='waiting')
assert(a:claimMany({'caption','icon'},1))
b:onRender('take',function() b:claim('icon',10) end,{layer=2})
assert(draw()==0 and count==1 and aw.renderStatus()[1].frames==0)
assert(draw()==0 and count==1)
b:clear()
assert(draw()==1 and count==2)
a:clear()
a:onRender('swap',function(f)
    f:text(0,0,'old')
    a:onRender('swap',function(nextframe) nextframe:text(0,0,'new') end)
    b:offRender('removed')
end)
b:onRender('removed',function() error('removed layer ran') end)
assert(draw()==0 and draw()==1 and calls[1].s=='new' and #errors==0)
a:onRender('broken',function(f) f:text(0,0,'discard');error('oops') end)
b:onRender('native',function(f) f:text(0,0,'bad paint') end)
b:onRender('limit',function(f) for i=1,129 do f:text(1,1,'a') end end)
b:onRender('ok',function(f) f:text(2,0,'healthy') end)
assert(draw()==2 and #errors==3 and calls[2].s=='healthy')
assert(draw()==2 and #errors==3 and aw.renderStatus('alpha')[1].last_error:find('oops'))
a:onRender('broken',function(f) f:text(0,0,'repaired') end)
assert(draw()==3 and aw.renderStatus()[1].frames==1)
a:clear()
b:clear()

-- A stale bottom tile must not leave half a glyph on the screen.
graphics=true
local uploads=0
dfhack.textures={
    createTileset=function() uploads=uploads+1;return {1,2,3,4} end,
    getTexposByHandle=function(id) return id end,
}
a:onRender('utf',function(f) f:text(-1,-1,'月',15,'moon') end)
assert(draw()==4 and calls[1].x==94 and calls[1].y==6 and not calls[1].map)
assert(draw()==4 and uploads==1)
dfhack.textures.getTexposByHandle=function(id) if id==4 then error('stale') end return id end
assert(draw()==1 and calls[1].s=='moon' and calls[1].x==92 and calls[1].y==7)
dfhack.textures=nil
assert(draw()==1 and calls[1].s=='moon' and aw.renderStatus()[1].fallbacks==2)
local first,closed,other=a:window('A','one'),a:window('A','two'),b:window('B','other')
closed:dismiss()
assert(a:closeWindows()==1 and not first.open and other.open and a:closeWindows()==0)
local last=a:window('A','last')
b:clear()
assert(not other.open and last.open)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not last.open and #aw.renderStatus()==0 and not render.visible())
loaded=true
assert(not pcall(a.viewport,a) and not pcall(a.onRender,a,'old',function() end))
assert(#errors==3)
print('AnvilWeave render, projection, leases, faults, UTF-8, resize and UI cleanup passed')
