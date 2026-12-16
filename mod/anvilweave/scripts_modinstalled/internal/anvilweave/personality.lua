-- Read-only, on-demand views of the current soul. No DF objects in the cache.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local stats=reqscript('internal/anvilweave/stats')
local kinds={LikeMaterial='material',LikeFood='food',LikeItem='item',LikeCreature='creature',
    HateCreature='creature',LikePlant='plant',LikeTree='tree',LikeColor='color',LikeShape='shape',
    LikePoeticForm='poetry',LikeMusicalForm='music',LikeDanceForm='dance'}
local valid_kinds={drink=true}
for _,kind in pairs(kinds) do valid_kinds[kind]=true end
local arts={poetry={'poetic_form','poetic_form_id'},music={'musical_form','musical_form_id'},
    dance={'dance_form','dance_form_id'}}
local function valid_id(id)
    return type(id)=='number' and math.tointeger(id) and id>=0 and id<=2147483647
end
local function enum(t,n)
    if valid_id(n) and type(t[n])=='string' and t[t[n]]==n then return t[n] end
end
local function at(vector,id)
    if valid_id(id) and id<#vector then return vector[id] end
end
local function copy(row)
    local out={}
    for k,v in pairs(row) do out[k]=v end
    return out
end
local function material(row,p)
    local t,i=p.mattype,p.matindex
    row.mattype,row.matindex,row.mat_state=t,i,p.mat_state
    row.item_type_id,row.item_subtype=p.item_type,p.item_subtype
    if row.kind=='food' then
        row.item_type=enum(df.item_type,p.item_type)
        if not row.item_type then return end
        if row.item_type=='DRINK' then row.kind='drink' end
        -- Fish and eggs store the species in mattype, not a material pair.
        if row.item_type=='FISH' or row.item_type=='FISH_RAW' or row.item_type=='EGG' then
            local creature=at(df.global.world.raws.creatures.all,t)
            if creature then
                row.token=row.item_type..':'..creature.creature_id
                row.label=creature.name[0]..(row.item_type=='EGG' and ' egg' or '')
            end
            return
        end
    end
    if not valid_id(t) or i< -1 then return end
    local info=host_items.decode(t,i)
    if not info or info.type~=t or info.index~=i or not info.material then return end
    local token=host_items.material_token(t,i)
    if not token or token:match('^INVALID:') then return end
    row.token=token
    local m=info.material
    local state=row.kind=='drink' and df.matter_state.Liquid or df.matter_state.Solid
    local label=m.state_name[state]
    if label and label~='' then
        local prefix=m.prefix or ''
        row.label=prefix..((prefix=='' or prefix:sub(-1)==' ') and '' or ' ')..label
    end
end

local function resolve(row,p)
    local kind=row.kind
    if kind=='material' or kind=='food' then return material(row,p) end
    local raws=df.global.world.raws
    if kind=='item' then
        row.item_type_id,row.item_subtype=p.item_type,p.item_subtype
        local token=enum(df.item_type,p.item_type)
        if not token or p.item_subtype< -1 then return end
        row.item_type=token
        if p.item_subtype==-1 then row.token=token;return end
        if p.item_subtype>=host_items.subtype_count(p.item_type) then return end
        local def=host_items.subtype_def(p.item_type,p.item_subtype)
        if def and def.id and def.id~='' then row.token,row.label=token..':'..def.id,def.name end
    elseif kind=='creature' then
        local c=at(raws.creatures.all,p.creature_id)
        if c then row.token,row.label=c.creature_id,c.name[0] end
    elseif kind=='plant' or kind=='tree' then
        local plant=at(raws.plants.all,p.plant_id)
        if plant then row.token,row.label=plant.id,plant.name end
    elseif kind=='color' or kind=='shape' then
        local d=kind=='color' and at(raws.descriptors.colors,p.color_id)
        if kind=='shape' then d=at(raws.descriptors.shapes,p.shape_id) end
        if d then row.token,row.label=d.id,d.name end
    elseif arts[kind] then
        local spec=arts[kind]
        local id=p[spec[2]]
        local form=valid_id(id) and df[spec[1]].find(id)
        if form and form.id==id then
            row.form_id,row.token=id,tostring(id)
            row.label=dfhack.translation.translateName(form.name,true)
        end
    end
