-- DFHack lua -f <path> test-copy in an isolated paused portable QA fortress.
-- Uses the stock eventful plugin and an absent name. Does not load or enable plugins.
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert((...)=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
assert(aw.AUDIT_API==1 and aw.PLUGIN_API==1)
local owner,helper,absent='aw_audit_test','aw_audit_helper','aw_audit_nonexistent'
local key='aw_audit_test.panel'
for _,row in ipairs(aw.diagnose()) do assert(row.id~=owner and row.id~=helper) end
for _,row in ipairs(aw.claims()) do assert(row.resource~=key) end
local before=aw.audit()
local function run()
    local version=dfhack.getDFHackVersion()
    local stock=aw.pluginStatus('eventful',version)
    assert(stock.loaded and stock.version_match and stock.ok)
    assert(aw.pluginStatus(absent).code=='plugin_missing')
    assert(aw.pluginStatus('eventful',version..'-other').code=='plugin_version')
    local spec={version='1.0.0',requires={[helper]='*'},
        plugin_checks={eventful={dfhack=version},[absent]={optional=true}}}
    aw.register(owner,spec)
    local r=aw.audit(owner)
    assert(r.status=='fail' and r.errors==1 and r.warnings==1 and r.issues[1].code=='missing')
    aw.register(helper,{version='1.0.0'})
    r=aw.audit(owner)
    assert(r.ok and r.status=='warn' and r.issues[1].code=='plugin_missing')
    spec.plugin_checks[absent].optional=false
    aw.register(owner,spec)
    assert(aw.audit(owner).status=='fail' and aw.check(owner))
    spec.plugin_checks[absent]=nil
    aw.register(owner,spec)
    local a,b=aw.mod(owner),aw.mod(helper)
    assert(a:claim(key,5) and not b:claim(key,2))
    r=aw.audit(helper)
    assert(r.ok and #r.claims==1 and r.claims[1].owner==owner and r.claims[1].waiting==1)
    assert(a:release(key) and aw.audit(helper).claims[1].owner==helper and b:release(key))
    assert(aw.audit(owner).status=='partial' and aw.audit(owner).coverage.untimed[1]==owner)
end
local ok,err=xpcall(run,debug.traceback)
aw.unregister(owner)
aw.unregister(helper)
assert(ok,err)
local after=aw.audit()
assert(before.registered==after.registered and before.errors==after.errors and before.warnings==after.warnings)
assert(before.coverage.active==after.coverage.active and #before.claims==#after.claims)
print('PASS AnvilWeave audit: live plugin states, declarations, dependencies and resource handoff')
