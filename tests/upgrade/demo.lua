-- Use the actual demo and language pack from each ZIP. No demo code
-- is translated to a fixture or updated for the new registry.
local boot,baseline,target,copy=...
local id,fr='anvilweave_demo','anvilweave_demo_fr'
local function check_block(h,version)
    for _,issue in ipairs(h.aw.diagnostics(fr).issues) do
        if issue.code=='version' and issue.target==id and issue.found==version then return end
    end
    error('expected a demo version mismatch for '..version)
end
local function load(core,demo,language,site,blocked)
    local h=boot(core)
    h.scan(language,'anvilweave-demo-fr')
    h.scan(demo,'anvilweave-demo')
    assert(h.aw.check(id))
    assert(h.aw.check(fr)==(not blocked),'unexpected French pack compatibility')
    if blocked then check_block(h,blocked) end
    h.enter(site)
    return h,h.aw.mod(id,1)
end

local saved={}
local original,m=load(baseline,baseline,baseline,saved)
m:configure{bonus=85,days=7,dailyReport=false,reportStyle='both'}
m:set('jobs',37)
m:set('industry',{count=12,last_job=409})
m:set('products',{count=18})
assert(m:t('target',nil,'fr-CA')=='Objectif de stock')
original.leave()

local function check(demo,language,blocked)
    local site=copy(saved)
    local h,client=load(target,demo,language,site,blocked)
    local cfg=client:config()
    assert(cfg.bonus==85 and cfg.days==7 and cfg.dailyReport==false and cfg.reportStyle=='both')
    assert(client:get('jobs')==37 and client:get('products').count==18)
    local r=client:get('industry')
    assert(r.count==12 and r.last_job==409)
    local expected=blocked and 'Stock target' or 'Objectif de stock'
    assert(client:t('target',nil,'fr-CA')==expected)
    assert(h.writes==0,'opening the demo changed a saved value')
    client:set('jobs',38)
    h.leave()
    if blocked then check_block(h,blocked) end
    h.enter(site)
    assert(h.aw.mod(id,1):get('jobs')==38 and h.writes==1)
    h.leave()
end
check(baseline,baseline)
check(target,baseline)
check(target,target)
-- A newer pack requires its matching demo. Keep the old demo running.
check(baseline,target,original.aw.VERSION)
print('PASS original demo saves and French fallback across four upgrade combinations')

-- Generate the preference record through the released CLI. Read it back
-- through the candidate API with the old packs and with their replacements.
if original.aw.PACK_MANAGER_API==1 then
    original.enter(saved)
    local path=id..'/translations/fr/target'
    original.command('pack','priority',fr,'73')
    original.command('pack','choose',path,id)
    original.command('pack','disable',fr)
    original.leave()
    for _,source in ipairs{baseline,target} do
        local h,client=load(target,source,source,copy(saved))
        local status=h.aw.resourceStatus(id)
        local provider=assert(status.providers[1])
        assert(not status.preference_error and provider.id==fr and not provider.enabled)
        assert(provider.priority==73 and h.writes==0)
        assert(client:t('stacks',nil,'fr')=='Count stacks')
        h.command('pack','enable',fr)
        assert(client:t('stacks',nil,'fr')=='Compter les piles')
        assert(client:t('target',nil,'fr')=='Stock target','lost the original-source pin')
        h.command('pack','choose',path,'--auto')
        assert(client:t('target',nil,'fr')=='Objectif de stock')
        h.leave()
    end
    print('PASS '..original.aw.VERSION..' priorities, disabled packs and source pins on original and updated clients')
end
