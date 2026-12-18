--@ module=true
-- Raw lookup is also used for destruction and last-stack observations.
-- Public lookups use live() and never return a removed item.
function find(id) return df.item.find(id) end
function is_item(value) return df.item:is_instance(value) end
function selected() return dfhack.gui.getSelectedItem(true) end
function in_play() return df.global.world.items.other.IN_PLAY end
function live(obj)
    local flags=obj and obj.flags
    if flags and not flags.removed and not flags.garbage_collect then return obj end
    return nil
end
function discarded(obj) return obj.flags.garbage_collect end
function position(obj) return dfhack.items.getPosition(obj) end
function container(obj) return dfhack.items.getContainer(obj) end
function optional_container(obj)
    local getter=dfhack.items.getContainer
    if getter then return getter(obj) end
end
function holder(obj) return dfhack.items.getHolderUnit(obj) end
function kind(obj) return obj:getType() end
function subtype(obj) return obj:getSubtype() end
function quantity(obj) return obj:getStackSize() end
function quality(obj) return obj.flags.artifact and 6 or obj:getQuality() end
function wear(obj) return obj.getWear and obj:getWear() end
function material_type(obj) return obj:getActualMaterial() end
function material_index(obj) return obj:getActualMaterialIndex() end
function caste_material(kind) return dfhack.items.isCasteMaterial(kind) end
-- DFHack 53.18 emits *_MAT. Keep API 1 snapshots and previously recorded
-- material identities independent of the host's preferred spelling.
local legacy={PLANT_MAT='PLANT', CREATURE_MAT='CREATURE'}
local modern={PLANT='PLANT_MAT', CREATURE='CREATURE_MAT'}
local function alternate(token, prefixes)
    if type(token)~='string' then return end
    local kind,rest=token:match('^([^:]+)(:[^:]+:[^:]+)$')
    if prefixes[kind] then return prefixes[kind]..rest end
end
function stable_token(token)
    return alternate(token,legacy) or token
end
function find_material(token)
    local mat=dfhack.matinfo.find(token)
    if mat then return mat end
    local alias=alternate(token,legacy) or alternate(token,modern)
    if alias then return dfhack.matinfo.find(alias) end
    return mat
end
function decode(...) return dfhack.matinfo.decode(...) end
function material_token(t,i) return stable_token(dfhack.matinfo.getToken(t,i)) end
function subtype_count(kind) return dfhack.items.getSubtypeCount(kind) end
function subtype_def(kind,i) return dfhack.items.getSubtypeDef(kind,i) end

-- The delivery adapter owns validation and postconditions. Keep
-- the actual native calls here, together with all other item API access.
function cargo_items(kind) return df.global.world.items.other[kind] end
function cargo_subtype(obj,kind)
    -- Only bars have a subtype field. For stone, wood and rough gems the
    -- native accessor is the only supported way to check the absence of one.
    if kind=='BAR' then return obj.subtype end
    return subtype(obj)
end
function owner(obj) return dfhack.items.getOwner(obj) end
function export_allowed(obj) return dfhack.items.checkMandates(obj) end
function can_trade(obj) return dfhack.items.canTrade(obj) end
function next_id() return df.global.item_next_id end
function create_cargo(creator,kind,t,i)
    return dfhack.items.createItem(creator,df.item_type[kind],-1,t,i)
end
function move_to_ground(obj,pos) return dfhack.items.moveToGround(obj,pos) end
function remove(obj) return dfhack.items.remove(obj) end
