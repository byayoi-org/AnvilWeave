-- One process and a fresh registry per order. See CLIENT-TEST.md for the probe contract.
local manifest = assert(io.open('clients.txt'))
local order, version, probe = manifest:read('l','l','l')
local clients, roots, modules = {}, {anvilweave='anvilweave/'}, {}
for line in manifest:lines() do
    local name, release = line:match('^(%S+) (%S+)$')
    roots[name] = name..'/scripts_modinstalled/'
    clients[#clients+1] = {name=name, id=name:gsub('-','_'), version=release}
end
manifest:close()
local inspect = probe=='True' and assert(loadfile('probe.lua','t'))

SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
local sites, site, errors, timers, serial = {A={}, B={}}, nil, {}, {}, 0
local function loaded() return site~=nil end
df = {global={world={frame_counter=1,items={other={IN_PLAY={}}}}}, item_type={DRINK=0,[0]='DRINK'}}
dfhack = {
    onStateChange={}, isMapLoaded=loaded, isSiteLoaded=loaded, world={isFortressMode=loaded},
    getDFVersion=function() return version:match('^[^-]+') end,
    getDFHackVersion=function() return version end,
    getOSType=function() return 'windows' end,
    printerr=function(message) errors[#errors+1]=tostring(message) end,
    units={getCitizens=function() return {} end},
    persistent={
        getSiteData=function(k, fallback)
            if site[k]~=nil then return site[k] end
            return fallback
        end,
        saveSiteData=function(k,v) site[k]=v end,
        deleteSiteData=function(k) site[k]=nil end,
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

local function run()
    local aw = reqscript('anvilweave')
    print(('AW %s | simulated DFHack %s | %s'):format(aw.VERSION, version, order))
    for _, client in ipairs(clients) do
        print('register '..client.id..' '..client.version)
        reqscript(client.name)
    end
    -- Check only after the entire registration pass. Providers may arrive last.
    local function check(phase, key, index)
        for _, client in ipairs(clients) do
            local ok, reason = aw.check(client.id, client.version)
            assert(ok, client.id..' registration/dependency: '..tostring(reason))
            if phase=='registered' and aw.DIAGNOSTICS_API==1 then
                for _, dep in ipairs(aw.diagnostics(client.id).dependencies) do
                    print(('%s %s %s: %s'):format(client.id, dep.optional and 'optional' or 'requires',
                        dep.target, dep.state))
                end
            end
            local row = aw.LIFECYCLE_API==1 and aw.lifecycle(client.id).mods[1]
            if row then
                local expected = loaded() and 'running' or 'waiting'
                assert(row.status==expected and not row.stop_error,
                    ('%s %s (expected %s): %s'):format(client.id,row.status,expected,
                        row.stop_error or row.last_error or row.reason or row.dependency or 'unknown'))
            end
        end
        if inspect then
            local ok, why = inspect(aw,{phase=phase,site=key,index=index,order=order})
            assert(ok~=false,why or 'Probe returned false')
        end
        if phase=='unloaded' then assert(not next(timers),'Active timer after unload') end
        assert(#errors==0,table.concat(errors,'\n'))
    end
    check('registered',nil,0)
    local change = assert(dfhack.onStateChange.anvilweave, 'Missing AW state handler')
    for i, key in ipairs{'A','B','A'} do
        print(('load %s #%d'):format(key,i))
        site=sites[key]
        change(SC_MAP_LOADED)
        change(SC_MAP_LOADED) -- Duplicate notification must not start a second session.
        check('loaded',key,i)
        print(('unload %s #%d'):format(key,i))
        site=nil
        change(SC_MAP_UNLOADED)
        check('unloaded',key,i)
    end
    print('PASS '..order..' A-B-A')
end
local ok, message = xpcall(run, debug.traceback)
if not ok then print(message); error('Client check failed') end
