--@ module=true
-- Empty, session-local handles. Only private scalar identity data survives
-- a call. Neither native objects nor the handle itself are kept alive here.
local hosts=reqscript('internal/anvilweave/hosts')
local units=reqscript('internal/anvilweave/host-units')
local items=reqscript('internal/anvilweave/host-items')
local buildings=reqscript('internal/anvilweave/host-buildings')
local jobs=reqscript('internal/anvilweave/host-jobs')
local time=reqscript('internal/anvilweave/host-time')
local weak={__mode='k'}
local clients=setmetatable({},weak)
local opaque={__metatable='AW.ObjectRef',__newindex=function()
    error('AnvilWeave object references are read-only',2)
end}

local function unit_info(u)
    local x,y,z=hosts.unit_position(u)
    local job=units.current_job(u)
    return {id=u.id,histfig_id=units.figure_id(u),race=u.race,name=hosts.unit_name(u),
        active=hosts.is_active(u),alive=hosts.is_alive(u),job_id=job and job.id,
        tick=time.tick(),pos=x and {x=x,y=y,z=z}}
end

local kinds={
    unit={find=hosts.find_unit,key=function(u)
        return units.figure_id(u),units.birth_year(u),units.birth_time(u)
    end,describe=unit_info},
    item={find=function(id) return items.live(items.find(id)) end,
        key=items.kind,describe=function(obj)
            return reqscript('internal/anvilweave/stock').describe(obj)
        end},
    building={find=buildings.find,key=function(b)
        return buildings.kind(b),buildings.subtype(b),buildings.custom(b)
    end,describe=function(b)
        return reqscript('internal/anvilweave/buildings').describe(b)
    end},
    job={find=jobs.find,key=jobs.kind,describe=function(j)
        return reqscript('internal/anvilweave/jobs').describe(j)
    end},
}

-- A fresh lookup is essential even within one tick. A missing or replaced
-- object invalidates this handle permanently, even if its ID later returns.
local function inspect(spec,id,prior)
    local obj=spec.find(id)
    if not obj then return nil,'missing' end
    if obj.id~=id then return nil,'replaced' end
    local stamp=hosts.instance_stamp(obj)
    if not stamp then return nil,'unavailable' end
    local a,b,c=spec.key(obj)
    if prior then
        if stamp~=prior.stamp or a~=prior.a or b~=prior.b or c~=prior.c then return nil,'replaced' end
        return spec.describe(obj)
    end
    return {spec=spec,id=id,stamp=stamp,a=a,b=b,c=c}
end

function capture(client,kind,id)
    local spec=assert(kinds[kind],'expected unit, item, building or job')
    assert(type(id)=='number' and math.tointeger(id) and id>=0 and id<=2147483647,'invalid object ID')
    local ok,record,why=pcall(inspect,spec,math.tointeger(id))
    if not ok then return nil,'unavailable' end
    if not record then return nil,why end
    local refs=clients[client]
    if not refs then refs=setmetatable({},weak);clients[client]=refs end
    local token=setmetatable({},opaque)
    refs[token]=record
    return token
end

function resolve(client,token)
    local refs=clients[client]
    local record=refs and refs[token]
    if not record then return nil,'invalid_ref' end
    local ok,row,why=pcall(inspect,record.spec,record.id,record)
    if not ok then return nil,'unavailable' end
    if not row and (why=='missing' or why=='replaced') then refs[token]=nil end
    return row,why
end

function clear(client)
    clients[client]=nil
end
