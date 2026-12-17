-- Offline schema and failure cases only. Real DF objects are never modified.
local items,types={}, {QUIVER=1,AMMO=2,WEAPON=3}
local unit={inventory={}}
local env=setmetatable({
    df={item_type=types,inv_item_role_type={Worn=1,Weapon=2},item={find=function(id) return items[id] end},
        item_ammost={is_instance=function(_,item) return item.kind==types.AMMO end},
        general_ref_contains_itemst={is_instance=function(_,ref) return ref.contains end}},
    dfhack={items={getHolderUnit=function(v) return v.holder end,getContainer=function(v) return v.parent end,
        getSubtypeDef=function() return {ranged_ammo='BOLT'} end}},
},{__index=_G})
local host=setmetatable({},{__index=env})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-items.lua','t',host))()
env.reqscript=function(path) assert(path=='internal/anvilweave/host-items');return host end
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-ammunition.lua','t',env))()
local function item(id,kind)
    local v={id=id,kind=kind,flags={},general_refs={},subtype={ranged_ammo='BOLT',ammo_class='BOLT'}}
    function v:getType() return self.kind end
    function v:getSubtype() return 1 end
    function v:getStackSize() return self.n end
    function v:getMaterial() return 0 end
    function v:getMaterialIndex() return 0 end
    function v:isMatchingAmmoItem(spec) return self.matches~=false and spec.item_subtype==1 end
    items[id]=v
    return v
end
local bow,bag,stack=item(0,3),item(1,1),item(2,2)
bag.holder=unit
local req={flags={whole=3,use_combat=true,use_training=true},amount=50,assigned={2},item_type=2,
    item_subtype=1,material_class=-1,mattype=-1,matindex=-1}
local ammo={ammunition={req}}
local kit={quiver=-1,uniform={}}
local function read() return env.read(unit,kit,ammo) end
local function summary()
    return env.summarize(ammo,{items={},units={},requests={}}).requests[1]
end
stack.n=25
assert(read()==nil)
kit.uniform={{{item_type=3,item_subtype=0,assigned={0}}}}
assert(read().state=='missing' and not read().quiver_assigned)
kit.quiver=1
assert(summary().assigned_rounds==25 and not read().quiver_worn)
unit.inventory={{item=bow,mode=2},{item=bag,mode=1}}
assert(read().state=='missing' and read().quiver_worn)
bag.general_refs={{contains=true,item_id=2}}
assert(read().state=='unknown' and read().carried_rounds==nil)
stack.parent=bag
local r,proof=read()
assert(r.state=='carried' and r.carried_rounds==25 and r.combat_rounds==25 and proof.stacks[1].count==25)
ammo.ammunition[2]=req
assert(read().combat_rounds==25)
ammo.ammunition[2]=nil
req.flags.use_combat=false
assert(read().combat_rounds==0 and read().carried_rounds==25 and not summary().combat)
req.flags.use_combat=true
stack.subtype.ammo_class='ARROW'
assert(read().combat_rounds==0)
stack.subtype.ammo_class='BOLT'
stack.matches=false
assert(read().combat_rounds==0 and summary().assigned_rounds==nil)
stack.matches=true
stack.n=19
assert(read().combat_rounds==19 and summary().assigned_rounds==19)
bag.general_refs[2]=bag.general_refs[1]
assert(read().state=='unknown')
bag.general_refs[2]=nil
bag.holder={}
assert(read().state=='unknown')
bag.holder=unit
items[2]=nil
assert(read().state=='unknown' and summary().assigned_rounds==nil)
assert(not pcall(env.summarize,ammo,{items={2},units={},requests={}}))
print('PASS ammo allocation vs worn kit, quantities, wrong weapon, flags, duplicate and broken refs')
