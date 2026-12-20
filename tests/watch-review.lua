-- Exercise the actual resolver and watch delta. Only host values are simulated.
local version,hack,platform='53.17','53.17-r2','windows'
local calls,modules=0,{}
local function forbidden() calls=calls+1;error('unexpected side effect') end
dfhack={getDFVersion=function() return version end,getDFHackVersion=function() return hack end,
    getOSType=function() return platform end,isSiteLoaded=function() return false end,
    run_command=forbidden,run_command_silent=forbidden}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({io={open=forbidden}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local reg=reqscript('internal/anvilweave/registry')
local model=reqscript('internal/anvilweave/watch-model')
local review=reqscript('internal/anvilweave/watch-review')
local graph,capture
capture=model.capture
model.capture=function(state,host)
    graph=state
    return capture(state,host)
end
local function add(id,spec)
    spec=spec or {}
    spec.version=spec.version or '1.0.0'
    assert(reg.declare(id,spec,'@private_origin/'..id))
end
local function inspect(old)
    local sample=reg.watch_source()
    local report=model.compare(old,sample,true)
    local r=review.build(report,graph)
    local rank={blocked=1,lost=2,check=3}
    local counts,byid={blocked=0,lost=0,check=0},{}
    local prior
    for _,item in ipairs(r.items) do
        assert(not byid[item.id] and item.id~='anvilweave' and item.chain[1]==item.id)
        if prior then
            assert(rank[prior.kind]<rank[item.kind] or prior.kind==item.kind and prior.id<item.id)
        end
        prior=item
        byid[item.id]=item
        counts[item.kind]=counts[item.kind]+1
        assert(#item.chain<=16 and type(item.truncated)=='boolean')
    end
    assert(model.equal(counts,r.counts))
    local function safe(value)
        if type(value)=='table' then
            for k,v in pairs(value) do safe(k);safe(v) end
        else
            assert(type(value)~='function' and not tostring(value):find('private',1,true))
        end
    end
    safe(r)
    assert(calls==0)
    return byid,counts,report
end
local function path(row,kind,via,chain,source,range)
    assert(row and row.kind==kind and row.via==via and not row.truncated,chain)
    assert(table.concat(row.chain,'/')==chain and row.source==source and row.range==range,chain)
end
reg.init('1.0.0')
add('provider')
add('consumer',{requires={provider='^1.0.0'}})
add('bakery',{requires={consumer='*'}})
add('optional',{optional={provider='^1.0.0',consumer='*'}})
add('still_usable',{requires={optional='*'}})
add('steady',{requires={provider='>=1.0.0'}})
add('extra',{optional={provider='*'}})
add('unusable',{requires={provider='^5.0.0'}})
add('old_warning',{optional={provider='^5.0.0'}})
add('diamond',{requires={steady='*',provider='*'}})
add('nested',{requires={diamond='*'}})
add('core_user',{requires={anvilweave='*'}})
add('unrelated')
local base=reg.watch_source()
assert(not next((inspect(base))))
add('provider',{version='2.0.0'})
local rows,c,report=inspect(base)
assert(c.blocked==2 and c.lost==1 and c.check==4)
path(rows.consumer,'blocked','required','consumer/provider','provider','^1.0.0')
path(rows.bakery,'blocked','indirect','bakery/consumer/provider','provider')
path(rows.optional,'lost','optional','optional/consumer','consumer','*')
path(rows.steady,'check','required','steady/provider','provider','>=1.0.0')
path(rows.extra,'check','optional','extra/provider','provider','*')
path(rows.nested,'check','indirect','nested/diamond/provider','provider')
assert(not rows.still_usable and not rows.unusable and not rows.old_warning and not rows.provider)
assert(not rows.core_user and not rows.unrelated)
rows.optional.chain[2]='tampered'
assert(model.equal(report,model.compare(base,reg.watch_source(),true)))
assert(inspect(base).optional.chain[2]=='consumer')
assert(reg.forget('provider','@private_origin/provider'))
rows,c=inspect(base)
path(rows.consumer,'blocked','required','consumer/provider','provider','^1.0.0')
path(rows.extra,'lost','optional','extra/provider','provider','*')
assert(c.blocked==5 and c.lost==2 and c.check==0)
add('provider')
reg.init('2.0.0')
rows,c=inspect(base)
assert(c.check==1 and rows.core_user.source=='anvilweave')
print('PASS watch review counts, shortest required and optional chains, withdrawal and core changes')

add('exact',{compatibility={df='53.17'}})
add('exact_child',{requires={exact='*'}})
add('wide',{compatibility={dfhack='>=53.17-r1'}})
add('profile',{compatibility={profile='fortress-lua'}})
add('bridge',{requires={wide='*'}})
add('feature',{compatibility={features={preview={df='53.17',lua={'dfhack.maps.getTileBlock'}}}}})
add('native_user',{plugin_checks={eventful={dfhack='53.17-r2'}}})
add('irrelevant',{requires={gone='*'},compatibility={profile='fortress-lua'}})
base=reg.watch_source()
hack='53.18-r1'
rows,c=inspect(base)
assert(not rows.exact and not rows.exact_child and not rows.irrelevant)
assert(rows.wide.via=='host' and rows.wide.host[1]=='dfhack' and #rows.wide.host==1)
assert(rows.feature.kind=='check' and rows.native_user.kind=='check')
path(rows.bridge,'check','indirect','bridge/wide','wide')
assert(rows.bridge.host[1]=='dfhack')
version='53.18'
rows,c=inspect(base)
path(rows.exact,'blocked','host','exact')
path(rows.exact_child,'blocked','indirect','exact_child/exact','exact')
assert(#rows.exact.host==1 and rows.exact.host[1]=='df')
assert(rows.profile.kind=='check' and table.concat(rows.profile.host,',')=='df,dfhack')
assert(rows.feature.kind=='check' and rows.native_user.kind=='check' and not rows.irrelevant)
rows.exact.host[1]='changed'
assert(rows.exact_child.host[1]=='df')
base=reg.watch_source()
platform='linux'
rows,c=inspect(base)
assert(c.blocked==1 and c.check==0 and c.lost==0)
assert(table.concat(rows.profile.host)== 'platform')
assert(not rows.wide and not rows.feature and not rows.native_user and not rows.irrelevant)
print('PASS watch review host axes, profile requirements, feature and plugin declarations without probing')

add('cycle_a',{optional={cycle_b='*'}})
add('cycle_b',{optional={cycle_a='*'}})
add('self',{optional={self='*'}})
add('deep')
for i=1,80 do
    add('level'..i,{requires={[i==1 and 'deep' or 'level'..(i-1)]='*'}})
end
base=reg.watch_source()
add('deep',{version='2.0.0'})
add('cycle_a',{version='2.0.0',optional={cycle_b='*'}})
add('self',{version='2.0.0',optional={self='*'}})
add('fault_a',{requires={fault_b='*'}})
add('fault_b',{requires={fault_a='*'}})
rows,c=inspect(base)
assert(rows.cycle_b.source=='cycle_a' and not rows.cycle_a and not rows.self)
assert(rows.fault_a.kind=='blocked' and rows.fault_b.kind=='blocked')
assert(c.blocked==2 and c.check==81)
assert(not rows.level15.truncated and #rows.level15.chain==16)
assert(rows.level80.truncated and rows.level80.source=='deep' and rows.level80.chain[16]=='level65')
add('cycle_b',{version='3.0.0',optional={cycle_a='*'}})
rows=inspect(base)
assert(rows.cycle_b.source=='cycle_a' and rows.cycle_a.source=='cycle_b')
print('PASS watch review cycle isolation and bounded paths')
