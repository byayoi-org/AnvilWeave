--@ module=true
-- Access the current unit's records afresh. No soul, attribute or job is cached.
function selected() return dfhack.gui.getSelectedUnit(true) end
function is_unit(value) return df.unit:is_instance(value) end
function figure(id) return df.historical_figure.find(id) end
function figure_id(u) return u.hist_figure_id end
function birth_year(u) return u.birth_year end
function birth_time(u) return u.birth_time end
function current_job(u)
    local jobs=u and u.job
    return jobs and jobs.current_job
end
function assigned(u,job)
    local current=current_job(u)
    return current and current.id==job.id
end
function soul(u)
    local status=u and u.status
    return status and status.current_soul
end
function attribute(u,key)
    local index=df.physical_attribute_type[key]
    if index then return u.body.physical_attrs[index] end
    local current=soul(u)
    if current then return current.mental_attrs[df.mental_attribute_type[key]] end
end
