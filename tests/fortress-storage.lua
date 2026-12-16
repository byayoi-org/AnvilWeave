-- Three passes in a disposable portable fortress, paused. Save and restart
-- between passes. Run prepare with AW 1.14, then upgrade/verify with AW 1.15.
local guard,stage=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local id='aw_store_qa'
local path='anvilweave/'..id..'/ledger'
local cfg='anvilweave.settings/'..id
local demoPath='anvilweave/anvilweave_demo/industry'
local raw=dfhack.persistent.getSiteDataString
local demo=aw.mod('anvilweave_demo')
if stage=='prepare' then
    assert(aw.VERSION=='1.14.0' and not raw(path) and not raw(cfg) and not raw(demoPath))
    aw.register(id,{version='1.0.0',config={active={default=true}}})
    local m=aw.mod(id)
    m:set('ledger',{totals={3,7,9},locked=false})
    m:configure{active=false}
    demo:set('industry',{count=29,job='BrewDrink',building_id=87})
    assert(not dfhack.persistent.getSiteData(path).version)
    print('PASS prepared unversioned data, v1 settings and demo production on '..aw.VERSION)
    return
end
assert(aw.STORAGE_API==1 and (stage=='upgrade' or stage=='verify'))
local steps=0
local def={version='2.0.0',configVersion=2,config={enabled={default=true}},
    migrations={[2]=function(t) return {enabled=t.active} end},
    records={ledger={version=3,migrations={
        [2]=function(t) steps=steps+1;t.totals[1]=t.totals[1]+2;return t end,
        [3]=function(t) steps=steps+1;return {sum=t.totals[1]+t.totals[2]+t.totals[3],locked=t.locked} end},
        validate=function(t) return type(t.sum)=='number' and t.locked==false end}}}
aw.register(id,def)
local m=aw.mod(id)
if stage=='upgrade' then
    local old,oldCfg=raw(path),raw(cfg)
    local r=aw.storage(id)
    assert(r.pending==2 and r.errors==0 and aw.audit(id).storage.pending==2)
    local v=aw.show('storage',id)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='storage' and w.scope==id and w.item.action=='Preview')
    w.query='ledger'
    w:selectPage(w.page)
    assert(w.item.record.key=='ledger' and steps==0)
    v:onInput{SELECT=true}
    assert(steps==2 and raw(path)==old and raw(cfg)==oldCfg)
    v:onInput{LEAVESCREEN=true}
    local good=def.records.ledger.migrations[3]
    def.records.ledger.migrations[3]=function() error('intentional migration failure') end
    aw.register(id,def)
    assert(not pcall(m.get,m,'ledger') and raw(path)==old)
    def.records.ledger.migrations[3]=good
    aw.register(id,def)
    assert(m:previewData('ledger').sum==21 and m:previewConfig().enabled==false)
    assert(raw(path)==old and raw(cfg)==oldCfg)
    assert(m:get('ledger').sum==21 and m:config('enabled')==false)
    assert(aw.storage(id).backups==2 and aw.storage(id).pending==0)
    local prod=demo:get('industry')
    assert(prod.count==29 and prod.last_job=='BrewDrink' and prod.building_id==87 and not prod.job)
    m:set('ledger',{sum=35,locked=false})
    m:configure{enabled=true}
    print('PASS preview UI, failed step rollback, multi-step data and settings migration on '..aw.VERSION)
else
    assert(m:get('ledger').sum==35 and m:config('enabled') and steps==0)
    local r=aw.storage(id)
    assert(r.backups==2 and not r.records[1].problem and not r.records[2].problem)
    assert(demo:get('industry').last_job=='BrewDrink')
    local old=raw(path)
    assert(m:recoverData('ledger').sum==21 and raw(path)==old and m:recoverConfig().enabled==false)
    assert(m:recoverData('ledger',true).sum==21 and m:recoverConfig(true).enabled==false)
    assert(m:get('ledger').sum==21 and not m:config('enabled'))
    assert(dfhack.persistent.getSiteData(path).backup.value.totals[1]==3)
    print('PASS migrated data and both backups survived restart, recovery verified on '..aw.VERSION)
end
