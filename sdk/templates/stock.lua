if action and action ~= 'status' then qerror(usage) end
local servings, stacks = m:cachedCountItems{type='DRINK'}
m:log(('Drinks: %d servings in %d stacks.'):format(servings, stacks))
