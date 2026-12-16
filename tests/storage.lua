-- Keep references in the mock to expose mutations leaking across the storage boundary.
local site, raw, modules, lines = nil, {}, {}, {}
local writes,reads,steps,checks,fail=0,0,0,0,false
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return site~=nil end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={
        getSiteData=function(k) reads=reads+1;return site[k] end,
        getSiteDataString=function(k) return raw[k] end,
        saveSiteData=function(k,v)
            if fail=='throw' then error('save failed') end
            if fail then return false end
            site[k],writes=v,writes+1
        end,
        deleteSiteData=function(k) site[k]=nil end}}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) lines[#lines+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local function cmd(...) return script('anvilweave',...) end
local function reject(fn,...)
    local ok,err=pcall(fn,...)
    assert(not ok, 'expected rejection')
    return tostring(err)
end
local function enter(s)
    site=s
    dfhack.onStateChange.anvilweave(site and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function reg(record)
    aw.register('mill',{version='1.0.0',records={ledger=record}})
end
assert(aw.STORAGE_API==1 and aw.check('anvilweave','^1.15.0'))
for _,bad in ipairs({false,{}, {version=0},{version=1.5},{version=1,other=2},{version=2,validate=true},
    {version=2,migrations={[1]=function() end}}, {version=1,default={x=1,[1]=2}}}) do
    reject(reg,bad)
end
reject(aw.register,'mill',{version='1.0.0',records={['x/y']={version=1}}})
assert(aw.storage('mill').blocked==1)
local captured
local function first(old)
    steps=steps+1
    old.nested[1]=old.nested[1]+2
    captured=old
    return old
end
local function second(old)
    steps=steps+1
    return {count=old.nested[1],flag=old.flag}
end
local function valid(v)
    checks=checks+1
    if type(v)~='table' then return false end
    local ok=type(v.count)=='number' and v.count>=0 and v.flag==false
    v.count=-777 -- even validators cannot edit the value they validate
    return ok
end
local spec={version=3,default={count=0,flag=false},validate=valid,migrations={[2]=first,[3]=second}}
reg(spec)
local function report() return assert(aw.storage('mill').records[1]) end
local function page() return catalog.content({id='storage'},'mill') end
assert(report().status=='offline' and page()[1].action==nil and reads==0)
reject(aw.storage,'bad/id')
reject(cmd,'storage','mill','extra')
reject(cmd,'migrate','mill','data','ledger','--apply')
assert(aw.storage('unknown').registered==0 and reads==0)
enter({})
local m=aw.mod('mill')
local peer=aw.mod('peer')
local path='anvilweave/mill/ledger'
local peerpath='anvilweave/peer/ledger'
assert(report().status=='empty')
local d=m:get('ledger')
d.count=14
assert(m:get('ledger').count==0 and writes==0 and m:get('ledger',false)==false)
assert(not site[path])
local old={value={nested={5,8},flag=false}}
site[path]=old
site[peerpath]={value=false}
checks=0
assert(peer:get('ledger',true)==false and aw.storage('mill').pending==1)
assert(report().stored==1 and report().target==3 and page()[1].action=='Preview')
cmd('storage','mill')
assert(aw.audit('mill').storage.pending==1 and steps==0 and checks==0 and writes==0)
local next=m:previewData('ledger')
assert(next.count==7 and next.flag==false and steps==2 and checks==1)
next.count=15
captured.nested[1]=0
assert(old.value.nested[1]==5 and writes==0)
cmd('migrate','mill','data','ledger')
assert(writes==0 and site[path]==old)
reject(cmd,'migrate','mill','data','ledger','--apply','extra')
reject(cmd,'migrate','mill','data','ledger','--force')
reject(cmd,'migrate','mill','data','other','--apply')
reject(cmd,'migrate','mill','config','--apply')
reject(m.recoverData,m,'ledger',true)
reject(m.set,m,'ledger',{count=-1,flag=false})
for _,mode in ipairs({true,'throw'}) do
    fail=mode
    reject(m.get,m,'ledger')
    assert(site[path]==old and old.value.nested[1]==5 and writes==0)
end
fail=false
local broken={version=3,migrations={[2]=first}}
reg(broken)
local n=steps
assert(report().status=='gap' and report().missing==3 and aw.audit('mill').errors==1)
reject(m.get,m,'ledger')
assert(steps==n)
for _,bad in ipairs({
    function() error('stop') end, function() return nil end, function() return 0/0 end,
    function(v) v.loop=v;return v end, function() return {[2]=1} end,
    function() return m:get('ledger') end,
    function() peer:set('ledger',true) end, function() peer:delete('ledger') end,
    function() m:delete('ledger') end, function() reg(spec) end,
}) do
    broken.migrations[3]=bad
    reg(broken)
    reject(m.get,m,'ledger')
    assert(writes==0 and site[path]==old and old.value.nested[1]==5 and site[peerpath].value==false)
end
reg(spec)
cmd('migrate','mill','data','ledger','--apply')
local saved=site[path]
assert(writes==1 and saved.version==3 and saved.value.count==7 and saved.backup.version==1)
assert(saved.backup.value.nested[1]==5 and report().backup==1 and page()[1].action=='Test backup')
old.value.nested[1]=-1
m:get('ledger').count=12
assert(m:get('ledger').count==7 and writes==1)
local patch={count=9,flag=false}
m:set('ledger',patch)
patch.count=99
assert(writes==2 and m:get('ledger').count==9 and site[path].backup.value.nested[1]==5)
reject(m.recoverData,m,'ledger','yes')
cmd('recover','mill','data','ledger')
assert(writes==2 and m:get('ledger').count==9)
site[path].value=nil
assert(report().status=='invalid' and report().recoverable and aw.audit('mill').issues[1].code=='storage_invalid')
reject(m.get,m,'ledger')
assert(m:recoverData('ledger').count==7 and writes==2)
cmd('recover','mill','data','ledger','--apply')
assert(writes==3 and m:get('ledger').count==7 and site[path].backup.version==1)
reg({version=2})
assert(report().status=='newer')
reject(m.get,m,'ledger')
reject(m.set,m,'ledger',5)
reject(m.delete,m,'ledger')
reject(m.recoverData,m,'ledger',true)
aw.register('mill',{version='1.0.0'})
reject(m.set,m,'ledger',5)
reject(m.delete,m,'ledger')
assert(writes==3)
reg({version=4,migrations={[4]=function(v) return v.count end}})
assert(m:get('ledger')==7 and report().backup==3 and not site[path].backup.backup)
assert(writes==4)
local firstSite=site
enter(nil)
enter({})
reject(m.get,m,'ledger')
m=aw.mod('mill')
assert(m:get('ledger')==nil and report().status=='empty')
raw[path]='false'
assert(report().status=='invalid')
reject(m.set,m,'ledger',5)
raw[path]=nil
m:set('ledger',false)
assert(m:get('ledger',true)==false and not site[path].backup and firstSite[path].value==7)
m:delete('ledger')
assert(not site[path])
-- Config and data share the migration engine, not their paths or values.
local config='anvilweave.settings/mill'
local function both()
    aw.register('mill',{version='1.0.0',records={ledger=spec},configVersion=2,
        config={on={default=true}},migrations={[2]=function(v)return {on=v.active}end}})
end
both()
site[config]={version=1,values={active=false}}
local before=writes
assert(aw.storage('mill').pending==1 and #aw.storage('mill').records==2)
assert(m:previewConfig().on==false and writes==before)
cmd('migrate','mill','config')
assert(writes==before)
cmd('migrate','mill','config','--apply')
assert(writes==before+1 and site[config].backup.values.active==false)
m:configure{on=true}
assert(m:recoverConfig().on==false and m:config('on')==true)
site[config].values={on='wrong'}
assert(aw.storage('mill').errors==1)
cmd('recover','mill','config','--apply')
assert(m:config('on')==false and aw.storage('mill').errors==0)
local original={value={nested={2},flag=false}}
site[path]=original
reg({version=2,migrations={[2]=function(v) enter(nil);enter({});return v end}})
reject(m.get,m,'ledger')
assert(not site[path] and original.value.nested[1]==2)
print('AnvilWeave storage, upgrades, recovery, write isolation and multi-site checks passed')
