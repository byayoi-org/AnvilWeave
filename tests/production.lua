-- Run from the project root with Lua 5.3. No DF process required.
local loaded, modules, errors, enabled = false, {}, {}, {}
SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1, 2, 3, 4
local function foreign() end
local events = {
    onJobCompleted = {other=foreign}, onReactionComplete = {other=foreign},
    onReactionCompleting = {other=foreign},
    onItemCreated = {}, onBuildingCreatedDestroyed = {},
    eventType = {JOB_COMPLETED=3, ITEM_CREATED=6, BUILDING=7},
    enableEvent = function(kind, interval)
        assert(interval == (kind == 3 and 0 or 1))
        enabled[kind] = (enabled[kind] or 0) + 1
    end,
}
package.loaded['plugins.eventful'] = events
df = {
    job_type_class = {Manufacture=8},
    job_type = {
        ConstructBed=0, CustomReaction=1, StoreItemInStockpile=2,
        [0]='ConstructBed', [1]='CustomReaction', [2]='StoreItemInStockpile',
        attrs={[0]={type=8}, [1]={type=5}, [2]={type=4}},
    },
}
dfhack = {
    onStateChange = {},
    isMapLoaded = function() return loaded end,
    world = {isFortressMode = function() return true end},
    printerr = function(msg) errors[#errors+1] = msg end,
    job = {
        getHolder = function(job) return job.holder end,
        getWorker = function(job) return job.worker end,
    },
}
function reqscript(name)
    if not modules[name] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua', 't', env))()
        modules[name] = env
    end
    return modules[name]
end

local aw = reqscript('anvilweave')
assert(aw.INDUSTRY_API == 1)
loaded = true
local a, b = aw.mod('a', 1), aw.mod('b', 1)
local function rejects(fn, ...)
    assert(not pcall(fn, ...), 'expected invalid call to fail')
end
for _, bad in ipairs({
    false, {typo=1}, {job='StoreItemInStockpile'}, {job='Unknown'}, {job=0},
    {reaction=' '}, {worker_id=-1}, {worker_id='1'}, {building_id=0.5}, {building_id=2147483648},
}) do
    rejects(a.onProduction, a, 'bad', bad, foreign)
end
rejects(a.onProduction, a, 'bad', {})
rejects(a.onReaction, a, 'bad', '', foreign)
rejects(a.onReaction, a, 'bad', 'BREW', true)
assert(not next(enabled) and not events.onReactionComplete.anvilweave)

-- General job events and filtered production share one native listener.
local raw, jobs, matched = {}, {}, 0
a:on('job.completed', 'same', function(job) raw[#raw+1] = job end)
local finish = assert(events.onJobCompleted.anvilweave)
a:onProduction('same', function() error('replaced handler') end)
a:onProduction('same', function(e) e.job, e.worker_id = 'changed', -1 end)
b:onProduction('same', function(e) jobs[#jobs+1] = e end)
local filter = {job='ConstructBed', worker_id=4, building_id=0}
b:onProduction('bed', filter, function() matched = matched + 1 end)
filter.worker_id = 99
assert(enabled[3] == 1 and finish == events.onJobCompleted.anvilweave)
local job = {id=32, job_type=0, completion_timer=2, reaction_name='', worker={id=4}, holder={id=0}}
finish(job)
assert(#raw == 0 and #jobs == 0)
job.completion_timer = -1
finish(job)
assert(raw[1] == job and #jobs == 1 and matched == 1)
assert(jobs[1].job_id == 32 and jobs[1].job == 'ConstructBed' and jobs[1].reaction == nil)
job.worker.id = 5
finish(job)
job.worker.id, job.holder.id = 4, 1
finish(job)
assert(jobs[1].worker_id == 4 and jobs[1].building_id == 0 and matched == 1)
job.job_type, job.completion_timer = 2, 0
finish(job)
assert(#raw == 4 and #jobs == 3 and #errors == 0)

-- Detach raw first, then repeat in the opposite order.
assert(a:off('job.completed', 'same') and events.onJobCompleted.anvilweave == finish)
local brew = {job='CustomReaction', reaction='BREW'}
b:onProduction('brew', brew, function() matched = matched + 1 end)
job.job_type, job.reaction_name, job.worker, job.holder = 1, 'MILL', nil, nil
finish(job)
assert(matched == 1)
job.reaction_name = 'BREW'
finish(job)
assert(#jobs == 5 and #raw == 4 and matched == 2 and jobs[5].reaction == 'BREW')
assert(jobs[5].job == 'CustomReaction' and not jobs[5].building_id and not jobs[5].worker_id)
a:clear()
assert(events.onJobCompleted.anvilweave == finish)
b:clear()
assert(not events.onJobCompleted.anvilweave)
b:onProduction('same', foreign)
a:on('job.completed', 'same', function(j) raw[#raw+1] = j end)
assert(enabled[3] == 2 and b:off('production.completed', 'same'))
events.onJobCompleted.anvilweave(job)
assert(#raw == 5 and a:off('job.completed', 'same') and not events.onJobCompleted.anvilweave)

-- Both event names share a dispatch boundary. An old listener replaced by a
-- production callback is skipped. Its replacement starts with the next job.
local observed = 0
a:on('job.completed', 'swap', function() observed = -1 end)
b:onProduction('swap', function()
    b:off('production.completed', 'swap')
    a:on('job.completed', 'swap', function() observed = observed+1 end)
end)
events.onJobCompleted.anvilweave(job)
assert(observed==0, 'new raw listener observed the job that registered it')
events.onJobCompleted.anvilweave(job)
assert(observed==1 and a:off('job.completed','swap'))

-- Unrelated subscriptions must not allocate per-listener event copies.
local production = reqscript('internal/anvilweave/production')
local snapshot, copies = production.snapshot, 0
production.snapshot = function(value)
    copies = copies+1
    return snapshot(value)
end
for i=1,100 do
    a:onProduction('filter'..i, {reaction='OTHER_'..i}, function() error('unexpected match') end)
end
b:onProduction('selected', {reaction='BREW'}, foreign)
events.onJobCompleted.anvilweave(job)
assert(copies==1 and #errors==0)
a:clear()
b:clear()
production.snapshot = snapshot

-- Two products can belong to one job. Both arrays must be copied per listener.
local products, all = {}, 0
a:onReaction('same', 'BREW', function(e)
    e.input_ids[1], e.output_ids[2], e.reaction = -1, -2, 'changed'
end)
b:onReaction('same', 'BREW', function(e) products[#products+1] = e end)
b:on('reaction.product', 'all', function() all = all + 1 end)
local product = assert(events.onReactionComplete.anvilweave)
local before = assert(events.onReactionCompleting.anvilweave)
local worker = {id=6, job={current_job={id=10, holder={id=7}}}}
local inputs, outputs = {{id=19}}, {{id=20}, {id=21}}
product({code='MILL'}, {}, worker, inputs, {}, outputs)
assert(all == 1 and #products == 0 and #errors == 0)
a:onReaction('broken', 'BREW', function() error('intentional failure') end)
product({code='BREW'}, {}, worker, inputs, {}, outputs)
before({code='BREW'}, {}, worker, inputs, {}, outputs)
outputs[3] = {id=22}
product({code='BREW'}, {}, worker, inputs, {}, outputs)
-- A skipped product has no post-hook. The next pre-hook starts fresh.
before({code='BREW'}, {}, worker, inputs, {}, outputs)
before({code='BREW'}, {}, nil, {}, {}, {})
product({code='BREW'}, {}, nil, {}, {}, {})
assert(#errors == 1 and errors[1]:find('intentional failure') and not a:off('reaction.product', 'broken'))
assert(all == 4 and #products == 3)
local first, second, empty = products[1], products[2], products[3]
assert(first.worker_id == 6 and first.job_id == 10 and first.building_id == 7 and first.reaction == 'BREW')
assert(first.input_ids[1] == 19 and first.output_ids[1] == 20 and first.output_ids[2] == 21)
assert(first.job_id == second.job_id and #second.output_ids == 1 and second.output_ids[1] == 22)
assert(not empty.worker_id and not empty.job_id and not empty.building_id)
assert(#empty.input_ids == 0 and #empty.output_ids == 0 and #jobs == 5)

local item_id, building_id
a:on('item.created', 'id', function(id) item_id = id end)
b:on('building.changed', 'id', function(id) building_id = id end)
events.onItemCreated.anvilweave(9)
events.onBuildingCreatedDestroyed.anvilweave(0)
assert(item_id == 9 and building_id == 0 and enabled[6] == 1 and enabled[7] == 1)
a:onProduction('same', foreign)
b:on('job.completed', 'same', foreign)
loaded = false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not events.onItemCreated.anvilweave and not events.onBuildingCreatedDestroyed.anvilweave)
assert(not events.onJobCompleted.anvilweave and not events.onReactionComplete.anvilweave)
assert(not events.onReactionCompleting.anvilweave and events.onReactionCompleting.other == foreign)
assert(events.onJobCompleted.other == foreign and events.onReactionComplete.other == foreign)
loaded = true
rejects(a.onProduction, a, 'stale', foreign)
rejects(b.onReaction, b, 'stale', 'BREW', foreign)
assert(#errors == 1)
print('AnvilWeave production tests passed')
