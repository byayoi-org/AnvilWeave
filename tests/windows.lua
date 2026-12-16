-- Non-modal window integration, including a fresh map session.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,records,errors={},{},{}
local loaded,fail,writes=false,false,0
local w,h,x,y,focus=122,48,0,0,'dwarfmode/Default'
local function ready() return loaded end
local enabler={mouse_lbut_down=0}
df={global={enabler=enabler,world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    gui={getCurFocus=function() return {focus} end},
    printerr=function(s) errors[#errors+1]=s end,
    persistent={
        getSiteData=function(k) return records[k] end,
        saveSiteData=function(k,v)
            if fail then return false end
            writes=writes+1;records[k]=v
        end,
        deleteSiteData=function(k) if fail then return false end;records[k]=nil end},
    screen={getWindowSize=function() return w,h end,getMousePos=function() return x,y end,
        inGraphicsMode=function() return false end,
        paintString=function(_,sx,sy,s) assert(sx>=0 and sy>=0 and sx+#s<=w and sy<h) end}}
package.loaded.gui={get_interface_rect=function() return {x1=0,y1=0,width=w,height=h} end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local render=reqscript('internal/anvilweave/render')
assert(aw.WINDOW_API==1 and #aw.windowStatus()==0)
local function map(v)
    loaded=v
    dfhack.onStateChange.anvilweave(v and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function draw()
    render.draw()
    assert(#errors==0,errors[1])
    for _,r in ipairs(aw.inputStatus()) do
        assert(r.x>=0 and r.y>=0 and r.x+r.width<=w and r.y+r.height<=h)
    end
end
local function status(m)
    return assert(aw.windowStatus(m.id)[1],m.id)
end
local function target(m,key)
    for _,r in ipairs(aw.inputStatus(m.id)) do
        if r.key==key then return r end
    end
end
local function press(m,key)
    local r=assert(target(m,key),key)
    x,y=r.x,r.y
    assert(render.feed{_MOUSE_L=true})
end
local function drag(m,key,dx,dy)
    enabler.mouse_lbut_down=1
    press(m,key)
    x,y=x+dx,y+dy
    draw()
    draw()
end
local function release()
    enabler.mouse_lbut_down=0
    draw()
    draw()
end

map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local ac,bc=0,0
a:button('act','Action',function() ac=ac+1 end)
b:button('act','Action',function() bc=bc+1 end)
local opts={x=2,y=3,width=52,height=20}
assert(a:openWindow('main',opts))
assert(b:openWindow('main',{x=10,y=3,width=52,height=20}))
opts.width=80
assert(status(a).state=='pending')
draw()
assert(status(a).width==52 and status(b).front and not status(a).front)
local copied=status(a)
copied.panes[1].page='changed'
assert(status(a).panes[1].page=='General')
-- Click the exposed edge, then hit the overlap before another repaint.
x,y=status(a).x,status(a).y+3
assert(render.feed{_MOUSE_L=true})
assert(status(a).front)
local rb=target(b,'t1.p1.button.act')
x,y=rb.x,rb.y
assert(render.feed{_MOUSE_L=true})
assert(ac==1 and bc==0 and render.feed{SELECT=true} and ac==2)
assert(b:focusWindow('main') and not render.feed{SELECT=true})
assert(render.feed{_MOUSE_L=true} and bc==1)
assert(not b:focusWindow('absent') and not b:closeWindow('absent'))
assert(b:closeWindow('main') and status(a).front and #aw.inputStatus(b.id)==0)
assert(a:closeWindows()==0 and status(a).front)
drag(a,'move',8,6)
assert(status(a).x==10 and status(a).y==9 and writes==0)
release()
assert(writes==1 and status(a).x==10)
drag(a,'resize',10,4)
assert(status(a).width==62 and status(a).height==24 and writes==1)
release()
assert(writes==2)
drag(a,'move',80,25)
assert(status(a).x==60 and status(a).y==24)
assert(render.feed{LEAVESCREEN=true})
release()
assert(status(a).x==10 and writes==2)
drag(a,'resize',-50,-20)
assert(status(a).width==20 and status(a).height==8)
focus='dfhack/lua/modal'
render.check_input()
focus='dwarfmode/Default'
release()
assert(status(a).width==62 and writes==2)
w,h=33,11
draw()
assert(status(a).x==0 and status(a).width==33 and status(a).height==11)
w,h=16,7
draw()
assert(status(a).state=='no_space' and not status(a).front and not render.input_active())
w,h=122,48
draw()
assert(status(a).x==10 and status(a).width==62 and writes==2)
press(a,'close')
assert(#aw.windowStatus()==0 and #aw.inputStatus()==0)
map(false)
assert(not pcall(a.openWindow,a,'stale'))
map(true)
a,b=aw.mod('alpha'),aw.mod('beta')
-- Opting out leaves the stored bounds untouched, including on reset.
a:openWindow('main',{x=1,y=2,remember=false})
draw()
assert(status(a).x==1 and status(a).y==2)
drag(a,'move',1,2)
release()
assert(status(a).x==2 and a:resetWindow('main') and writes==2)
assert(a:closeWindow('main'))
a:openWindow('main',{x=0,y=0})
b:openWindow('main',{x=1,y=1})
draw()
assert(status(a).x==10 and status(a).width==62 and status(b).x==1)
b:clear()
fail=true
drag(a,'move',2,3)
release()
assert(status(a).x==12 and status(a).save_error and writes==2)
assert(not a:resetWindow('main') and status(a).save_error)
fail=false
assert(a:resetWindow('main'))
draw()
assert(status(a).x==0 and status(a).width==44 and not status(a).save_error)
assert(not records['anvilweave.windows/alpha/main'])
a:closeWindow('main')

-- Invalid preferences must not bring down a window or silently be rewritten.
local bad={value={x=-1000,y=20,w=2,h=3}}
records['anvilweave.windows/alpha/damaged']=bad
a:openWindow('damaged',{x=-1,y=-1,width=40,height=12})
draw()
assert(status(a).save_error and status(a).x==w-40 and status(a).y==h-12)
assert(records['anvilweave.windows/alpha/damaged']==bad and writes==2)
assert(a:resetWindow('damaged') and a:closeWindow('damaged'))

local split={row={'Left',{column={'Top','Bottom'}}}}
local tabs={'General',{title='Details',layout=split}}
a:toggle('flag','Enabled',{page='Left'})
a:dropdown('mode','Mode',{'one','two'},{page='Top'})
a:button('act','Action',function() ac=ac+1 end,nil,'Bottom')
local rows={}
for i=1,50 do rows[i]={id=i,label='Item '..i} end
a:list('items','Items',rows)
a:openWindow('main',{tabs=tabs,width=68,height=25,remember=false})
split.row[1]='Other'
draw()
press(a,'t1.p1.list.items')
draw()
press(a,'t1.p1.next')
draw()
local first=status(a).panes[1].first
assert(first>1)
press(a,'tab.2')
assert(not a:activateInput('window.main','t1.p1.row.'..first))
draw()
local r=status(a)
local left,top,bottom=table.unpack(r.panes)
assert(r.tab==2 and left.page=='Left' and top.page=='Top' and bottom.page=='Bottom')
assert(left.x+left.width<top.x and top.y+top.height<bottom.y and top.x==bottom.x)
press(a,'t2.p1.toggle.flag')
assert(a:controlValue('flag'))
press(a,'t2.p2.dropdown.mode')
draw()
press(a,'t2.p2.choice.2')
draw()
assert(a:controlValue('mode')=='two')
press(a,'t2.p3.button.act')
assert(ac==3)
assert(a:selectWindowTab('main',1))
draw()
assert(status(a).panes[1].first==first and status(a).panes[1].section=='list')
assert(not pcall(a.selectWindowTab,a,'main',3))
local count=writes
drag(a,'move',1,2)
release()
assert(writes==count)
a:closeWindow('main')

-- A malformed replacement cannot tear down its predecessor.
a:openWindow('main',{resource='scope'})
assert(status(a).state=='waiting' and not a:focusWindow('main'))
assert(a:claim('scope',1))
draw()
local recursive={};recursive.column={'General',recursive}
for _,opts2 in ipairs{{remember=1},{title=''}, {tabs={}}, {tabs={'A'},layout='B'},
        {width=10},{height=35},{tabs={[2]='two'}},{layout=recursive},
        {layout={row={'one'}}},{layout={column={'A','B'},row={'C','D'}}},
        {layout={row={'A','B','C','D','E'}}}} do
    assert(not pcall(a.openWindow,a,'main',opts2))
end
assert(not pcall(a.onRender,a,'window.main',function() end))
assert(status(a).state=='active')
drag(a,'move',5,6)
assert(b:claim('scope',10))
render.check_input()
assert(status(a).state=='waiting' and not render.input_active())
assert(b:release('scope'))
release()
assert(writes==count)
a:clear()
b:clear()
assert(#aw.windowStatus()==0 and #aw.inputStatus()==0)
-- Exercise the largest nested layout and tab overflow arrows.
local grid={row={}}
for i=1,4 do grid.row[i]={column={'General','General'}} end
for i=1,50 do a:button('b'..i,'Long button label',function() end) end
local pages={}
for i=1,12 do pages[i]={title='Tab '..i,layout=grid} end
a:openWindow('grid',{width=84,height=34,tabs=pages})
draw()
assert(#status(a).panes==8)
press(a,'previous')
draw()
assert(status(a).tab==12 and target(a,'tab.12'))
a:clear()
-- Four tall columns of editable rows, with both paging buttons visible.
for i=1,40 do a:dropdown('mode'..i,'Mode '..i,{'one','two'}) end
a:openWindow('dense',{width=84,height=34,layout={row={'General','General','General','General'}}})
draw()
for i=1,4 do
    press(a,'t1.p'..i..'.next')
    draw()
end
assert(status(a).panes[4].first==15)
map(false)
assert(#aw.windowStatus()==0 and #aw.inputStatus()==0)
print('AnvilWeave windows: geometry, memory, focus, tabs, nesting, leases and cleanup passed')
