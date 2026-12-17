-- Components share a UI but keep their actions, state and saved data separate.
local modules,store,loaded,fail,errors={},{},false,false,{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s) errors[#errors+1]=s end,
    persistent={getSiteData=function(k,default) if store[k]==nil then return default end;return store[k] end,
        saveSiteData=function(k,v) if fail then return false end;store[k]=v end,
        deleteSiteData=function(k) if fail then return false end;store[k]=nil end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true},qerror=error},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local rt=reqscript('internal/anvilweave/runtime')
local function reject(...) assert(not pcall(...),'expected rejection') end
local function map(flag)
    loaded=flag
    dfhack.onStateChange.anvilweave(flag and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function panel(state,query) return rt.panel_content('alpha',state,query) end
assert(aw.PANEL_API==1 and catalog.pages()[18].id=='panels')
reject(aw.panels)
assert(#catalog.content({id='panels'})==0)
aw.register('alpha',{version='1.0.0',translations={
    en={volume='Volume',low='Low',active='Active'},zh={volume='音量',low='低',active='运行中'}}})
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local changed={}
local function update(m,n,o)
    assert(m==a and m:controlValue('volume')==n)
    changed[#changed+1]={new=n,old=o}
end
local opts={changed=update,default=50,step=5,integer=true}
assert(a:slider('volume','@volume',0,100,opts)==50)
opts.default=0
assert(b:slider('volume','Volume',0,100)==0)
assert(not a:toggle('enabled','Enabled'))
assert(b:toggle('enabled','Enabled',{default=true}))
local choices,labels={'low','high'},{low='@low'}
assert(a:dropdown('level','Quality',choices,{labels=labels})=='low')
choices[1],labels.low='bad','bad'
a:status('health','State','@active','ok')
a:progress('count','Count',2,4)
assert(not next(store) and #changed==0)
local first=panel()
assert(first[1].title=='Volume' and first[3].sub=='Low' and first[5].fraction==0.5)
assert(aw.setLanguage('zh-cn')=='zh-cn')
local localized=panel()
assert(localized[1].unicode=='音量' and localized[3].choice_utf=='低' and localized[4].status_utf=='运行中')
assert(localized[1].title=='Volume')
local v,ok=rt.set_control(first[1],0)
assert(ok and v==0 and changed[1].old==50 and changed[1].new==0)
reject(rt.set_control,first[1],25)
assert(a:setControl('volume',0)==0 and #changed==1)
assert(a:setControl('enabled',true) and b:setControl('enabled',false)==false)
assert(a:setControl('level','high')=='high')
assert(b:setControl('volume',90)==90 and a:controlValue('volume')==0)
reject(a.setControl,a,'health','ok')
reject(a.controlValue,a,'count')
reject(a.setControl,a,'volume',1.5)
reject(a.setControl,a,'volume',101)
reject(a.setControl,a,'level','bad')
reject(a.setControl,a,'enabled',1)
fail=true
reject(a.setControl,a,'volume',20)
reject(a.resetControl,a,'volume')
assert(a:controlValue('volume')==0 and #changed==1)
fail=false
assert(a:resetControl('volume')==50 and changed[2].old==0)
assert(a:setControl('volume',55)==55)
assert(a:removeControl('volume') and not a:removeControl('volume'))
assert(a:slider('volume','Volume',0,100)==55)
a:toggle('loop','Loop',{changed=function(m,n) m:setControl('loop',not n) end})
local saved,called=a:setControl('loop',true)
assert(saved and not called and a:controlValue('loop') and #errors==1)
a:toggle('loop','Loop',{changed=function() error('broken observer') end})
saved,called=a:setControl('loop',false)
assert(saved==false and not called and #errors==2)
assert(a:removeControl('loop'))
local selected
local rows={}
for i=1,27 do
    rows[i]={id=i,label='Citizen '..i,group=i%2==0 and 'Even' or 'Odd',
        detail=i==17 and '[A].*' or 'Detail'}
end
a:list('people','Citizens',rows,function(m,id) assert(m==a);selected=id end,{page='List'})
rows[13].id=0
local state={page='List',list='people',number=2}
local page,heading,_,meta=panel(state)
assert(#page==12 and meta.number==2 and meta.count==3 and page[1].row_id==13)
rt.run_control(page[1])
assert(selected==13)
state.number=5
page,heading,_,meta=panel(state)
assert(#page==3 and meta.number==3)
state.group='Odd'
page,heading,_,meta=panel(state)
assert(#page==2 and meta.count==2 and page[1].row_id==25)
page,heading,_,meta=panel(state,'[a].*')
assert(#page==1 and meta.number==1 and page[1].row_id==17)
local stale=page[1]
state.group='Even'
assert(#panel(state,'[A].*')==0)
a:list('people','Citizens',{{id=17,label='New'}},function() selected=-1 end,{page='List'})
reject(rt.run_control,stale)
assert(selected==13)
page,heading,_,meta=panel(state)
assert(not meta.group and #page==1 and meta.number==1)
rt.run_control(page[1])
assert(selected==-1)
a:button('people','@active',function(m) assert(m==a);return 'OK' end,nil,'List')
local items=panel({page='List'})
assert(#rt.tabs()==0 and items[2].unicode=='运行中')
a:button('legacy','Legacy action',function() end)
assert(#rt.tabs()==1 and #rt.tabs()[1].buttons==1 and rt.tabs()[1].buttons[1].label=='Legacy action')
assert(a:removeButton('legacy'))
assert(#items==2 and items[1].kind=='list' and items[2].kind=='button' and items[1].id~=items[2].id)
assert(rt.run_control(items[2])=='OK')
local index=aw.panels()
assert(#index==3 and index[1].owner=='alpha' and index[1].page=='General' and index[2].count==2)
index[2].count=0
assert(aw.panels()[2].count==2)
assert(a:removeButton('people'))
reject(rt.run_control,items[2])

-- A malformed replacement must not remove the original declaration.
reject(a.slider,a,'volume','Volume',1,1)
reject(a.slider,a,'volume','Volume',0,100,{step=0})
reject(a.slider,a,'volume','Volume',0,100,{integer='yes'})
reject(a.toggle,a,'bad/key','Label')
reject(a.toggle,a,'enabled','Label',{default=1})
reject(a.toggle,a,'enabled','Label',{invalid=true})
reject(a.toggle,a,'enabled','Label',{changed=false})
reject(a.dropdown,a,'level','Label',{})
reject(a.dropdown,a,'level','Label',{'x','x'})
reject(a.dropdown,a,'level','Label',{'x'},{labels={y='Y'}})
reject(a.dropdown,a,'level','Label',{'x'},{default='bad'})
reject(a.status,a,'health','State','Hi','bad')
reject(a.progress,a,'count','Label',2,1)
reject(a.progress,a,'count','Label',0,0)
reject(a.progress,a,'count','Label',0,math.huge)
reject(a.list,a,'people','Citizens',{{id=1,label='a'},{id='1',label='b'}})
reject(a.list,a,'people','Citizens',{{id=1,label='a',unsafe=true}})
reject(a.list,a,'people','Citizens',{[2]={id='b',label='b'}})
reject(a.list,a,'people','Citizens',{{id=1,label='a'}},'bad')
assert(a:controlValue('volume')==55 and #panel(state)==1)
assert(a:slider('frac','Fraction',0,0.5,{step=0.1})==0)
assert(a:slider('frac','Fraction',0,0.5)==0)
assert(a:dropdown('bool','Boolean',{false,true})==false)
a:clear()
assert(#aw.panels()==1 and aw.panels()[1].owner=='beta')
reject(rt.run_control,page[1])
map(false)
reject(a.toggle,a,'enabled','Label')
local original=store
store={}
map(true)
local other=aw.mod('alpha')
assert(other:slider('volume','Volume',0,100)==0 and not other:toggle('enabled','Enabled'))
map(false)
store=original
map(true)
assert(#aw.panels()==0)
a,b=aw.mod('alpha'),aw.mod('beta')
assert(a:slider('volume','Volume',0,100)==55 and b:slider('volume','Volume',0,100)==90)
assert(a:toggle('enabled','Enabled') and b:toggle('enabled','Enabled',{default=true})==false)
assert(a:dropdown('level','Level',{'new'})=='new' and panel()[3].state=='WARNING')
assert(a:dropdown('level','Level',{'low','high'})=='high')
a:dropdown('level','Level',{'new'})
assert(a:resetControl('level')=='new' and not panel()[3].state)
assert(a:dropdown('level','Level',{'low','high'})=='low')

-- AW 1.50 scalar defaults share the options-table validator and site data.
map(false)
local site={}
store=site
map(true)
local m=aw.mod('simple',1)
assert(m:toggle('enabled','启用模组',true)==true)
assert(m:slider('frequency','触发频率',1,100,50)==50)
assert(m:toggle('extra','Extra',false)==false)
assert(m:slider('offset','Offset',-1,1,0)==0)
assert(not next(store))
local controls=rt.panel_content('simple')
assert(controls[1].unicode=='启用模组' and controls[1].value==true)
assert(controls[2].unicode=='触发频率' and controls[2].value==50)
reject(m.toggle,m,'enabled','Enabled',1)
reject(m.slider,m,'frequency','Rate',1,100,false)
reject(m.slider,m,'frequency','Rate',1,100,'50')
reject(m.slider,m,'frequency','Rate',1,100,101)
reject(m.slider,m,'frequency','Rate',1,100,0/0)
reject(m.dropdown,m,'quality','Quality',{false,true},true)
assert(not next(store) and m:controlValue('enabled') and m:controlValue('frequency')==50)
assert(rt.set_control(controls[1],false)==false)
assert(rt.set_control(controls[2],73)==73)
assert(m:toggle('enabled','Enabled',{default=true})==false)
assert(m:slider('frequency','Rate',1,100,{default=65,integer=true})==73)
assert(m:toggle('enabled','Enabled',true)==false and m:slider('frequency','Rate',1,100,50)==73)
map(false)
store={}
map(true)
reject(m.toggle,m,'enabled','Enabled',true)
reject(m.slider,m,'frequency','Rate',1,100,50)
local fresh=aw.mod('simple',1)
assert(fresh:toggle('enabled','Enabled',true) and fresh:slider('frequency','Rate',1,100,50)==50)
map(false)
store=site
map(true)
m=aw.mod('simple',1)
assert(m:toggle('enabled','Enabled',true)==false and m:slider('frequency','Rate',1,100,50)==73)
assert(m:resetControl('enabled')==true and m:resetControl('frequency')==50 and not next(store))
print('PASS panels, controls, client isolation, persistence, callbacks, stale rows, filters and pagination')
