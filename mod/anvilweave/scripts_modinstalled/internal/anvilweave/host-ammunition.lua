--@ module=true
-- Physical carriage, assigned stock and combat suitability are independent.
-- Accept only plain local evidence outside the DFHack adapter.
local items=reqscript('internal/anvilweave/host-items')
local function number(n)
    assert(math.type(n)=='integer' and n>=0)
    return n
end
local function bool(v)
    assert(type(v)=='boolean')
    return v
end
local function rounds(item)
    assert(items.live(item) and df.item_ammost:is_instance(item))
    local n=number(items.quantity(item))
    assert(n>0)
    return n
end
local function matches(item,req)
    return bool(item:isMatchingAmmoItem(req))
end

-- Assigned arrows may still be in bins. Preserve IDs, flags, stack sizes and
-- immediate container for revalidation, never transfer their counts to a unit.
function summarize(ammo,proof)
    assert(#proof.items==#proof.units)
    local out={requests={},paired_stacks=#proof.items}
    local seen={}
    for i,item in ipairs(proof.items) do
        number(proof.units[i])
        assert(not seen[number(item)])
        seen[item]=true
    end
    for _,req in ipairs(ammo.ammunition) do
        local row={combat=bool(req.flags.use_combat),training=bool(req.flags.use_training),
            amount=number(req.amount),assigned_stacks=#req.assigned}
        local spec={req.item_type,req.item_subtype,req.amount,req.material_class,req.mattype,req.matindex,
            req.flags.whole,{}}
        local total,complete,unique=0,true,{}
        for _,n in ipairs(req.assigned) do
            local entry={id=n}
            spec[8][#spec[8]+1]=entry
            local ok=pcall(function()
                assert(not unique[number(n)])
                unique[n]=true
                local item=items.find(n)
                assert(item and item.id==n)
                entry.quantity=rounds(item)
                local parent=items.container(item)
                entry.container=parent and number(parent.id) or nil
                assert(matches(item,req))
                total=total+entry.quantity
            end)
            if not ok then complete=false end
        end
        if complete and #spec[8]==#req.assigned then row.assigned_rounds=total end
        proof.requests[#proof.requests+1]=spec
        out.requests[#out.requests+1]=row
    end
    assert(#out.requests==#ammo.ammunition)
    return out
end

local function weapon(def)
    local class=def.ranged_ammo
    assert(type(class)=='string')
    if class~='' then return class end
end

-- Traverse every contains-item reference. getContainedItems() alone can skip
-- a dangling reference, which would make an unreadable quiver look empty.
local function contents(quiver,ammo,weapons,proof)
    local seen,total,combat={},0,0
    for _,ref in ipairs(quiver.general_refs) do
        if df.general_ref_contains_itemst:is_instance(ref) then
            local k=number(ref.item_id)
            assert(not seen[k])
            seen[k]=true
            local item=items.find(k)
            assert(item and item.id==k and items.container(item)==quiver)
            local n=rounds(item)
            local class=item.subtype.ammo_class
            assert(type(class)=='string' and class~='')
            local entry={id=k,count=n,subtype=items.subtype(item),material=item:getMaterial(),
                index=item:getMaterialIndex(),class=class,combat=false}
            proof.stacks[#proof.stacks+1]=entry
            total=total+n
            if weapons[class] then
                for _,req in ipairs(ammo.ammunition) do
                    if req.flags.use_combat and matches(item,req) then
                        combat=combat+n
                        entry.combat=true
                        break
                    end
                end
            end
        end
    end
    return total,combat
end

-- kit is the real position's equipment record. nil is useful only in isolated
-- diagnostics of a citizen's physical inventory, never for squad eligibility.
local function inspect(u,kit,ammo,proof)
    local assigned=kit and kit.quiver or -1
    assert(math.type(assigned)=='integer' and assigned>=-1)
    local ranged=assigned>=0
    if kit then
        for _,group in ipairs(kit.uniform) do
            for _,spec in ipairs(group) do
                if spec.item_type==df.item_type.WEAPON and spec.item_subtype>=0 then
                    if weapon(items.subtype_def(spec.item_type,spec.item_subtype)) then ranged=true end
                end
                if spec.item_type==df.item_type.WEAPON then
                    for _,id in ipairs(spec.assigned) do
                        local w=items.find(number(id))
                        assert(items.live(w) and w.id==id and items.kind(w)==df.item_type.WEAPON)
                        if weapon(w.subtype) then ranged=true end
                    end
                end
            end
        end
    end
    local worn,weapons=nil,{}
    local role=df.inv_item_role_type
    for _,v in ipairs(u.inventory) do
        local item=assert(v.item)
        local kind=items.kind(item)
        if kind==df.item_type.QUIVER and v.mode==role.Worn then
            assert(not worn and items.live(item) and items.holder(item)==u)
            worn=item
        elseif kind==df.item_type.WEAPON and v.mode==role.Weapon then
            local class=weapon(item.subtype)
            if class then
                ranged=true
                weapons[class]=true
            end
        end
    end
    if not ranged and not worn then return end
    local result={quiver_assigned=assigned>=0,quiver_worn=worn~=nil,state='missing',
        carried_rounds=0,combat_rounds=0}
    proof.stacks={}
    if worn then
        proof.worn=number(worn.id)
        result.carried_rounds,result.combat_rounds=contents(worn,ammo,weapons,proof)
        if result.carried_rounds>0 then result.state='carried' end
    end
    -- Wearing the wrong container cannot satisfy the assigned quiver.
    if assigned>=0 and worn and assigned~=worn.id then proof.mismatch=true end
    return result
end
function read(u,kit,ammo)
    local proof={}
    local ok,result=pcall(inspect,u,kit,ammo,proof)
    if not ok then return {state='unknown'},proof end
    return result,proof
end
