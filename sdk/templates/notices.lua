if action and action ~= 'send' and action ~= 'status' then qerror(usage) end

local text = m:t('census', {count=#m:cachedCitizenIds()})
if action == 'status' then
    m:log(text)
else
    m:notify(text, {category='census', key='population'})
end