end

local function scan(r,soul)
    local list=soul.preferences
    if not list or #list>128 then return end
    local rows={}
    for i=0,#list-1 do
        local p=list[i]
        local name=p and p.flags and p.flags.visible==true and enum(df.unitpref_type,p.type)
        local kind=kinds[name]
        if kind then
            local row={unit_id=r.unit_id,histfig_id=r.histfig_id,tick=r.tick,index=i,
                type=name,type_id=p.type,kind=kind,visible=true,
                opinion=name=='HateCreature' and 'dislike' or 'like'}
            local ok=pcall(resolve,row,p)
            if ok and type(row.token)=='string' and row.token~='' then
                if not row.label or row.label=='' then row.label=row.token end
                rows[#rows+1]=row
            end
        end
    end
    return rows
end

local function facet(r,soul,token)
    local facets=df.personality_facet_type
    local i=facets[token]
    assert(enum(facets,i)==token,'unknown personality facet '..tostring(token))
    if r.base[token]==nil then
        local p=soul.personality
        local changes=p and p.temporary_trait_changes
        local base=p and p.traits and p.traits[i]
        local change=changes and changes.traits and changes.traits[i] or 0
        if type(base)=='number' and math.tointeger(base) and type(change)=='number' and math.tointeger(change) then
            r.base[token],r.modifiers[token]=base,change
            local value=base+change
            if value>=0 and value<=100 then r.traits[token]=value end
        end
    end
    return r.traits[token],r.base[token],r.modifiers[token]
end

function new()
    local api={}
    local tick,cache
    function api:clear() tick,cache=nil,nil end
    local function read(target)
        local id=stats.unit_id(target)
        local now=host_time.tick()
        if tick~=now then tick,cache=now,{} end
        local u=host_api.find_unit(id)
        local soul=host_units.soul(u)
        if not soul then cache[id]=nil;return end
        local r=cache[id]
        if not r or r.histfig_id~=host_units.figure_id(u) then
            r={unit_id=id,histfig_id=host_units.figure_id(u),tick=tick,traits={},base={},modifiers={}}
            cache[id]=r
        end
        return r,soul
    end
    function api:trait(target,token)
        assert(type(token)=='string','expected a personality facet name')
        local r,soul=read(target)
        if r then return facet(r,soul,token) end
    end
    function api:personality(target,keys)
        local r,soul=read(target)
        if not r or not soul.personality or not soul.personality.traits then return end
        local out={unit_id=r.unit_id,histfig_id=r.histfig_id,tick=tick,traits={},base={},modifiers={}}
        local function add(token)
            assert(type(token)=='string','expected a personality facet name')
            out.traits[token],out.base[token],out.modifiers[token]=facet(r,soul,token)
        end
        local facets=df.personality_facet_type
        if keys~=nil then
            assert(type(keys)=='table' and not getmetatable(keys) and #keys>0,'expected a list of facet names')
            for _,token in ipairs(keys) do add(token) end
        else
            for i=0,facets._last_item do if enum(facets,i) then add(facets[i]) end end
        end
        return out
    end
    local function entries(target)
        local r,soul=read(target)
        if not r then return end
        if r.entries==nil then r.entries=scan(r,soul) or false end
        return r.entries or nil
    end
    function api:preferences(target,kind,only_arts)
        assert(kind==nil or valid_kinds[kind],'unknown preference category '..tostring(kind))
        local rows=entries(target)
        if not rows then return end
        local out={}
        for _,row in ipairs(rows) do
            if (not kind or kind==row.kind) and (not only_arts or arts[row.kind]) then out[#out+1]=copy(row) end
        end
        return out
    end
    function api:matches(target,kind,token,opinion)
        assert(valid_kinds[kind] and type(token)=='string' and token~='','expected a category and token')
        local rows=entries(target)
        if not rows then return end
        for _,row in ipairs(rows) do
            if row.kind==kind and row.opinion==opinion and
                (row.token==token or kind=='item' and row.item_type==token) then return true end
        end
        return false
    end
    return api
end
