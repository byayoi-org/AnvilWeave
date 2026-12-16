if action == 'off' then
    for _, key in ipairs{'target','stock','state'} do m:removeControl(key) end
    m:removeButton('refresh')
    return
end
if action and action ~= 'status' and action ~= 'open' then qerror(usage) end

---@param client AW.Client
local function refresh(client)
    local count = client:cachedCountItems{type='DRINK'}
    local goal = client:controlValue('target')
    assert(type(goal) == 'number', 'Expected a numeric drink target')
    client:progress('stock', 'Stock progress', math.min(count, goal), goal)
    client:status('state', 'Drinks', ('%d / %d servings'):format(count, goal),
        count >= goal and 'ok' or 'warning')
end

m:slider('target', 'Drink target', 1, 500, {default=50, integer=true, changed=refresh})
m:button('refresh', 'Refresh stock', refresh, 'Count drinks again.', 'General')
refresh(m)
if action == 'status' then
    m:log('Drink target: '..m:controlValue('target'))
else
    local opened = m:showPanel()
    if not opened then m:log('Open anvilweave ui panels @@ID@@') end
end
