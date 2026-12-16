-- Verify the public HUD against the same declarations used by the manager.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded=false
local w,h,x,y=85,29,0,0
local messages,store,modules,writes={},{},{},0
local function ready() return loaded end
local enabler={mouse_lbut_down=0}
df={global={enabler=enabler,world={frame_counter=0}}}
local painted={}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    gui={getCurFocus=function() return {'dwarfmode/Default'} end},
    printerr=function(s) messages[#messages+1]=s end,
    persistent={
        getSiteData=function(k,default) if store[k]==nil then return default end;return store[k] end,
        saveSiteData=function(k,v) writes=writes+1;store[k]=v end,
        deleteSiteData=function(k) store[k]=nil end},
    screen={getWindowSize=function() return w,h end,getMousePos=function() return x,y end,
        inGraphicsMode=function() return false end,
        paintString=function(_,sx,sy,s)
            assert(sx>=0 and sy>=0 and sx+#s<=w and sy<h)
            painted[#painted+1]=s
        end}}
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
local rt=reqscript('internal/anvilweave/runtime')
local function draw()
    painted={}
    render.draw()
    assert(#messages==0,messages[1])
    for _,r in ipairs(aw.inputStatus()) do
        assert(r.x>=0 and r.y>=0 and r.x+r.width<=w and r.y+r.height<=h)
    end
end
local function region(key,owner)
    for _,r in ipairs(aw.inputStatus(owner or 'alpha')) do
        if r.key==key then return r end
    end
end
local function point(key,owner)
    local r=assert(region(key,owner),key)
    x,y=r.x,r.y
    return r
end
local function click(key,owner)
    point(key,owner)
    assert(render.feed{_MOUSE_L=true},key)
end
local function wheel(d,page)
    local key='CONTEXT_SCROLL_'..(page and 'PAGE' or '')..(d>0 and 'DOWN' or 'UP')
    return render.feed{[key]=true}
end
local function status(id) return assert(aw.hudStatus(id or 'alpha')[1]) end
assert(aw.HUD_API==1 and #aw.hudStatus()==0)
aw.register('alpha',{version='1.0.0',translations={en={sound='Sound enabled'}}})
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local changes,fired,selected=0,0
a:toggle('sound','@sound',{changed=function(m,v,old)
    assert(m==a and v~=old and m:controlValue('sound')==v)
    changes=changes+1
end})
a:slider('amount','Volume',0,100,{step=5,integer=true,default=50})
a:dropdown('mode','View',{'small','big','all'},{labels={small='Compact'}})
local list={}
for i=1,1000 do list[i]={id=2000+i,label='Entry '..i,detail='Row '..i} end
a:list('items','Items',list,function(m,id) assert(m==a);selected=id end)
a:progress('load','Load',1,4)
a:status('ok','State','Ready','ok')
a:button('apply','Apply',function(m) assert(m==a);fired=fired+1 end)
a:button('reset','Reset',function() a:resetControl('sound') end)
assert(a:showHud('General',{height=11,width=32}) and status().state=='pending')
assert(b:showHud())
draw()
assert(status().total==7 and status().first==1 and status().last==4)
assert(table.concat(painted):find('Sound enabled',1,true))
local first,second=status(),status('beta')
assert(first.x~=second.x or first.y+first.height<=second.y)
first.width=100
assert(status().width==32 and not region('toggle.sound','beta'))
click('toggle.sound')
assert(a:controlValue('sound') and changes==1)
local items=rt.panel_content('alpha',{page='General'})
assert(items[1].value==true)
-- A stale click cannot overwrite a manager edit on the same game frame.
draw()
a:setControl('sound',false)
click('toggle.sound')
assert(not a:controlValue('sound') and changes==2)
draw()
local function press()
    local r=point('slider.amount')
    enabler.mouse_lbut_down=1
    assert(render.feed{_MOUSE_L=true})
    x=r.x+r.width-1
    draw()
end
local function release()
    enabler.mouse_lbut_down=0
    draw()
end
local before=writes
press()
assert(writes==before and a:controlValue('amount')==50)
release()
assert(a:controlValue('amount')==100 and writes==before+1)
press()
a:setControl('amount',25)
release()
assert(a:controlValue('amount')==25)
press()
assert(render.feed{LEAVESCREEN=true})
release()
assert(a:controlValue('amount')==25)
draw()
click('dropdown.mode')
draw()
assert(status().section=='dropdown' and region('choice.2') and not region('toggle.sound'))
click('choice.2')
draw()
assert(a:controlValue('mode')=='big' and status().section=='controls')
click('list.items')
draw()
assert(status().section=='list' and status().total==1000 and #aw.inputStatus(a.id)<12)
point('row.1')
assert(wheel(1))
draw()
assert(status().first==2 and not region('row.1'))
assert(wheel(1,true))
draw()
assert(status().first==6)
click('row.7')
assert(selected==2007)
w,h=26,7
draw()
assert(status().width==26 and status().last==7 and status('beta').state=='no_space')
assert(#aw.inputStatus(b.id)==0)
click('next')
draw()
assert(status().first==8)
click('back')
draw()
assert(status().first==1 and status().section=='controls')
w,h=85,29
draw()
assert(status('beta').state=='active')
click('next')
draw()
assert(status().last==7 and table.concat(painted):find('25%%'))
assert(region('button.apply').y==region('button.reset').y)
click('button.apply')
assert(fired==1)
a:removeButton('apply')
click('button.apply')
draw()
assert(fired==1 and not region('button.apply'))
x,y=0,h-1
assert(not wheel(1))
click('close')
assert(#aw.hudStatus(a.id)==0 and not a:hideHud() and #aw.inputStatus(a.id)==0)
assert(b:hideHud())

-- Narrow layouts, manual anchors, shared resource ownership and unload.
for _,opts in ipairs{{width=17},{height=99},{x=.5},{layer=1.2},{other=true},{title=''}} do
    assert(not pcall(a.showHud,a,'General',opts))
end
a:onRender('hud.General',function() end)
assert(not pcall(a.showHud,a) and not a:hideHud())
a:offRender('hud.General')
assert(a:claimMany({'hud','icon'},1))
a:showHud('General',{x=-2,y=-1,width=26,height=11,resource='hud'})
assert(not pcall(a.onRender,a,'hud.General',function() end))
draw()
assert(status().x==w-27 and status().y==h-11)
assert(b:claim('icon',20))
assert(status().state=='waiting' and not a:activateInput('hud.General','toggle.sound'))
assert(b:release('icon'))
draw()
click('list.items')
draw()
local previous=selected
a:list('items','Changed',{{id=1,label='Replacement'}},function() selected=1 end)
click('row.1')
draw()
assert(previous==selected and status().section=='controls')
w,h=17,4
draw()
assert(status().state=='no_space' and #aw.inputStatus()==0)
w,h=22,10
draw()
assert(status().state=='active' and status().x==0 and status().y==1)
a:clear()
assert(#aw.hudStatus()==0 and #aw.inputStatus()==0)
-- Maximum-size grouped button rows stay inside the frame command budget.
w,h=52,19
for i=1,90 do
    a:button(('act%02d'):format(i),('Action %02d'):format(i),function() fired=i end)
end
a:showHud('General',{width=52,height=19})
draw()
assert(status().total==30 and status().last==8)
assert(region('button.act24') and not region('button.act25'))
click('button.act24')
assert(fired==24)
w,h=18,5
draw()
assert(status().total==90 and status().last==1)
assert(region('button.act01') and not region('button.act02'))
a:clear()
b:showHud()
draw()
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#aw.hudStatus()==0 and not pcall(b.showHud,b))
print('AnvilWeave HUD layout, scrolling, control identity, preview, actions and teardown passed')
