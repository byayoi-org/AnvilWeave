-- Read-only item queries. Only item(), selectedItem() and items() return DF objects.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')

local function integer(n, low, high)
    return type(n) == 'number' and math.tointeger(n) and n >= low and n <= high
end

function item(target)
    if type(target) == 'userdata' then
        assert(host_items.is_item(target), 'expected a DF item')
        target = target.id
    elseif type(target) == 'table' then
        target = target.id
    end
    assert(integer(target, 0, 2147483647), 'invalid item ID')
    return host_items.live(host_items.find(math.tointeger(target)))
end

function selectedItem()
    return host_items.live(host_items.selected())
end

local function find_material(token)
    assert(type(token) == 'string' and token:find('%S'), 'expected a material token')
    return host_items.find_material(token)
end

local function decode(obj)
    -- Some items store a race and caste in place of a material pair.
    if obj and not host_items.caste_material(host_items.kind(obj)) then
        return host_items.decode(obj)
    end
end

function material(target)
    local info
    if type(target) == 'string' then
        info = find_material(target)
    else
        info = decode(item(target))
    end
    if not info then return nil end
    return {
        token=host_items.stable_token(info:getToken()), type=info.type, index=info.index,
        mode=info.mode, name=info:toString(),
    }
end

-- Material tokens are identical for a material pair. A rolling scan supplies
-- a cache that lasts one pass and contains strings only.
local function material_token(obj,tokens)
    if not tokens then
        local mat=decode(obj)
        return mat and host_items.stable_token(mat:getToken())
    end
    if host_items.caste_material(host_items.kind(obj)) then return end
    local mt,mi=host_items.material_type(obj),host_items.material_index(obj)
    if not tokens[mt] then tokens[mt]={} end
    local by_index=tokens[mt]
    if by_index[mi]==nil then
        local mat=host_items.decode(obj)
        by_index[mi]=mat and host_items.stable_token(mat:getToken()) or false
    end
    return by_index[mi] or nil
end

function describe(obj,tokens,prior)
    local x,y,z = host_items.position(obj)
    local container=host_items.optional_container(obj)
    local box=container and container.id
    local kind,token=df.item_type[host_items.kind(obj)],material_token(obj,tokens)
    local units,grade=host_items.quantity(obj),host_items.quality(obj)
    local wear,rotten=host_items.wear(obj),not not obj.flags.rotten
    -- Internal snapshots are immutable. The dispatcher copies both sides
    -- before delivering a change, so unchanged rows can survive many passes.
    if prior and prior.type==kind and prior.material==token and prior.stack==units
            and prior.quality==grade and prior.container_id==box and prior.wear==wear
            and prior.rotten==rotten then
        local p=prior.pos
        if (not p and not x) or (p and p.x==x and p.y==y and p.z==z) then return prior end
    end
    return {id=obj.id,type=kind,material=token,stack=units,quality=grade,
        pos=x and {x=x,y=y,z=z},container_id=box,wear=wear,rotten=rotten}
end

function itemInfo(target)
    local obj = item(target)
    if obj then return describe(obj) end
end

-- Resolve filters once. A long-running query must not keep material handles
-- or a reference to the caller's mutable filter between frames.
local function prepare(filter, allow_limit)
    if filter == nil then filter = {} end
    assert(type(filter) == 'table', 'expected an item filter')
    local kind, mat, minimum, maximum, rotten, limit
    for key, value in pairs(filter) do
        if key == 'type' then
            local token = type(value) == 'string' and value:upper()
            kind = token and df.item_type[token]
            assert(type(kind) == 'number' and kind >= 0 and df.item_type[kind] == token,
                'unknown item type: '..tostring(value))
        elseif key == 'material' then
            mat = assert(find_material(value), 'unknown material: '..tostring(value))
        elseif key == 'minQuality' then
            assert(integer(value, 0, 6), 'expected minQuality from 0 to 6')
            minimum = value
        elseif key == 'maxQuality' then
            assert(integer(value, 0, 6), 'expected maxQuality from 0 to 6')
            maximum = value
        elseif key == 'rotten' then
            assert(type(value)=='boolean','expected a boolean rotten flag')
            rotten=value
        elseif key == 'limit' and allow_limit then
            assert(integer(value, 1, 2147483647), 'expected a positive item limit')
            limit = value
        else
            error('unknown item filter: '..tostring(key))
        end
    end

    assert(not minimum or not maximum or minimum<=maximum,'invalid quality range')
    local mt, mi = mat and mat.type, mat and mat.index
    local function matches(obj)
        return (not kind or host_items.kind(obj)==kind) and host_items.live(obj)
            and (not minimum or host_items.quality(obj)>=minimum)
            and (not maximum or host_items.quality(obj)<=maximum)
            and (rotten==nil or rotten==(not not obj.flags.rotten))
            and (not mt or (not host_items.caste_material(host_items.kind(obj))
                and host_items.material_type(obj)==mt and host_items.material_index(obj)==mi))
    end
    return matches,limit,kind,mt,mi,minimum,maximum,rotten
end

function prepareCount(filter)
    local matches,_,kind,mt,mi,minimum,maximum,rotten = prepare(filter,false)
    local key = table.concat({'items',kind or '-',mt or '-',mi or '-',minimum and math.tointeger(minimum) or '-',
        maximum and math.tointeger(maximum) or '-',tostring(rotten)},'/')
    return key,matches
end

function countPrepared(matches)
    local units, objects = 0, 0
    for _, obj in ipairs(host_items.in_play()) do
        if matches(obj) then
            objects = objects + 1
            units = units + host_items.quantity(obj)
        end
    end
    return units, objects
end

function items(filter)
    local matches,limit = prepare(filter,true)
    local result = {}
    for _,obj in ipairs(host_items.in_play()) do
        if matches(obj) then
            result[#result+1] = obj
            if #result==limit then break end
        end
    end
    return result
end

function countItems(filter)
    local matches = prepare(filter,false)
    return countPrepared(matches)
end

-- Reacquire the DF vector on every slice. DF vectors are zero based, while
-- the plain Lua arrays used by the offline suites are one based.
function advanceCount(state, size)
    local list = host_items.in_play()
    local first = type(list)=='table' and list[0]==nil and 1 or 0
    local length = #list
    if state.offset and (state.length~=length or list[first+state.offset-1].id~=state.anchor
            or list[first+length-1].id~=state.last) then
        state.restarts = state.restarts+1
        if state.restarts>3 then error('Inventory changed repeatedly. Retry the count.',0) end
        state.offset = nil
    end
    if not state.offset then
        state.units,state.objects,state.offset,state.length = 0,0,0,length
        state.last = length>0 and list[first+length-1].id or nil
    end
    local stop = math.min(length,state.offset+size)
    for i=first+state.offset,first+stop-1 do
        local obj = list[i]
        if state.matches(obj) then
            state.units = state.units+host_items.quantity(obj)
            state.objects = state.objects+1
        end
    end
    if stop==length then return true end
    state.offset,state.anchor = stop,list[first+stop-1].id
    return false
end
