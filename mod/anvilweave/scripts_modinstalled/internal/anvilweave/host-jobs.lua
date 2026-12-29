--@ module=true
function kind(j) return j.job_type end
function is_job(value) return df.job:is_instance(value) end
function worker(j) return dfhack.job.getWorker(j) end
function holder(j) return dfhack.job.getHolder(j) end

-- Writes require evidence from the entire list, not merely the first match.
-- Bound links (including empty ones), so a corrupt cycle cannot hang a grant.
function directive_supported(kind)
    local list=df.global.world.jobs
    return list and list.list~=nil and (kind=='order' or
        (kind=='priority' and list.postings~=nil and dfhack.job and type(dfhack.job.getWorker)=='function'))
end
function directive_target(kind,id)
    local list=df.global.world.jobs
    local link,n,found=list.list.next,0,nil
    while link do
        n=n+1
        if n>8192 then return nil,'scan_limit' end
        local j=link.item
        if j then
            if kind=='order' then
                if math.type(j.order_id)~='integer' then return nil,'identity_unknown' end
                if j.order_id==id then return nil,'order_busy' end
            elseif j.id==id then
                if found then return nil,'ambiguous_target' end
                found=j
            end
        end
        link=link.next
    end
    if kind=='order' then return true end
    if not found then return nil,'missing_target' end
    local i=found.posting_index
    local postings=list.postings
    if math.type(i)~='integer' or i<0 or i>=#postings then return nil,'job_unavailable' end
    local p=postings[i]
    if not p or p.idx~=i or p.flags.dead~=false or p.job~=found or worker(found) then
        return nil,'job_unavailable'
    end
    return found
end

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

-- Only report an exact linked-job count. The sentinel list may include
-- empty links. Missing or duplicate evidence is different from zero.
function order_job_count(id)
    local link,n,count,seen=df.global.world.jobs.list.next,0,0,{}
    while link do
        n=n+1
        if n>8192 then return nil end
        local j=link.item
        if j then
            local job_id,order_id=j.id,j.order_id
            if math.type(order_id)~='integer' or math.type(job_id)~='integer'
                or job_id<0 or job_id>2147483647 or seen[job_id] then return nil end
            seen[job_id]=true
            if order_id==id then count=count+1 end
        end
        link=link.next
    end
    return count
end
