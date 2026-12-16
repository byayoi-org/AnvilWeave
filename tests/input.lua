-- Overlapping layers, capture, teardown, deferred hotkeys and native focus.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,errors,events,calls={},{},{},{}
local loaded,graphics=false,false
local w,h,x,y=80,30,13,6
local focus='dwarfmode/Default'
local function ready() return loaded end
local enabler={mouse_lbut_down=0}
local mi={view_sheets={}}
df={global={enabler=enabler,world={frame_counter=0},game={main_interface=mi}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,fallback) return fallback end},
    printerr=function(s) errors[#errors+1]=s end,
    gui={getCurFocus=function() return {focus} end},
    screen={
        getWindowSize=function() return w,h end,
        getMousePos=function() return x,y end,
        inGraphicsMode=function() return graphics end,
        paintString=function(_,sx,sy,s)
            if s=='ERROR' then error('failed paint') end
            calls[#calls+1]={x=sx,y=sy,s=s}
        end,
        paintTile=function() end,
    }}
package.loaded.gui={get_interface_rect=function() return {x1=10,y1=2,width=w-20,height=h-4} end}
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
local left,right,select_key={_MOUSE_L=true},{_MOUSE_R=true},{SELECT=true}
assert(aw.INPUT_API==1 and #aw.inputStatus()==0 and not render.feed(left))
loaded=true
local a,b=aw.mod('alpha'),aw.mod('beta')
local function fire(e)
    assert(not render.feed(left))
    events[#events+1]=e
end
local function draw()
    calls={}
    render.draw()
end
local function last(kind)
    local e=assert(events[#events])
    assert(e.kind==kind,e.kind)
    return e
end
a:onRender('hud',function(f)
    f:button('first',2,4,'Hello',fire,{tooltip='bottom'})
    f:region('second',3,4,2,2,fire)
end)
b:onRender('hud',function(f)
    f:button('top',3,4,'New',fire,{keyboard=true,right=true,tooltip='top hint'})
end,{layer=1})
assert(not render.feed(left))
draw()
assert(render.input_active() and calls[#calls].s=='top hint' and #aw.inputStatus()==3)
local row=aw.inputStatus('beta')[1]
assert(row.hovered and row.width==3 and row.x==3 and row.y==4 and not row.focused)
row.width=500
assert(aw.inputStatus('beta')[1].width==3)
assert(not render.feed(select_key) and not render.feed{CUSTOM_A=true})
assert(render.feed(left) and #events==1)
local e=last('click')
assert(e.key=='top' and e.x==3 and e.y==4 and e.focused and e.inside)
assert(not a:blurInput() and render.feed(select_key) and last('activate').key=='top')
assert(render.feed(right) and last('right').key=='top')
assert(render.feed{LEAVESCREEN=true} and not render.feed{LEAVESCREEN=true})
assert(not a:activateInput('hud','top') and b:activateInput('hud','top'))
assert(not render.feed(select_key))
draw()
assert(aw.inputStatus('beta')[1].events==4)
assert(render.feed(left) and b:blurInput() and not render.feed(select_key))
x=9
assert(not render.feed(left) and not render.feed(right))
x=13
b:offRender('hud')
assert(render.feed(left) and last('click').key=='second' and not render.feed(right))
assert(not render.feed(select_key))
x=15
assert(render.feed(left) and last('click').key=='first')
w=72
assert(not render.feed(left) and #aw.inputStatus()==0)
draw()
mi.view_sheets.entering_building_job_filter=true
assert(not render.feed(left) and not a:activateInput('hud','first'))
mi.view_sheets.entering_building_job_filter=false
draw()
a:clear()
assert(not render.input_active())

-- Last valid buttons only. Actual painted fallback length and clipping matter.
a:onRender('clip',function(f)
    f:button('utf',-1,-1,'月',fire,{fallback='Moon',tooltip='UTF'})
    f:button('clip',f.width-1,2,'long',fire)
    f:region('hidden',f.width,0,3,3,fire)
end)
draw()
local rows=aw.inputStatus()
assert(#rows==2 and rows[1].width==4 and rows[1].x==48 and rows[2].width==1)
x,y=58,27
assert(render.feed(left))
graphics=true
dfhack.textures={createTileset=function() return {1,2,3,4} end,getTexposByHandle=function(t) return t end}
assert(not render.feed(left))
draw()
assert(aw.inputStatus()[1].width==2 and aw.inputStatus()[1].height==2 and not render.feed(left))
x,y=60,26
draw()
assert(calls[#calls].s=='UTF' and calls[#calls].y+1<y)
assert(render.feed(left) and last('click').key=='utf')
a:clear()
graphics=false

-- Capture follows the logical key across renders, including outside bounds.
x,y=13,6
a:onRender('drag',function(f)
    f:region('handle',2,4,3,1,fire,{drag=true})
end,{resource='panel'})
assert(a:claim('panel',1))
draw()
local function start()
    x,y=13,6
    enabler.mouse_lbut_down=1
    assert(render.feed(left) and last('press').dx==0)
    assert(aw.inputStatus()[1].captured and not a:activateInput('drag','handle'))
end
start()
x,y=30,18
assert(render.feed{_MOUSE_L_DOWN=true})
assert(last('drag').dx==17 and last('drag').dy==12 and not last('drag').inside)
local n=#events
draw()
assert(#events==n)
enabler.mouse_lbut_down=0
draw()
assert(last('release').dx==17 and not aw.inputStatus()[1].captured)
start()
assert(render.feed(right) and last('cancel').reason=='escape')
start()
focus='dfhack/lua/modal'
render.check_input()
assert(last('cancel').reason=='focus' and not render.feed(left))
focus='dwarfmode/Default'
assert(not render.feed(left))
draw()
start()
h=h+1
draw()
assert(last('cancel').reason=='resize')
start()
x,y=nil,nil
draw()
assert(last('cancel').reason=='pointer')
start()
n=#events
assert(b:claim('panel',2))
render.check_input()
assert(not render.input_active() and #events==n and not render.feed(left))
assert(b:release('panel'))
draw()
assert(not aw.inputStatus()[1].captured)
start()
render.disable_input()
assert(last('cancel').reason=='disabled' and not render.input_active())
a:clear()

-- Partial paints, callback failure and registration changes never publish stale hits.
a:onRender('bad',function(f)
    f:button('bad',3,4,'OK',fire)
    f:text(1,1,'ERROR')
end)
a:onRender('dup',function(f)
    f:region('same',2,2,2,2,fire)
    f:region('same',3,3,3,3,fire)
end)
draw()
assert(#errors==2 and #aw.inputStatus()==0 and not render.feed(left))
a:onRender('ok',function(f)
    f:button('broken',3,4,'FAIL',function() error('input failure') end,{keyboard=true})
    f:button('working',10,4,'OK',fire)
end)
draw()
assert(render.feed(left) and #errors==3 and not render.feed(select_key))
draw()
assert(not render.feed(left) and aw.inputStatus()[1].last_error:find('input failure'))
assert(aw.inputStatus()[1].state=='failed' and a:activateInput('ok','working'))
assert(aw.renderStatus('alpha')[3].state=='active')
a:onRender('ok',function(f)
    f:button('broken',3,4,'OK',function() a:offRender('ok') end)
end)
assert(not render.feed(left))
draw()
assert(render.feed(left) and not render.feed(left) and #aw.inputStatus()==0)
-- Scroll is local to the top hit and must not steal unrelated keys.
a:onRender('wheel',function(f)
    f:region('under',2,4,4,2,fire,{scroll=true})
end)
b:onRender('wheel',function(f)
    f:region('cover',2,4,4,2,fire)
end)
draw()
assert(not render.feed{CONTEXT_SCROLL_UP=true})
b:offRender('wheel')
assert(render.feed{CONTEXT_SCROLL_UP=true} and last('scroll').delta==-1 and not last('scroll').page)
assert(render.feed{CONTEXT_SCROLL_PAGEDOWN=true} and last('scroll').delta==1 and last('scroll').page)
assert(not render.feed{STANDARDSCROLL_UP=true})
a:offRender('wheel')
a:onRender('last',function(f) f:region('all',0,0,40,25,fire,{drag=true}) end)
draw()
assert(render.feed(left))
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#aw.inputStatus()==0 and not render.feed(left))
loaded=true
assert(not pcall(a.activateInput,a,'last','all') and #errors==3)
print('AnvilWeave input routing, drag, focus, hover, ownership and failure isolation passed')
