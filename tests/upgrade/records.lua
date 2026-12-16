local boot,baseline,target,copy=...
local function enter(h,site)
    h.enter(site)
    assert(h.aw.lifecycle('pantry').running==1,table.concat(h.errors,'\n'))
    return h.aw.mod('pantry',1),h.aw.mod('ledger',1)
end

-- This client and its independent language pack run unchanged on both cores.
local function pantry(aw)
    aw.register('pantry',{version='1.0.0',requires={anvilweave='^1.29.0'},
        config={report={default=true},goal={default=20,integer=true,min=0,max=100}},
        translations={en={stock='Stock {n}'}},
        lifecycle={start=function(m)
            m:on('map.paused','count',function() m:set('pauses',m:get('pauses',0)+1) end)
            m:provide('goal',function() return m:config('goal') end)
        end}})
    aw.register('pantry_zh',{version='1.0.0',requires={pantry='^1.0.0'},
        language_packs={pantry={zh={stock='库存 {n}'}}}})
end

-- A second client updates its own schema independently of the core upgrade.
local function ledger_v1(aw)
    aw.register('ledger',{version='1.0.0',requires={pantry='^1.0.0'},
        configVersion=1,config={active={default=true}},records={stock={version=1}}})
end
local function ledger_v2(aw)
    aw.register('ledger',{version='2.0.0',requires={pantry='^1.0.0'},
        configVersion=2,config={enabled={default=true}},
        migrations={[2]=function(old) return {enabled=old.active} end},
        records={stock={version=2,migrations={[2]=function(old)
            return {total=old.counts[1]+old.counts[2],flag=old.flag}
        end}}}})
end

local old=boot(baseline)
pantry(old.aw)
ledger_v1(old.aw)
local original={}
local p,l=enter(old,original)
old.aw.setLanguage('zh-CN')
p:configure{report=false,goal=0}
p:set('flag',false)
p:set('details',{name='仓库',bins={3,7,11}})
l:configure{active=false}
l:set('stock',{counts={7,11},flag=false})
old.pause()
assert(p:get('pauses')==1 and p:t('stock',{n=18})=='库存 18')
old.leave()

local saved=copy(original)
local new=boot(target)
assert(new.aw.VERSION~=old.aw.VERSION,'expected distinct AW versions')
pantry(new.aw)
ledger_v2(new.aw)
local m,b=enter(new,saved)
local function check(client,peer,pauses)
    local ok,goal=peer:call('pantry','goal')
    assert(ok and goal==0 and client:config('report')==false)
    local data=client:get('details')
    assert(data.name=='仓库' and table.concat(data.bins,',')=='3,7,11')
    assert(client:get('flag',true)==false and client:get('pauses')==pauses)
    assert(new.aw.language()=='zh-cn' and client:t('stock',{n=18})=='库存 18')
end
check(m,b,1)
assert(new.aw.storage('ledger').pending==2)
assert(b:previewConfig().enabled==false and b:previewData('stock').total==18)
assert(new.writes==0,'reading unchanged settings or previewing migrations wrote to the site')
new.fail=true
assert(not pcall(b.config,b) and not pcall(b.get,b,'stock'))
new.fail=false
assert(new.aw.storage('ledger').pending==2 and new.writes==0)
assert(b:config('enabled')==false and b:get('stock').total==18 and b:get('stock').flag==false)
assert(new.writes==2 and new.aw.storage('ledger').pending==0)
b:configure{enabled=true}
b:set('stock',{total=19,flag=true})
assert(b:recoverConfig().enabled==false and b:recoverData('stock').total==18)
new.pause()
check(m,b,2)
new.leave()

local second={}
local other,peer=enter(new,second)
assert(not pcall(m.set,m,'flag',true),'a stale client can write into the new fortress')
assert(other:config('report') and other:config('goal')==20 and other:get('flag')==nil)
assert(new.aw.language()=='en' and other:t('stock',{n=1})=='Stock 1')
assert(peer:get('stock')==nil and peer:config('enabled')==true)
new.pause()
assert(other:get('pauses')==1)
new.leave()
local before=new.writes
local again,updated=enter(new,saved)
check(again,updated,2)
assert(updated:get('stock').total==19 and updated:config('enabled')==true)
assert(updated:recoverConfig().enabled==false and updated:recoverData('stock').total==18)
assert(new.writes==before,'reloading reapplied a migration')
new.leave()

-- The baseline reader must still understand the unchanged client, and
-- must reject writes to the other client's newer records.
local rollback=boot(baseline)
pantry(rollback.aw)
ledger_v1(rollback.aw)
local stable,legacy=enter(rollback,copy(saved))
assert(stable:get('pauses')==2 and stable:config('report')==false)
assert(not pcall(legacy.configure,legacy,{active=true}))
assert(not pcall(legacy.set,legacy,'stock',{counts={0,0}}))
assert(not pcall(legacy.delete,legacy,'stock') and rollback.writes==0)
rollback.leave()
print(('PASS AW %s -> %s: unchanged client, services, events, language, site isolation, migrations and downgrade guards')
    :format(old.aw.VERSION,new.aw.VERSION))
