-- Exercise the public API, real discovery and SHA-256 with a simulated DFHack
-- inventory. No test script from that inventory may be loaded or executed.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local base='D:/private/Dwarf Fortress/'
local root=base..'mods/Example'
local installed,active=root..'/scripts_modinstalled',root..'/scripts_modactive'
local file=installed..'/lamp-test.lua'
local other=base..'hack/scripts/lamp-test.lua'
local rows={{path=root..'/.',id='lamp'}}
local mounts={installed}
local files={[installed]={{path='lamp-test.lua',isdir=false},{path='internal',isdir=true}}}
local selected={['lamp-test']=file,live=active..'/live.lua'}
local world,offline,fault=false,false,nil
local contents='--private\r\n\0\255'
local attempts,opens,closes,reads,scans,violations=0,0,0,0,0,0
local function forbidden()
    violations=violations+1
    error('unexpected script execution, file access or state change')
end
local function loaded() return world end
local manager={
    get_mod_paths=function()
        scans=scans+1
        if offline then error(base) end
        return rows
    end,
    get_mod_info_metadata=function()
        return {ID='lamp',DISPLAYED_VERSION='1.0.0',NUMERIC_VERSION='1000'}
    end,
    get_active_mods=function() return {{path=root,id='lamp'}} end,
    reload=forbidden,foreach_module_script=forbidden,
}
dfhack={
    isWorldLoaded=loaded,isMapLoaded=loaded,isSiteLoaded=loaded,world={isFortressMode=loaded},
    onStateChange={},printerr=error,persistent={getSiteData=function(_,d) return d end,saveSiteData=forbidden},
    run_script=forbidden,enable_script=forbidden,script_environment=forbidden,
    internal={getScriptPaths=function() return mounts end},
    filesystem={
        getBaseDir=function() return base end,
        listdir_recursive=function(dir,depth,prefix)
            if depth~=0 or prefix~=false then forbidden() end
            return files[dir]
        end,
    },
    findScript=function(name)
        local path=selected[name]
        if fault=='before_open' then selected[name]=other end
        return path
    end,
}
local function open(path,mode)
    attempts=attempts+1
    if mode~='rb' or (path~=file and path~=active..'/live.lua') then forbidden() end
    if fault=='open' then return nil,base end
    opens=opens+1
    return {
        seek=function(_,whence)
            if fault=='seek' then return nil,base end
            return whence=='end' and #contents or 0
        end,
        read=function(_,count)
            if type(count)~='number' or count>65537 then forbidden() end
            reads=reads+1
            if fault=='read' then error(base) end
            if fault=='short' then return contents:sub(2) end
            if fault=='grow' then return contents..'x' end
            if fault=='during_read' then selected['lamp-test']=other end
            if #contents>0 then return contents:sub(1,count) end
        end,
        close=function()
            closes=closes+1
            if fault=='close' then return nil,base end
            return true
        end,
    }
