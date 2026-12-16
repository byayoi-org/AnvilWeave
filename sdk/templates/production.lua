if action == 'start' then
    m:onProduction('count', function()
        m:set('total', m:get('total', 0) + 1)
    end)
elseif action == 'stop' then
    m:off('production.completed', 'count')
elseif action and action ~= 'status' then
    qerror(usage)
end

local tracking = m:isListening('production.completed', 'count')
m:log(('Production jobs: %d (%s)'):format(m:get('total', 0), tracking and 'on' or 'off'))
