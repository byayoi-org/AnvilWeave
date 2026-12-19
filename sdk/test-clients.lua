-- One process and a fresh registry per order. See CLIENT-TEST.md for the probe contract.
local manifest = assert(io.open('clients.txt'))
local order, version, probe, stage, export, diagnose = manifest:read('l','l','l','l','l','l')
local replay = stage=='restart' or stage=='downgrade'
local clients, roots, modules = {}, {anvilweave='anvilweave/'}, {}
for line in manifest:lines() do
    local name, release, aliases = line:match('^(%S+) (%S+)(.*)$')
    roots[name] = name..'/scripts_modinstalled/'
    clients[#clients+1] = {name=name, id=name:gsub('-','_'), version=release, aliases=aliases}
end
manifest:close()
local inspect = probe=='True' and assert(loadfile('probe.lua','t'))

SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
local sites, site, errors, timers, serial = {A={}, B={}}, nil, {}, {}, 0
local codec = assert(loadfile('client-state.lua','t'))()
local path = 'sites-'..order..'.bin'
if stage=='candidate' or replay then
    local input = assert(io.open(path,'rb'))
    local bytes = input:read(4*1024*1024+1)
    assert(input:close())
    sites=codec.decode(bytes)
    assert(next(sites.A) and next(sites.B), 'Missing simulated site state')
end
-- Site data is stored by value. Unsaved mutations must not survive a reload.
local function copy(v)
    if type(v)~='table' then return v end
    return codec.decode(codec.encode{A=v,B={}}).A
end
local function loaded() return site~=nil end
-- Record attempted writes even if a mod catches the host error.
local function writable()
    if replay then
        errors[#errors+1]='Read-only replay attempted a site write'
        error(errors[#errors],2)
    end
end
df = {global={world={frame_counter=1,items={other={IN_PLAY={}}}}},
      item_type={DRINK=0,[0]='DRINK',FOOD=1,[1]='FOOD'}}
dfhack = {
    onStateChange={}, isMapLoaded=loaded, isSiteLoaded=loaded, world={isFortressMode=loaded},
    getDFVersion=function() return version:match('^[^-]+') end,
    getDFHackVersion=function() return version end,
    getOSType=function() return 'windows' end,
    printerr=function(message) errors[#errors+1]=tostring(message) end,
    units={getCitizens=function() return {} end},
    persistent={
        getSiteData=function(k, fallback)
            if site[k]~=nil then return copy(site[k]) end
            return fallback
        end,
        saveSiteData=function(k,v) writable(); site[k]=copy(v) end,
        deleteSiteData=function(k) writable(); site[k]=nil end,
    },
    timeout=function(_,_,callback)
        serial=serial+1
        timers[serial]=callback
        return serial
    end,
    timeout_active=function(id,callback) timers[id]=callback end,
}

function reqscript(name)
    if not modules[name] then
        local owner = name:match('^internal/([^/]+)/') or name
        local root = assert(roots[owner], 'No module named '..name)
        assert(not name:find('..',1,true) and not name:find('\\'), 'Invalid module path')
        local env = setmetatable({dfhack_flags={module=true},qerror=error}, {__index=_G})
        assert(loadfile(root..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end

-- A module scan must return before resolving the target or registering anything.
-- Expose only the flag, so even a cached reqscript call would fail the test.
local function scan_aliases(client)
    for alias in client.aliases:gmatch('%S+') do
        local env = {dfhack_flags={module=true}}
        assert(loadfile(roots[client.name]..alias..'.lua','t',env))()
        print('scan alias '..alias..' -> '..client.name)
    end
end

local function run()
    local aw = reqscript('anvilweave')
    print(('AW %s | simulated DFHack %s | %s'):format(aw.VERSION, version, order))
    assert(_VERSION=='Lua 5.3','Unsupported test Lua version')
    assert(aw.API==1 and type(aw.check)=='function','Unsupported AW API')
    assert(aw.LIFECYCLE_API==1 and type(aw.lifecycle)=='function','Unverified AW lifecycle API')
    for _, client in ipairs(clients) do
        client.loads, client.unloads = 0, 0
        if order=='forward' then scan_aliases(client) end
        print('register '..client.id..' '..client.version)
        local module=reqscript(client.name)
        if stage=='declarations' and client.aliases~='' then
            assert(type(rawget(module,'command'))=='function', 'Missing alias target')
        end
        if order=='reverse' then scan_aliases(client) end
    end
    -- Check only after the entire registration pass. Providers may arrive last.
    if diagnose=='True' then
        assert(loadfile('update-evidence.lua','t'))(aw,clients,order,version,stage)
    end
    if stage=='declarations' then
        -- Record even a blocked graph. No simulated fortress, business probe or save writes.
        assert(diagnose=='True' and #errors==0, 'Incomplete registration pass')
        print('PASS '..order..' declarations')
        return
    end
    local function check(phase, key, index, first_notification)
        for _, client in ipairs(clients) do
            local ok, reason = aw.check(client.id, client.version)
            assert(ok, client.id..' registration/dependency: '..tostring(reason))
            if phase=='registered' and client.aliases~='' then
                assert(type(rawget(modules[client.name],'command'))=='function',
                    client.name..' does not export command() in module mode')
            end
            if phase=='registered' and aw.DIAGNOSTICS_API==1 then
                for _, dep in ipairs(aw.diagnostics(client.id).dependencies) do
                    print(('%s %s %s: %s'):format(client.id, dep.optional and 'optional' or 'requires',
                        dep.target, dep.state))
                end
            end
            local report = aw.lifecycle(client.id)
            local row = report.mods[1]
            assert(not report.mods[2] and (not row or row.id==client.id), 'Invalid scoped lifecycle report')
            if phase=='registered' then client.managed = row~=nil end
            assert(client.managed==(row~=nil), 'Lifecycle declaration changed for '..client.id)
            if row then
                local expected = loaded() and 'running' or 'waiting'
                assert(row.status==expected and not row.stop_error,
                    ('%s %s (expected %s): %s'):format(client.id,row.status,expected,
                        row.stop_error or row.last_error or row.reason or row.dependency or 'unknown'))
                if phase=='loaded' then
                    assert(report.session==index and row.attempts==1,
                        client.id..' expected one start per session')
                    if not first_notification then client.loads=client.loads+1 end
                elseif phase=='unloaded' then
                    client.unloads=client.unloads+1
                end
            end
        end
        if inspect and not first_notification then
            local ok, why = inspect(aw,{phase=phase,site=key,index=index,order=order,stage=stage})
            assert(ok~=false,why or 'Probe returned false')
            if phase=='loaded' and stage~='fresh' then
                assert(ok==true, 'Upgrade probe must return true on each load')
                -- A legacy probe with a catch-all return true has not checked this stage.
                if replay then assert(why==stage, 'Replay probe must acknowledge its stage') end
            end
        end
        if phase=='unloaded' then assert(not next(timers),'Active timer after unload') end
        assert(#errors==0,table.concat(errors,'\n'))
    end
    check('registered',nil,0)
    local function change(code)
        local handler = assert(dfhack.onStateChange.anvilweave, 'Missing AW state handler')
        handler(code)
    end
    for i, key in ipairs{'A','B','A'} do
        print(('load %s #%d'):format(key,i))
        site=sites[key]
        change(SC_MAP_LOADED)
        check('loaded',key,i,true)
        change(SC_MAP_LOADED) -- Duplicate notification must not start a second session.
        check('loaded',key,i)
        print(('unload %s #%d'):format(key,i))
        site=nil
        change(SC_MAP_UNLOADED)
        check('unloaded',key,i)
    end
    if stage=='baseline' or (stage=='candidate' and export=='True') then
        assert(next(sites.A) and next(sites.B), 'Upgrade needs persisted data at both sites')
        local bytes = codec.encode(sites)
        local output = assert(io.open('saved-'..order..'.bin','wb'))
        assert(output:write(bytes))
        assert(output:close())
    end
    -- Write a separate completion record so client stdout alone cannot signal success.
    local done = assert(io.open('done-'..order..'.txt','w'))
    assert(done:write(aw.VERSION,' ',version,' ',stage,' ',order,'\n'))
    for _,client in ipairs(clients) do
        assert(done:write(client.id,' ',tostring(client.managed),' ',client.loads,' ',client.unloads,'\n'))
    end
    assert(done:close())
    print('PASS '..order..' A-B-A')
end
local ok, message = xpcall(run, debug.traceback)
if not ok then print(message); error('Client check failed') end
