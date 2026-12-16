-- From the project root: lua tests/stock.lua (Lua 5.3).
local stock = setmetatable({}, {__index=_G})
function stock.reqscript(key)
    assert(key=='internal/anvilweave/host-items')
    local module=setmetatable({},{__index=stock})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',module))()
    return module
end
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/stock.lua', 't', stock))()

local function stone(index, name)
    return {
        type=0, index=index, mode='inorganic', material={},
        getToken=function() return 'INORGANIC:'..name:upper() end,
        toString=function() return name end,
    }
end
local granite, marble = stone(0, 'granite'), stone(1, 'marble')
local materials = {[granite:getToken()]=granite, [marble:getToken()]=marble}
local list, by_id, selected = {}, {}
local function add(kind, mat, stack, quality, flags)
    local obj = {
        id=#list, flags=flags or {}, mat=mat,
        getType=function() return kind end,
        getStackSize=function() return stack end,
        getQuality=function() return quality end,
        getActualMaterial=function() return mat.type end,
        getActualMaterialIndex=function() return mat.index end,
    }
    list[#list+1], by_id[obj.id] = obj, obj
    return obj
end
local blocks = add(0, granite, 4, 2)
blocks.pos = {x=0, y=6, z=8}
local held = add(0, granite, 3, 1, {forbid=true, in_inventory=true})
add(0, marble, 2, 3)
local art = add(1, granite, 1, 5, {artifact=true})
local fish = add(2, granite, 1, 0) -- Same pair, but denotes a race and caste.
local removed = add(0, granite, 99, 4, {removed=true})
local garbage = add(0, granite, 99, 4, {garbage_collect=true})
stock.df = {
    global={world={items={other={IN_PLAY=list}}}},
    item={find=function(id) return by_id[id] end},
    item_type={[0]='BLOCKS', BLOCKS=0, [1]='FIGURINE', FIGURINE=1, [2]='FISH', FISH=2,
               [-1]='NONE', NONE=-1, ALIAS=0},
}
stock.dfhack = {
    gui={getSelectedItem=function(quiet) assert(quiet); return selected end},
    matinfo={
        find=function(token) return materials[token] end,
        decode=function(obj) assert(obj ~= fish); return obj.mat end,
    },
    items={
        isCasteMaterial=function(kind) return kind == 2 end,
        getPosition=function(obj)
            if obj.pos then return obj.pos.x, obj.pos.y, obj.pos.z end
        end,
    },
}

assert(stock.item(0) == blocks and stock.selectedItem() == nil)
selected = held
assert(stock.selectedItem() == held)
selected = removed
assert(stock.selectedItem() == nil)
for _, id in ipairs({removed.id, garbage.id, 999}) do
    assert(stock.item(id) == nil and stock.itemInfo(id) == nil and stock.material(id) == nil)
end
local token = granite:getToken()
local info = stock.itemInfo(blocks)
assert(info.type == 'BLOCKS' and info.id == 0 and info.material == token)
assert(info.stack == 4 and info.quality == 2 and info.pos.x == 0 and info.pos.z == 8)
info.pos.y = 99
assert(stock.itemInfo(info).pos.y == 6 and stock.itemInfo(held.id).pos == nil)
assert(stock.itemInfo(art).quality == 6 and stock.itemInfo(fish).material == nil)
for _, target in ipairs({token, blocks, blocks.id}) do
    local mat = stock.material(target)
    assert(mat.token == token and mat.type == 0 and mat.index == 0 and mat.mode == 'inorganic')
    assert(mat.name == 'granite' and not mat.material)
    mat.index = 99
end
assert(granite.index == 0 and stock.material('UNKNOWN') == nil and stock.material(fish) == nil)

local function count(filter, units, objects)
    local total, matches = stock.countItems(filter)
    assert(total == units and matches == objects and #stock.items(filter) == objects)
end
count(nil, 11, 5)
count({type='blocks'}, 9, 3)
count({material=token}, 8, 3)
count({material=token, type='BLOCKS', minQuality=2}, 4, 1)
count({minQuality=6}, 1, 1)
count({material=marble:getToken(), minQuality=4}, 0, 0)
local limited = stock.items{type='BLOCKS', limit=2}
assert(#limited == 2 and limited[1] == blocks and limited[2] == held)

for _, bad in ipairs({-1, 1.1, '0', 2147483648, math.huge, false, {}}) do
    assert(not pcall(stock.item, bad))
end
for _, bad in ipairs({false, {typo=1}, {type=0}, {type='NONE'}, {type='ALIAS'}, {type='BAD'},
        {material=false}, {material=' '}, {material='UNKNOWN'}, {minQuality=-1}, {minQuality=7},
        {minQuality=1.5}, {limit=0}, {limit=false}, {limit=1.5}}) do
    assert(not pcall(stock.items, bad))
end
assert(not pcall(stock.countItems, {limit=1}))
print('AnvilWeave stock tests passed')
