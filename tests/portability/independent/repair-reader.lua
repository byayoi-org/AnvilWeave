-- Optional helper for an existing mod. Reads only public AW interfaces.
--@ module=true
local aw=reqscript('anvilweave')

function inspect(candidates)
    if aw.REPAIR_API==1 then
        local report,code,id=aw.repairAdvice(candidates)
        if not report then return nil,code,id end
        return {mode='advice',blocked=report.blocked,items=report.items,truncated=report.truncated}
    end
    -- Keep the existing status display available on older API 1 releases.
    local blocked=0
    for _,row in ipairs(aw.diagnose()) do
        if not row.ok then blocked=blocked+1 end
    end
    return {mode='basic',blocked=blocked,items={}}
end

-- Pass one candidate per ID to keep this fallback compatible with REPAIR_API.
function compare(candidates)
    if aw.REPAIR_PLANS_API==1 then
        local report,code,id=aw.repairPlans(candidates)
        if not report then return nil,code,id end
        return {mode='plans',blocked=report.blocked,plans=report.plans,truncated=report.truncated}
    end
    return inspect(candidates)
end
