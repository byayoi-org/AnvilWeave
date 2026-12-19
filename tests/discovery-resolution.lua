-- End-to-end public discovery against a synthetic Windows DFHack inventory.
-- The real host adapter, registry and analysis run. No mod files are opened.
local root='D:/private/fortress/'
local a,b,c=root..'data/installed_mods/A (3)',root..'mods/B',root..'mods/C'
local active,installed=a..'/scripts_modactive',a..'/scripts_modinstalled'
local second,third=b..'/scripts_modinstalled',c..'/scripts_modinstalled'
local packages={{id='Forge',path=a..'/.'},{id='forge',path=b..'/.'},{id='Third',path=c..'/.'}}
local metadata={}
for i,p in ipairs(packages) do
    metadata[p.path:sub(1,-3)]={ID=p.id,NUMERIC_VERSION=i+2,DISPLAYED_VERSION='preview'}
end
local dirs,resolve,forbidden_calls
forbidden_calls=0
local function forbidden()
    forbidden_calls=forbidden_calls+1
    error('No script loading, file reads or writes during discovery')
end
local manager={
    get_mod_paths=function(sub) assert(sub=='.');return packages end,
    get_active_mods=function()
        return {{id='Forge',path='data/installed_mods/A (3)',numeric_version=3,vanilla=false}}
    end,
    get_mod_info_metadata=function(path) return metadata[path] end,
    reload=forbidden,foreach_module_script=forbidden,list=forbidden,getModStatePath=forbidden,
}
local function off() return false end
dfhack={
    onStateChange={},isMapLoaded=off,isSiteLoaded=off,isWorldLoaded=function() return true end,
    world={isFortressMode=off},printerr=error,persistent={saveSiteData=forbidden},
    run_command=forbidden,run_script=forbidden,script_environment=forbidden,
    internal={getScriptPaths=function() return {'hack/scripts',active,installed,second,third} end},
    filesystem={
        getBaseDir=function() return root end,
        listdir_recursive=function(path,depth,prefix)
            if depth~=0 or prefix~=false or path=='hack/scripts' then forbidden() end
            local name=dirs[path]
            if name==false then error('private directory unavailable') end
            return name and {{path=name..'.lua',isdir=false}} or {}
        end,
    },
    findScript=function(name) return resolve(name) end,
}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules={}
function reqscript(name)
    if name~='anvilweave' and not name:match('^internal/anvilweave/[%w_-]+$') then forbidden() end
    if not modules[name] then
        local env=setmetatable({
            dfhack_flags={module=true},io={open=forbidden,lines=forbidden},loadfile=forbidden,
            dofile=forbidden,require=function(key)
                if key~='script-manager' then forbidden() end
                return manager
            end,
        },{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local function private(value)
    if type(value)=='table' then
        for k,v in pairs(value) do private(k); private(v) end
    elseif type(value)=='string' then assert(not value:lower():find('private',1,true)) end
end
local function snapshot(id)
    local r=aw.discovery(id)
    assert(r.available and r.world and r.analysis_api==1 and forbidden_calls==0)
    private(r)
    return r,r.collisions[1]
end
local function package_row(r,id)
    for _,row in ipairs(r.packages) do if row.id==id then return row end end
    error('Missing package '..id)
end
local function finding(row,code,severity)
    for _,f in ipairs(row.findings) do
        if f.code==code then assert(f.severity==severity); return f end
    end
    error('Missing finding '..code)
end

-- ID case matters even where the filesystem ignores case. The selected path
-- uses another drive-letter case and separators. Three packages share a command.
dirs={[active]='Echo',[second]='echo',[third]='ECHO'}
resolve=function() return 'd:\\PRIVATE\\fortress\\DATA\\installed_mods\\A (3)\\scripts_modactive\\echo.lua' end
local r,g=snapshot()
assert(not r.partial and #r.packages==3 and r.analysis.entries==3)
assert(r.external==3 and r.registered==0 and r.shadowed==2)
assert(#r.collisions==1 and r.analysis.collisions==1 and g.cross_package and #g.candidates==3)
assert(g.resolution=='selected' and g.winner.id=='Forge' and g.winner.scope=='active')
local win=package_row(r,'Forge')
assert(win.active and not win.duplicate and win.entries[1].selected)
assert(finding(win,'entry_shadows','warning').count==2)
for _,id in ipairs{'forge','Third'} do
    local row=package_row(r,id)
    assert(not row.active and not row.duplicate and not row.entries[1].selected)
    assert(row.entries[1].resolved_by=='Forge' and row.entries[1].resolved_scope=='active')
    assert(finding(row,'entry_shadowed','warning').peer=='Forge')
end
local filtered,collision=snapshot('forge')
assert(#filtered.packages==1 and filtered.packages[1].id=='forge')
assert(collision.winner.id=='Forge' and #collision.candidates==3 and filtered.analysis.entries==1)
assert(#snapshot('FORGE').packages==0)
local info,why=aw.scriptInfo('forge','echo')
assert(not info and why=='shadowed' and forbidden_calls==0)

-- The world load list and installed metadata are independent. Compare only
-- numeric builds for the exact active ID and root, never display versions.
metadata[a].NUMERIC_VERSION=4
r=snapshot('Forge')
local drift=finding(r.packages[1],'active_version_mismatch','warning')
assert(drift.world_build==3 and drift.disk_build==4 and r.packages[1].active_numeric_version==3)
assert(not snapshot('forge').packages[1].active_numeric_version)
metadata[a].NUMERIC_VERSION=3

-- One package exposing two scopes is not a cross-package conflict.
dirs={[active]='echo',[installed]='echo'}
r,g=snapshot()
assert(not r.partial and #r.collisions==1 and not g.cross_package)
assert(r.analysis.collisions==0 and r.analysis.warnings==0 and r.analysis.affected==0)
local override=finding(package_row(r,'Forge'),'scope_override','info')
assert(override.scope=='installed' and override.peer_scope=='active')

-- Only one candidate appears selected. The other lookup actually returned an
-- unrelated target, so the apparent winner must not be blamed for shadowing it.
dirs={[active]='echo',[second]='echo'}
local calls=0
resolve=function()
    calls=calls+1
    return calls==1 and (active..'/echo.lua') or (root..'hack/scripts/echo.lua')
end
r,g=snapshot()
assert(calls==2 and r.partial and r.reason=='resolution_changed' and r.analysis.status=='partial')
assert(g.cross_package and g.resolution=='inconsistent' and not g.winner)
for _,id in ipairs{'Forge','forge'} do
    local row=package_row(r,id)
    assert(not row.entries[1].resolved_by and not row.entries[1].resolved_scope)
    assert(not finding(row,'resolution_changed','unknown').peer)
end
assert(r.analysis.warnings==0 and r.analysis.unknown==2)

-- Resolver outside the inventory, resolver failure and unreadable roots are
-- three distinct outcomes. None permits a guessed winner.
resolve=function() return root..'hack/scripts/echo.lua' end
r,g=snapshot()
assert(not r.partial and g.resolution=='unattributed' and not g.winner)
assert(not finding(package_row(r,'Forge'),'entry_shadowed','warning').peer)
resolve=function() return nil end
r,g=snapshot()
assert(r.partial and r.reason=='resolution_unavailable' and g.resolution=='unknown' and not g.winner)
assert(r.analysis.unknown==2 and r.analysis.warnings==0)
finding(package_row(r,'forge'),'entry_unresolved','unknown')
calls=0
resolve=function()
    calls=calls+1
    if calls==1 then return active..'/echo.lua' end
end
r,g=snapshot()
local unknown=package_row(r,'forge')
assert(r.partial and r.reason=='resolution_unavailable' and r.analysis.status=='partial')
assert(g.resolution=='unknown' and not g.winner)
assert(unknown.entries[1].selected==nil and not unknown.entries[1].resolved_by)
assert(not finding(unknown,'entry_unresolved','unknown').peer)

dirs[second]=false
resolve=function() return active..'/echo.lua' end
r,g=snapshot()
assert(r.partial and r.reason=='entries_unavailable' and not g and r.analysis.collisions==0)
info,why=aw.scriptInfo('Forge','echo')
assert(not info and why=='incomplete')
assert(not aw.check('Forge') and not aw.check('forge') and forbidden_calls==0)
print('PASS discovery resolution, case, scope, unstable and unknown lookups, unreadable roots and no client code')
