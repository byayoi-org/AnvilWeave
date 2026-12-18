-- Paused disposable portable copy only. Run with ('test-copy','read') for
-- lookups, or ('test-copy','roundtrip',absolute_portable_root) to also create
-- and remove one NEW object per material. Always leave without saving.
local guard,mode,expected=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and (mode=='read' or mode=='roundtrip'))
assert(dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath():gsub('\\','/')
assert(save==root..'/save/QA_A' or save==root..'/save/QA_B')
local function internal(name) return reqscript('internal/anvilweave/'..name) end
local cargo,delivery=internal('cargo'),internal('host-delivery')
local stock,items=internal('stock'),internal('host-items')
assert(delivery.supported() and delivery.identity())
local profiles=assert(cargo.catalog())
assert(#profiles==30)
local function check_alias(token,alias)
    local a,b=assert(stock.material(token)),assert(stock.material(alias))
    assert(a.token==token and b.token==token and a.type==b.type and a.index==b.index)
    assert(items.material_token(a.type,a.index)==token)
    assert(stock.prepareCount{material=token}==stock.prepareCount{material=alias})
end
check_alias('CREATURE:COW:LEATHER','CREATURE_MAT:COW:LEATHER')
for _,p in ipairs(profiles) do
    local token=p.material
    assert(p.recognize and p.send and p.receive and delivery.material(token),token)
    check_alias(token,(token:gsub('^PLANT:', 'PLANT_MAT:')))
    local body='2;'..p.type..'/'..token..'/1/1/'..p.dimensionPerObject..'/0/0'
    assert(assert(cargo.parse(body)).body==body)
    if p.type=='WOOD' then
        assert(not cargo.parse((body:gsub('PLANT:', 'PLANT_MAT:'))))
    end
end
print('PASS '..#profiles..' material definitions, API 1 aliases and canonical manifests')
if mode=='read' then return end
assert(expected==root and dfhack.gui.matchFocusString('dwarfmode/Default'))
local pos
for _,unit in ipairs(dfhack.units.getCitizens()) do
    local tile={x=unit.pos.x,y=unit.pos.y,z=unit.pos.z}
    if delivery.destination(tile) then pos=tile;break end
end
assert(pos,'No eligible floor under a citizen')
for _,p in ipairs(profiles) do
    local token=p.material
    local before=items.next_id()
    local id,why=delivery.create(pos,token)
    assert(id and id==before and items.next_id()==before+1,token..' '..tostring(why))
    local row=assert(delivery.inspect(id,false,token))
    local obj=assert(stock.itemInfo(id))
    assert(obj.material==token and obj.type==p.type and obj.stack==1)
    assert(row.fingerprint:find('/'..token..'/',1,true))
    assert(delivery.inspect_many(token,{id},false)[1].eligible)
    assert(not delivery.remove(id,false,'UNKNOWN') and delivery.inspect(id,false,token))
    assert(delivery.remove(id,false,token))
    assert(delivery.absent(id) and not stock.itemInfo(id) and not delivery.remove(id,false,token))
end
print('PASS '..#profiles..' physical create / inspect / remove cycles, wrong material and duplicate removal rejected')
