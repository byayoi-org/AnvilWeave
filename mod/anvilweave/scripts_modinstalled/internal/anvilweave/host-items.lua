--@ module=true
-- Raw lookup is also used for destruction and last-stack observations.
-- Public lookups use live() and never return a removed item.
function find(id) return df.item.find(id) end
function is_item(value) return df.item:is_instance(value) end
function selected() return dfhack.gui.getSelectedItem(true) end
function in_play() return df.global.world.items.other.IN_PLAY end
local function get_live_flags(obj)
    local flags=obj and obj.flags
    if flags and not flags.removed and not flags.garbage_collect then return flags end
end
live_flags=get_live_flags
function live(obj)
    if get_live_flags(obj) then return obj end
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

-- Keep numeric lookups inside this call. A global find() alone would also
-- accept a stack that has left IN_PLAY since the inventory was observed.
local function first_index(v) return type(v)=='table' and v[0]==nil and 1 or 0 end
function in_play_at(i,vector)
    local list=vector or in_play()
    if i>=1 and i<=#list then return list[first_index(list)+i-1] end
end
-- The caller has already checked the page's bounds against #vector.
-- Return the offset once per synchronous slice, even for 0-based tables.
function in_play_base(vector) return first_index(vector)-1 end
function in_play_find(id,vector)
    local list=vector or in_play()
    local first=first_index(list)
    local lo,hi=first,first+#list-1
    while lo<=hi do
        local mid=(lo+hi)//2
        local obj=list[mid]
        local key=obj.id
        if key<id then lo=mid+1
        elseif key>id then hi=mid-1
        else
            if (mid>first and list[mid-1].id>=id) or
                (mid<first+#list-1 and list[mid+1].id<=id) then return end
            return obj
        end
    end
end
function food_storage(obj) return obj:isFoodStorage() end
function item_flags(obj,flags) return flags or obj.flags,obj.flags2 end
function item_pos(obj) return obj.pos end
function reference_lists(obj) return obj.general_refs,obj.specific_refs end
function general_link(ref)
    local name=df.general_ref_type[ref:getType()]
    if name=='CONTAINED_IN_ITEM' or name=='CONTAINS_ITEM' then return name,ref.item_id end
    return name
end
function specific_link(ref) return df.specific_ref_type[ref.type] end
function simulation_material(obj)
    local mat=decode(obj)
    if mat and mat.type==material_type(obj) and mat.index==material_index(obj) then
        local token=stable_token(mat:getToken())
        if type(token)=='string' and #token<=256 and token:find('%S') and token~='NONE' then return token end
    end
end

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

-- Read-only inventory evidence. Holding a weapon does not prove that it
-- belongs to the wearer's squad. Require a matching slot and assignment.
function type_name(obj)
    local t=kind(obj)
    return df.item_type[t],t
end
-- A DFHack bitfield's complete word uniquely represents its named flags.
-- This is only a same-page cache key, never a hard-coded version mask.
-- Plain tables and hosts without a readable word use individual flag reads.
function flag_word(flags)
    local word=flags.whole
    if math.type(word)=='integer' then return word end
end
function building_material(obj) return obj:isBuildMat() end
function job_link(ref)
    local job=ref.data.job
    if job then return job.id,df.job_type[job.job_type] end
end
function wearing(unit,obj)
    local list=unit.inventory
    if #list>256 then return end
    for _,entry in ipairs(list) do
        if entry.item==obj then
            local role=df.inv_item_role_type
            local mode=entry.mode
            local equipped=mode==role.Worn or mode==role.Weapon or mode==role.Strapped or mode==role.Flask
            return role[mode],mode==role.Hauled,equipped
        end
    end
end
local military_units
function military_equipment(unit,key)
    local soldier=unit.military
    local sid,slot=soldier.squad_id,soldier.squad_position
    if sid==-1 then return false end
    local squad=df.squad.find(sid)
    if not squad or slot<0 or slot>=#squad.positions then return end
    local p=squad.positions[slot]
    military_units=military_units or reqscript('internal/anvilweave/host-units')
    if p.occupant<0 or p.occupant~=military_units.figure_id(unit) then return end
    local kit=p.equipment
    if kit.flask==key or kit.quiver==key or kit.backpack==key then return true end
    if #kit.assigned_items>256 then return end
    for _,id in ipairs(kit.assigned_items) do if id==key then return true end end
    -- Unlisted equipment can be manually worn. Absence from the slot's
    -- assigned list is insufficient evidence for a negative attribution.
end
