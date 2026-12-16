-- Disposable portable QA only. Seed on 1.29.0, save a new copy, restart.
-- Test each upgrade on that same copy, without saving after the upgrade.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(phase=='seed' or phase=='legacy' or phase=='current')
local aw=reqscript('anvilweave')
local seed=phase=='seed'
assert(aw.check('anvilweave','^1.29.0') and (aw.VERSION=='1.29.0')==seed)
local demo,fr='anvilweave_demo','anvilweave_demo_fr'
local expected=phase=='current' and aw.VERSION or '1.29.0'
assert(aw.check(demo,expected) and aw.check(fr,expected))
local id='aw_upgrade_129'
local version=seed and 1 or 2
local path='anvilweave/'..id..'/stock'
local function snapshot() return dfhack.persistent.getSiteData(path) end
aw.register(id,{
    version=version..'.0.0',requires={anvilweave='^1.29.0'},
    records={stock={version=version,migrations=not seed and {
        [2]=function(row)
            return {total=row.bins[1]+row.bins[2],flag=row.flag,name=row.name}
        end} or nil}},
})
local client,m=aw.mod(id,1),aw.mod(demo,1)
if seed then
    assert(not snapshot(),'expected an unused test fixture')
    client:set('stock',{bins={7,11},flag=false,name='仓库'})
    m:configure{bonus=85,days=7,dailyReport=false,reportStyle='both'}
    m:set('industry',{count=12,last_job=409})
    m:set('jobs',37)
    m:set('products',{count=18})
    aw.setLanguage('fr-CA')
end
local row=assert(snapshot())
assert(row.version==1 and row.value.flag==false and row.value.name=='仓库')
local config=m:config()
assert(config.bonus==85 and config.days==7 and not config.dailyReport and config.reportStyle=='both')
assert(m:get('jobs')==37 and m:get('industry').last_job==409 and m:get('products').count==18)
assert(aw.language()=='fr-ca' and m:t('target')=='Objectif de stock')
if not seed then
    assert(aw.storage(id).pending==1)
    assert(client:previewData('stock').total==18 and snapshot().version==1)
    local stock=client:get('stock')
    assert(stock.total==18 and stock.flag==false and stock.name=='仓库')
    local migrated=snapshot()
    assert(migrated.version==2 and migrated.backup.version==1 and migrated.backup.value.bins[2]==11)
    assert(aw.storage(id).pending==0)
    client:set('stock',{total=19})
    assert(client:recoverData('stock').total==18 and client:get('stock').total==19)
    assert(client:recoverData('stock',true).total==18 and client:get('stock').total==18)
    assert(m:get('jobs')==37 and aw.check(demo))
end
print('PASS fortress upgrade',phase,dfhack.getDFHackVersion(),'AW',aw.VERSION,'demo + FR',expected)
