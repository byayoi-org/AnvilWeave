--@ module=true
function kind(j) return j.job_type end
function is_job(value) return df.job:is_instance(value) end
function worker(j) return dfhack.job.getWorker(j) end
function holder(j) return dfhack.job.getHolder(j) end

-- The linked list includes a sentinel and can contain empty links.
-- Never carry this iterator across a callback or a map change.
function each()
    local link=df.global.world.jobs.list.next
    return function()
        while link do
            local job=link.item
            link=link.next
            if job then return job end
        end
    end
end

-- Explicit live check. A cached job snapshot may have ended this tick.
function find(id)
    for job in each() do
        if job.id==id then return job end
    end
end
