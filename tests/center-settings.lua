-- A scoped Settings page must choose its source before reading values.
-- Both a saved config migration and a live option reader can run mod code.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,modules,store,reads,writes=false,{},{},{},0
local function ready() return loaded end
dfhack={isMapLoaded=ready,isSiteLoaded=ready,onStateChange={},
    printerr=function(line) assert(line:find('stopped alpha: registration removed',1,true),line) end,
    world={isFortressMode=ready},persistent={
        getSiteData=function(path,default)
            reads[path]=(reads[path] or 0)+1
            return store[path] or default
        end,
        saveSiteData=function(path,data)
            writes=writes+1
            store[path]=data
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
local rt=reqscript('internal/anvilweave/runtime')
local catalog=reqscript('internal/anvilweave/catalog')
local function page(id)
    local rows,heading,empty=catalog.content({id='settings',title='Settings'},id)
    if id and loaded then
        assert(heading:find(id,1,true))
        for _,r in ipairs(rows) do assert(r.owner==id) end
    end
    return rows,empty
end
local migrated,other,updated=0,0,0
local path='anvilweave.settings/alpha.ext'
store[path]={version=1,values={flag=true}}
aw.register('alpha',{version='1.0.0',config={flag={default=false}}})
aw.register('alpha.ext',{version='1.0.0',config={flag={default=false}},configVersion=2,
    migrations={[2]=function(v) migrated=migrated+1;return v end}})
aw.register('blocked',{version='1.0.0',requires={missing='*'},config={flag={default=true}}})
aw.register('empty',{version='1.0.0'})
assert(#page('alpha')==0)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('alpha.ext')
local value=true
local function forbidden() error('unexpected update') end
a:option('flag',{default=true},function() return value end,
    function(_,v) updated=updated+1;value=v end)
b:option('flag',{default=false},function() other=other+1;error('other reader') end,forbidden)
-- Match the complete mod ID even when another owner has the same prefix and key.
local rows=page('alpha')
assert(#rows==2 and rows[1].id=='alpha/flag' and rows[1].value==false)
assert(rows[2].id=='option/alpha/flag' and rows[2].value==true)
assert(rt.set_option(rows[2].option,false)==false and updated==1)
assert(page('alpha')[2].value==false)
assert(not pcall(rt.set_option,rows[2].option,true) and updated==1)
local function unavailable(id,reason)
    local list,message=page(id)
    assert(#list==0 and message:find(id,1,true) and message:find(reason,1,true))
end
unavailable('a','unavailable')
unavailable('empty','no settings')
unavailable('blocked','is blocked')
assert(aw.unregister('alpha'))
unavailable('alpha','unavailable')
assert(not reads[path] and other==0 and migrated==0 and writes==0)
-- A legacy client can own options without a config declaration.
local legacy=aw.mod('legacy')
legacy:option('enabled',{default=true},function() return false end,forbidden)
assert(page('legacy')[1].id=='option/legacy/enabled')
assert(other==0 and migrated==0 and writes==0)
-- The unscoped route continues to enumerate all active owners. One failing
-- getter must not hide a valid configuration or the next client's option.
local all=page()
assert(#all==3 and all[1].id=='alpha.ext/flag' and all[1].value)
assert(all[2].id=='option/alpha.ext/flag' and all[2].state=='BLOCKED' and not all[2].action)
assert(all[3].id=='option/legacy/enabled')
assert(migrated==1 and other==1 and writes==1 and store[path].version==2)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#page('legacy')==0 and other==1 and writes==1)
print('PASS scoped settings, exact IDs, isolated config migrations and option readers, stale and legacy owners')
