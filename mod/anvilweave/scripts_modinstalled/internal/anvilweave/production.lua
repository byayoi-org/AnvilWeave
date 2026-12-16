-- Detached event data for finished manufacturing jobs and RAW reaction products.
--@ module=true
local host_jobs=reqscript('internal/anvilweave/host-jobs')
local host_units=reqscript('internal/anvilweave/host-units')

local function holder_id(job)
    local building = job and host_jobs.holder(job)
    return building and building.id
end

function completed(job)
    if job.completion_timer > 0 then return end
    local kind = job.job_type
    local attrs = df.job_type.attrs[kind]
    if kind ~= df.job_type.CustomReaction and
            (not attrs or attrs.type ~= df.job_type_class.Manufacture) then return end
    local worker = host_jobs.worker(job)
    return {
        job_id=job.id, job=df.job_type[kind], building_id=holder_id(job),
        worker_id=worker and worker.id,
        reaction=job.reaction_name ~= '' and job.reaction_name or nil,
    }
end

local function ids(items, skip)
    local result = {}
    if items then
        local remaining = skip or 0
        for _, item in ipairs(items) do
            if remaining > 0 then
                remaining = remaining - 1
            else
                result[#result+1] = item.id
            end
        end
    end
    return result
end

-- Eventful invokes this once per product, not once per job. The current job
-- may already be absent. Never retain the native vectors or item pointers.
function product(previous_count, reaction, _, worker, inputs, _, outputs)
    local job = host_units.current_job(worker)
    return {
        reaction=reaction.code, worker_id=worker and worker.id,
        job_id=job and job.id, building_id=holder_id(job),
        input_ids=ids(inputs), output_ids=ids(outputs, previous_count),
    }
end

function snapshot(event)
    local result = {}
    for key, value in pairs(event) do
        if type(value) == 'table' then
            local list = {}
            for i, id in ipairs(value) do list[i] = id end
            result[key] = list
        else
            result[key] = value
        end
    end
    return result
end

-- Capture only validated scalars. No caller code runs while matching the
-- shared event, before a private snapshot has been made.
function filter(spec)
    assert(type(spec)=='table', 'expected a production filter')
    local conditions = {}
    for key, value in pairs(spec) do
        if key == 'job' then
            local kind = type(value)=='string' and df.job_type[value]
            assert(type(kind)=='number' and kind>=0 and df.job_type[kind]==value
                and (kind==df.job_type.CustomReaction or df.job_type.attrs[kind].type==df.job_type_class.Manufacture),
                'unknown production job: '..tostring(value))
        elseif key == 'reaction' then
            assert(type(value)=='string' and value:find('%S'), 'expected a reaction code')
        elseif key == 'building_id' or key == 'worker_id' then
            assert(math.type(value)=='integer' and value>=0 and value<=2147483647, 'invalid '..key)
        else
            error('unknown production filter: '..tostring(key))
        end
        conditions[key] = value
    end
    if not next(conditions) then return nil end
    return function(info)
        return (not conditions.reaction or conditions.reaction==info.reaction)
            and (not conditions.job or conditions.job==info.job)
            and (not conditions.building_id or conditions.building_id==info.building_id)
            and (not conditions.worker_id or conditions.worker_id==info.worker_id)
    end
end
