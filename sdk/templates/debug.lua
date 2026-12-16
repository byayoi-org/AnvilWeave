local function sample()
    local count = #m:cachedCitizenIds()
    m:watch('citizens', count)
    m:logAt('info', ('Citizens: %d'):format(count))
end

if action == 'stop' then
    m:cancel('sample')
    m:unwatch('citizens')
    return
elseif action == 'start' then
    m:every('sample', 1, 'days', sample)
elseif action and action ~= 'status' then
    qerror(usage)
end
sample()
