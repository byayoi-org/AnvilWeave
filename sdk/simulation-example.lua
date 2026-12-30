--@ module=true
-- Workshop: scripts_modinstalled/internal/my-mod/simulation-example.lua
-- local reader = reqscript('internal/my-mod/simulation-example')
-- Lua path: local reader = require('my_mod.simulation-example')
-- local m = reqscript('anvilweave').mod('my_mod', 1)
-- local revision, err = reader.scan(m, function(sample, reason)
--     if not sample then print(reason); return end
--     print(sample.job_count, sample.complete, sample.age_ticks)
-- end)
-- reader.cancel(m) -- if the player closes the view before completion
local reader = {}
local key = 'example.fortress_jobs'

function reader.scan(m, receive)
    if not m or type(m.fortressCapabilities) ~= 'function' or type(m.scanSnapshot) ~= 'function'
        or type(m.snapshotPage) ~= 'function' then return nil, 'unsupported_api' end
    if type(receive) ~= 'function' then return nil, 'invalid_callback' end
    local caps, err = m:fortressCapabilities()
    if not caps or caps.schema ~= 1 then return nil, err or 'unsupported_api' end
    return m:scanSnapshot(key, {time=true, jobs=true, budget=24, max_age=100}, function(state, why)
        if not state then return receive(nil, why) end
        local jobs = state.sections.jobs
        if not jobs.consistent then return receive(nil, jobs.reason or 'partial_scan') end
        local page, code = m:snapshotPage(state.revision, 'jobs', 0, 8)
        if not page then return receive(nil, code) end
        receive({cursor=state.cursor, first_page=page, job_count=jobs.count, age_ticks=state.age_ticks,
            stale=state.stale, complete=state.complete, session=state.session})
    end)
end

-- Invoke once per update of your view. Keep the old cursor until done.
function reader.poll(m, cursor)
    if not m or type(m.getChanges)~='function' then return nil,'unsupported_api' end
    local batch, reason = m:getChanges(cursor, {budget=24})
    if not batch then return nil, reason end
    if batch.resync then return nil, 'resync_required' end
    return batch
end

-- Starts the summary on a later frame. Use the same task key across preparation
-- and the scan so closing the view cancels whichever step is still running.
local inventory_key='example.inventory'
function reader.inventory(m,receive)
    if not m or type(m.scanSnapshot)~='function' then return nil,'unsupported_api' end
    if type(receive)~='function' then return nil,'invalid_callback' end
    local function begin()
        return m:scanSnapshot(inventory_key,
            {inventory=true,summary_only=true,budget=64,max_age=1200},receive)
    end
    if type(m.prepareInventoryScan)~='function' then
        local revision,err=begin()
        if not revision then return nil,err end
        return true
    end
    return m:prepareInventoryScan(inventory_key,'summary',function(timing,why)
        if not timing then receive(nil,why);return end
        local revision,err=begin()
        if not revision then receive(nil,err) end
    end)
end

function reader.cancelInventory(m)
    if not m or type(m.cancelTask)~='function' then return false end
    return m:cancelTask(inventory_key)
end

-- One panel per client. Prepare on demand and keep the UI callback small.
-- A full result replaces the preview. Never add a patch to a full diff.
local panel='example.inventory.panel'
function reader.watchStock(m,receive)
    if not m or type(m.watchInventory)~='function' or type(m.prepareInventoryScan)~='function' then
        return nil,'unsupported_api'
    end
    if type(receive)~='function' then return nil,'invalid_callback' end
    return m:prepareInventoryScan(panel,'changes',function(timing,why)
        if not timing then receive{kind='stopped',reason=why};return end
        local ok,err=m:watchInventory(panel,{interval=300,budget=32,audit_every=4},receive)
        if not ok and err=='invalid_options' then
            -- Fall back to full observations if the host rejects local update options.
            ok,err=m:watchInventory(panel,{interval=600,budget=32},receive)
        end
        if not ok then receive{kind='stopped',reason=err} end
    end)
end

function reader.stopStock(m)
    if not m or type(m.unwatchInventory)~='function' or type(m.cancelTask)~='function' then return false end
    local pending=m:cancelTask(panel)
    return m:unwatchInventory(panel) or pending
end

function reader.cancel(m)
    if not m or type(m.cancelTask)~='function' then return false end
    return m:cancelTask(key)
end

-- DFHack caches the script environment, including when a command loads it
-- before reqscript(). Plain Lua loaders keep the returned table only.
if _ENV ~= _G and rawget(_ENV,'dfhack_flags') then
    for name,fn in pairs(reader) do _ENV[name]=fn end
end
return reader