end
local prefix='mod/anvilweave/scripts_modinstalled/'
local modules={}
function reqscript(key)
    if key~='anvilweave' and not key:match('^internal/anvilweave/') then forbidden() end
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true},io={open=open,lines=forbidden}},{__index=_G})
        if key=='internal/anvilweave/host-discovery' then
            env.require=function(name)
                if name=='script-manager' then return manager end
                forbidden()
            end
        end
        assert(loadfile(prefix..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
assert(aw.SCRIPT_INFO_API==1 and aw.DISCOVERY_API==1)
local function public(t)
    for k,v in pairs(t) do
        assert(k~='file' and k~='path' and k~='roots')
        if type(v)=='table' then public(v)
        elseif type(v)=='string' then assert(not v:find('private',1,true))
        else assert(type(v)=='number' or type(v)=='boolean') end
    end
end
local function reject(expected,...)
    local value,code=aw.scriptInfo(...)
    assert(value==nil and code==expected,('expected %s, got %s'):format(expected,code))
    assert(opens==closes and violations==0)
end
local function info()
    local row=assert(aw.scriptInfo('lamp','lamp-test'))
    public(row)
    assert(row.id=='lamp' and row.name=='lamp-test' and row.scope=='installed')
    assert(row.version=='1.0.0' and row.numeric_version==1000 and row.bytes==#contents)
    assert(opens==closes and violations==0)
    return row
end
local before=scans
reject('invalid_request')
reject('invalid_request','lamp')
for _,bad in ipairs{'','  ','.','..','../a','a\\b','a:b','id\n','x\0','x\127',('x'):rep(256),false,{},12} do
    reject('invalid_request',bad,'lamp-test')
    reject('invalid_request','lamp',bad)
end
assert(scans==before)
local old=aw.discovery('lamp')
public(old)
assert(old.available and not old.partial and old.packages[1].entries[1].selected)
assert(not old.packages[1].entries[1].sha256)
reject('missing_package','LAMP','lamp-test')
reject('missing_entry','lamp','Lamp-test')
reject('missing_entry','lamp','internal')
rows[2]={path=base..'mods/Other',id='lamp'}
reject('ambiguous_package','lamp','lamp-test')
rows[2]=nil
offline=true
reject('inventory_unavailable','lamp','lamp-test')
offline=false
files[installed][3]={path='../escape.lua',isdir=false}
reject('incomplete','lamp','lamp-test')
files[installed][3]=nil
selected['lamp-test']=nil
reject('incomplete','lamp','lamp-test')
selected['lamp-test']=other
reject('shadowed','lamp','lamp-test')
selected['lamp-test']=file
fault='before_open'
reject('resolution_changed','lamp','lamp-test')
assert(attempts==0)
print('PASS script info exact names, duplicate packages, incomplete inventory, shadowing and selection before open')

selected['lamp-test']=file
for _,mode in ipairs{'open','seek','short','grow','read','close','during_read'} do
    fault=mode
    reject(mode=='during_read' and 'resolution_changed' or 'read_failed','lamp','lamp-test')
end
selected['lamp-test']=file:gsub('/','\\'):upper()
fault=nil
local row=info()
assert(row.state=='external' and not row.world and not row.active and not row.legacy and not row.other_source)
local expected='b6da9b15b6d88e39f09a8c9a57af6dff6e8ba9b48e4eb2473ce92afd4eb486f8'
assert(row.sha256==expected)
row.sha256,row.id='mutated','other'
assert(info().sha256==expected and not aw.check('lamp'))
local lines={}
local env=setmetatable({dfhack_flags={module=false},qerror=error,print=function(s) lines[#lines+1]=s end},{__index=_G})
local command=assert(loadfile(prefix..'anvilweave.lua','t',env))
command('script-info','lamp','lamp-test')
public(lines)
assert(table.concat(lines):find(expected,1,true))
assert(not pcall(command,'script-info','lamp') and not pcall(command,'script-info','lamp','lamp-test','extra'))
contents=''
assert(info().sha256=='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
contents=('a'):rep(65536)
assert(info().sha256=='bf718b6f653bebc184e1479f1935b8da974d701b893afcf49e701f3e2f9f9c5a')
contents=contents..'a'
local count=reads
reject('too_large','lamp','lamp-test')
assert(reads==count)
print('PASS script info binary digests, detached snapshots, bounded reads, errors, handle closure and CLI')

contents='return 1'
world=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
mounts[2]=active
files[active]={{path='live.lua',isdir=false},{path='lamp-test.lua',isdir=false}}
local n=attempts
reject('ambiguous_entry','lamp','lamp-test')
assert(attempts==n)
files[active][2]=nil
local client=aw.mod('lamp')
assert(client:claim('test.slot',1))
local live=assert(aw.scriptInfo('lamp','live'))
assert(live.scope=='active' and live.world and live.active and live.legacy and live.state=='external')
assert(aw.mod('lamp')==client and client:owns('test.slot') and not aw.check('lamp'))
n=attempts
public(aw.discovery())
assert(attempts==n)
world=false
mounts[2]=nil
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
reject('missing_entry','lamp','live')
assert(not info().legacy)
aw.register('lamp',{version='1.0.0'})
assert(info().state=='unlinked' and info().other_source)
assert(load('aw.register("real_alias",{version="1.0.0"})','@'..file,'t',{aw=aw}))()
assert(info().state=='registered' and info().other_source)
print('PASS script info dual mounts, active entry, legacy claims, unload, source aliases and read-only discovery')
