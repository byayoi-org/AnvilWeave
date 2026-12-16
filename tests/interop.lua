-- Inter-mod snapshots, dependency boundaries, settings commits and fortress isolation.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,errors={},{}
local site,fail_write,writes=nil,false,0
local function ready() return site~=nil end
df={global={world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(msg) errors[#errors+1]=msg end,persistent={
        getSiteData=function(k) return site[k] end,
        saveSiteData=function(k,v)
            if fail_write then return false end
            site[k]=v
            writes=writes+1
        end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
assert(aw.INTEROP_API==1)
local function load_site(s)
    site=s
    dfhack.onStateChange.anvilweave(s and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function rejected(fn,...)
    local ok,result=pcall(fn,...)
    assert(not ok or result==false,'expected rejected request')
end
local function read(client,id,key,version,range)
    local ok,value,actual=client:readShared(id,key,range)
    assert(ok==true and actual==version and value~=nil)
    return value
end
local function absent(client,id,key,range)
    local ok,reason,version=client:readShared(id,key,range)
    assert(ok==false and type(reason)=='string' and reason~='' and version==nil)
    return reason
end
local function collect(list)
    return function(e) list[#list+1]=e end
end
local function unavailable(e)
    assert(e.available==false and e.value==nil and e.kind==nil and e.version==nil)
    assert(type(e.reason)=='string' and e.reason~='')
end

aw.register('supply',{version='3.1.0',config={flag={default=false},secret={default='private'},
    goal={default=0,min=0,max=100,integer=true}}})
aw.register('viewer',{version='1.0.0',requires={supply='^3.0.0'},optional={addon='^2.0.0'}})
aw.register('third',{version='1.0.0',requires={viewer='^1.0.0'}})
local first={}
load_site(first)
local p,v,t=aw.mod('supply'),aw.mod('viewer'),aw.mod('third')
local config,observed={},{}
absent(v,'supply','flag')
assert(v:onShared('supply','flag','watch',function(e)
    config[#config+1]=e
    if e.available then observed[#config]={v:readShared('supply','goal')} end
end))
unavailable(config[1])
rejected(p.shareConfig,p,'unknown')
local ok,changed=p:shareConfig('flag')
assert(ok==true and changed==true)
assert(p:shareConfig('goal','1.3.0'))
ok,changed=p:shareConfig('flag')
assert(ok==true and changed==false and #config==2)
local e=config[2]
assert(e.provider=='supply' and e.key=='flag' and e.available==true and e.kind=='config')
assert(e.version=='1.0.0' and e.value==false and e.reason==nil)
assert(read(p,'supply','flag','1.0.0')==false and read(v,'supply','goal','1.3.0')==0)
assert(writes==0,'publishing or reading defaults persisted a record')
assert(p:importConfig{flag=true,goal=12,secret='hidden'})
assert(#config==3 and config[3].value==true and observed[3][1] and observed[3][2]==12)
assert(not p:importConfig{flag=false})
p:configure{flag=true,secret='changed'}
absent(v,'supply','secret')
assert(#v:sharedKeys()==2)
rejected(p.configure,p,{flag=false,goal=-1})
fail_write=true
rejected(p.configure,p,{flag=false})
fail_write=false
assert(#config==3 and read(v,'supply','flag','1.0.0')==true)
p:resetConfig('flag')
assert(#config==4 and config[4].value==false)
assert(p:shareData('flag',false))
p:configure{flag=true}
assert(#config==5 and config[5].kind=='data' and config[5].value==false)
assert(p:unshare('flag') and not p:unshare('flag'))
unavailable(config[6])
assert(v:offShared('supply','flag','watch') and not v:offShared('supply','flag','watch'))
assert(p:shareConfig('flag') and #config==6)

-- The subscriber's dependency on supply grants no rights to its own dependents.
absent(t,'supply','flag')
assert(#t:sharedKeys()==0 and #t:sharedKeys('supply')==0)
rejected(t.onShared,t,'supply','flag','watch',collect(config))
local guest=aw.mod('undeclared')
rejected(guest.shareData,guest,'stock',0)
absent(guest,'supply','flag')
rejected(guest.onShared,guest,'supply','flag','watch',collect(config))
local input={counts={0,4},enabled=false}
ok,changed=p:shareData('stock',input,'2.0.1')
assert(ok==true and changed==true)
input.counts[1]=999
local stock,broken,before={},0,#errors
assert(v:onShared('supply','stock','a',function(event) event.value.counts[1]=7 end))
assert(v:onShared('supply','stock','b',function()
    broken=broken+1
    error('failed observer')
end))
assert(v:onShared('supply','stock','c',collect(stock),'~2.0.0'))
assert(#stock==1 and stock[1].value.counts[1]==0 and stock[1].value.enabled==false)
stock[1].value.counts[1]=9
read(v,'supply','stock','2.0.1').counts[1]=8
assert(read(p,'supply','stock','2.0.1').counts[1]==0 and #errors>before)
p:emit('stock',{counts={7}})
local cycle,large={},{}
cycle.self=cycle
for i=1,4097 do large[i]=i end
for _,invalid in ipairs{cycle,large,0/0,math.huge,{fn=collect},{[2]=true},setmetatable({},{})} do
    rejected(p.shareData,p,'stock',invalid)
end
rejected(p.shareData,p,'stock',nil)
rejected(p.shareData,p,'stock',false,'invalid')
rejected(v.readShared,v,'supply','stock','oops')
rejected(v.sharedKeys,v,nil,'oops')
rejected(v.onShared,v,'supply','stock','c',collect(stock),'oops')
assert(#stock==1 and read(v,'supply','stock','2.0.1').counts[1]==0)
assert(p:shareData('stock',{counts={1}},'2.0.2'))
assert(#stock==2 and stock[2].value.counts[1]==1 and broken==1)
assert(p:shareData('stock',{counts={2}},'2.1.0'))
unavailable(stock[3])
assert(p:shareData('stock',{counts={3}},'2.0.3'))
assert(#stock==4 and stock[4].value.counts[1]==3)

-- Optional providers can arrive later. The mod and interface have separate versions.
local late={}
assert(v:onShared('addon','size','watch',collect(late),'^4.0.0'))
unavailable(late[1])
aw.register('addon',{version='1.9.0'})
local old=aw.mod('addon')
assert(old:shareData('size',0,'4.0.0'))
local mismatch=absent(v,'addon','size','^4.0.0')
assert(#v:sharedKeys('addon')==0 and #late==1)
assert(aw.unregister('addon'))
aw.register('addon',{version='2.1.0'})
local addon=aw.mod('addon')
rejected(old.shareData,old,'size',99,'4.0.0')
assert(addon:shareData('size',1,'3.9.0'))
assert(absent(v,'addon','size','^4.0.0')~=mismatch and #late==1)
assert(read(v,'addon','size','3.9.0')==1)
assert(addon:shareData('size',0,'4.1.0'))
rejected(old.unshare,old,'size')
assert(read(v,'addon','size','4.1.0')==0)
assert(#late==2 and late[2].available and late[2].value==0 and late[2].version=='4.1.0')
local keys=v:sharedKeys()
assert(#keys==4 and keys[1].provider=='addon' and keys[1].key=='size' and keys[1].kind=='data')
assert(keys[2].key=='flag' and keys[3].key=='goal' and keys[4].key=='stock')
assert(keys[2].kind=='config' and keys[2].value==nil and keys[3].version=='1.3.0')
keys[1].key='mutated'
assert(v:sharedKeys(nil,'^4.0.0')[1].key=='size' and #v:sharedKeys('supply','^1.0.0')==2)
assert(aw.unregister('addon') and #late==3)
unavailable(late[3])
aw.register('addon',{version='2.2.0'})
assert(aw.mod('addon'):shareData('size',false,'4.2.0'))
assert(#late==4 and late[4].available and late[4].value==false)

load_site(nil)
load_site({})
local count=#stock
rejected(p.shareData,p,'stock',2)
rejected(v.readShared,v,'supply','stock')
assert(#aw.mod('viewer'):sharedKeys()==0)
assert(aw.mod('supply'):shareData('stock',3,'2.0.3') and #stock==count)
load_site(nil)
load_site(first)
assert(#aw.mod('viewer'):sharedKeys()==0)
assert(aw.mod('supply'):shareConfig('flag'))
assert(read(aw.mod('viewer'),'supply','flag','1.0.0')==true)
-- Schema migration previews cannot read a retired config or mutate routes.
aw.register('orchard',{version='1.0.0',config={old={default=11},trees={default=4}}})
aw.register('panel',{version='1.0.0',optional={orchard='^1.0.0'}})
local orchard,panel=aw.mod('orchard'),aw.mod('panel')
orchard:configure{old=20}
orchard:shareConfig('old')
orchard:shareConfig('trees')
local migration={}
local before=writes
aw.register('orchard',{version='1.0.0',configVersion=2,config={trees={default=3}},
    migrations={[2]=function(values)
        migration.visible=panel:readShared('orchard','old')
        migration.keys=#panel:sharedKeys('orchard')
        migration.published=pcall(orchard.shareData,orchard,'old',50)
        migration.removed=pcall(orchard.unshare,orchard,'trees')
        return {trees=values.old+1}
    end}})
assert(migration.visible==false and migration.keys==0)
assert(migration.published==false and migration.removed==false)
assert(writes==before and not panel:readShared('orchard','old'))
assert(read(panel,'orchard','trees','1.0.0')==21)

-- A yielded callback in an old save must not hold the next save's dispatcher.
local slow=coroutine.create(function()
    panel:onShared('orchard','trees','slow',function() coroutine.yield('paused') end)
end)
local ok,why=coroutine.resume(slow)
assert(ok and why=='paused')
load_site(nil)
load_site({})
local fresh,events=aw.mod('orchard'),{}
local current=aw.mod('panel')
fresh:shareData('trees',50)
current:onShared('orchard','trees','slow',collect(events))
assert(#events==1 and events[1].value==50)
assert(coroutine.resume(slow) and coroutine.status(slow)=='dead')
fresh:shareData('trees',70)
assert(#events==2 and events[2].value==70)
print('AnvilWeave interop tests passed')
