-- Inspect the host inventory without importing a mod or walking other script roots.
local base='D:/steamapps/common/Dwarf Fortress/'
local active='data/installed_mods/Alpha (7)'
local workshop='../../workshop/content/975370/123'
local raw=base..'mods/Raw'
local a=base..active..'/scripts_modactive'
local b=workshop..'/scripts_modinstalled'
local root='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
local world,loaded,executed,listed=false,0,0,{}
local function forbidden() executed=executed+1;error('script execution not permitted') end
local function file(path) return {path=path,isdir=false} end
local files={
    [a]={file('common.lua'),file('active.lua')},
    [b]={file('common.lua'),file('beta.lua'),file('ignored.txt'),{path='internal',isdir=true}},
}
local selected={common=b..'/common.lua',active=a..'/active.lua',
    beta='D:\\STEAMAPPS\\Workshop\\content\\975370\\123\\scripts_modinstalled\\beta.lua'}
local rows={{path=base..active..'/.',id='alpha'},{path=workshop..'/.',id='beta'},{path=raw..'/.',id='raw'}}
local metadata={
    [base..active]={ID='alpha',NUMERIC_VERSION=7,DISPLAYED_VERSION='0.7.0'},
    [workshop]={ID='beta',NUMERIC_VERSION=5,DISPLAYED_VERSION='5'},
    [raw]={ID='raw',NUMERIC_VERSION=12},
}
local manager={
    get_mod_paths=function(sub) assert(sub=='.');return rows end,
    get_mod_info_metadata=function(path) return metadata[path] end,
    get_active_mods=function()
        assert(world)
        return {{id='alpha',path=active,vanilla=false},{id='vanilla',path='data/vanilla/one',vanilla=true}}
    end,
    reload=forbidden,foreach_module_script=forbidden,
}
local mounts={'hack/scripts',base..'raw/scripts',b,b..'/'}
local env=setmetatable({
    reqscript=forbidden,dfhack_flags={module=true},io={open=forbidden,lines=forbidden},
    require=function(id)
        if id~='script-manager' then forbidden() end
        loaded=loaded+1
        return manager
    end,
    dfhack={
        isWorldLoaded=function() return world end,
        internal={getScriptPaths=function() return mounts end},
        findScript=function(name) return selected[name] end,
        filesystem={
            getBaseDir=function() return base end,
            listdir_recursive=function(path,depth,prefix)
                listed[#listed+1]=path
                assert(depth==0 and prefix==false)
                return files[path]
            end,
        },
    },
},{__index=_G})
assert(loadfile(root..'host-discovery.lua','t',env))()
assert(loaded==0 and #listed==0)
assert(env.normalize('@'..b..'/.././scripts_modinstalled/BETA.lua')==env.normalize(selected.beta))
assert(env.normalize(nil)==nil and env.normalize('=no file')==nil)
assert(env.normalize('invalid\npath')==nil and env.normalize('@')==nil)
local title=env.snapshot()
assert(title.available and not title.partial and not title.world and not title.reason)
assert(#title.packages==3 and loaded==1 and #listed==1 and listed[1]==b)
assert(not title.packages[1].active and #title.packages[1].roots==0)
local beta=title.packages[2]
assert(beta.version=='5' and beta.numeric_version==5 and beta.path==workshop and not beta.active)
assert(#beta.roots==1 and beta.roots[1]==b and #beta.entries==2)
assert(beta.entries[2].name=='beta' and beta.entries[2].scope=='installed' and beta.entries[2].selected)
assert(title.packages[3].id=='raw' and #title.packages[3].entries==0 and not title.packages[3].version)
beta.entries[2].name='edited copy'
world=true
table.insert(mounts,1,a)
local site=env.snapshot()
local alpha=site.packages[1]
assert(site.world and site.available and not site.partial and #site.packages==3)
assert(alpha.active and alpha.version=='0.7.0' and alpha.path==base..active and #alpha.roots==1)
assert(alpha.entries[1].name=='common' and alpha.entries[1].scope=='active')
assert(alpha.entries[1].selected==false and alpha.entries[2].selected)
assert(site.packages[2].entries[1].selected and site.packages[2].entries[2].name=='beta')
world=false
assert(env.snapshot().reason=='stale_mount')
table.remove(mounts,1)
assert(not env.snapshot().packages[1].active)
print('PASS host discovery title, Workshop path, world mounts, shadowing and RAW-only package')

local function partial(code)
    local result=env.snapshot()
    assert(result.available and result.partial and result.reason==code, tostring(result.reason))
    return result
end
selected.beta=nil
assert(partial('resolution_unavailable').packages[2].entries[2].selected==nil)
files[b]={file('../escape.lua'),file('evil\nname.lua'),file('inside\\child.lua')}
assert(#partial('invalid_entry').packages[2].entries==0)
files[b]=nil
partial('entries_unavailable')
files[b]={}
for i=1,2050 do files[b][i]=file('example'..i..'.lua');selected['example'..i]=b..'/example'..i..'.lua' end
assert(#partial('truncated').packages[2].entries==2048)
files[b]={}
metadata[raw]=nil
assert(partial('metadata_unavailable').packages[3].id=='raw')
metadata[raw]={ID='raw',NUMERIC_VERSION=12}
env.dfhack.internal=nil
partial('paths_unavailable')
manager.get_mod_paths=function() error('private directory') end
local unavailable=env.snapshot()
assert(not unavailable.available and unavailable.reason=='inventory_unavailable' and #unavailable.packages==0)
env.dfhack=nil
assert(not env.snapshot().available and executed==0)
print('PASS host discovery no script execution, missing APIs, stale mounts, bad entries and capacity')
