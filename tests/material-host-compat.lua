-- From the project root: lua tests/material-host-compat.lua (Lua 5.3).
-- Simulate strict host lookups: each version knows only its own spelling.
-- API 1 snapshots and lookup results must remain stable across the upgrade.
local function check(release,canonical,previous)
    local materials,pairs_by_type,items,decodes={},{},{},0
    local function material(t,i,token)
        local info={type=t,index=i,getToken=function() return token end,
            toString=function() return token:match('[^:]+$') end}
        materials[token]=info
        pairs_by_type[t]=pairs_by_type[t] or {}
        pairs_by_type[t][i]=info
        return info
    end
    local oak=material(419,0,canonical and 'PLANT_MAT:OAK:WOOD' or 'PLANT:OAK:WOOD')
    local pine=material(419,1,canonical and 'PLANT_MAT:PINE:WOOD' or 'PLANT:PINE:WOOD')
    local leather=material(19,0,canonical and 'CREATURE_MAT:COW:LEATHER' or 'CREATURE:COW:LEATHER')
    local iron=material(0,0,'INORGANIC:IRON')
    local other=material(0,1,'INORGANIC:PLANT_MAT')
    local function add(kind,mat,n)
        local obj={id=#items+1,flags={},mat=mat,
            getType=function() return kind end,
            getStackSize=function() return n end,
            getQuality=function() return 0 end,
            getActualMaterial=function() return mat.type end,
            getActualMaterialIndex=function() return mat.index end}
        items[obj.id]=obj
        return obj
    end
    local log=add(0,oak,1)
    local log2=add(0,oak,2)
    local different=add(0,pine,3)
    local hide=add(1,leather,4)
    local bar=add(2,iron,5)
    local fish=add(3,oak,99) -- race and caste IDs can shadow a real material pair
    local missing=add(0,{type=419,index=2},1)
    local fake={
        df={global={world={items={other={IN_PLAY=items}}}},
            item={find=function(id) return items[id] end},
            item_type={[0]='WOOD','SKIN_TANNED','BAR','FISH',WOOD=0,SKIN_TANNED=1,BAR=2,FISH=3}},
        dfhack={getDFHackVersion=function() return release end,
            items={isCasteMaterial=function(t) return t==3 end,getPosition=function() return 1,2,3 end},
            matinfo={
                find=function(key,...)
                    assert(select('#',...)==0,'expected a single material token')
                    return materials[key]
                end,
                getToken=function(t,i)
                    if t==-2 then return 'INVALID:-2:0' end
                    local info=pairs_by_type[t] and pairs_by_type[t][i]
                    return info and info:getToken()
                end,
                decode=function(obj)
                    assert(obj~=fish)
                    decodes=decodes+1
                    if obj~=missing then return obj.mat end
                end,
            }},
    }
    setmetatable(fake,{__index=_G})
    local modules={}
    function fake.reqscript(name)
        if not modules[name] then
            local env=setmetatable({},{__index=fake})
            assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
            modules[name]=env
        end
        return modules[name]
    end
    local host=fake.reqscript('internal/anvilweave/host-items')
    local stock=fake.reqscript('internal/anvilweave/stock')
    local function verify(obj,stable,alias,units,objects)
        local mat=obj.mat
        assert(host.material_token(mat.type,mat.index)==stable,release..' host token '..stable)
        assert(select('#',host.material_token(mat.type,mat.index))==1,'unexpected token return values')
        assert(stock.material(obj.id).token==stable and stock.itemInfo(obj).material==stable)
        local query
        for _,token in ipairs{stable,alias} do
            assert(host.find_material(token)==mat,release..' lookup '..token)
            local info=assert(stock.material(token))
            assert(info.token==stable and info.type==mat.type and info.index==mat.index)
            local filter={material=token}
            local n,count=stock.countItems(filter)
            assert(n==units and count==objects and #stock.items(filter)==objects)
            local key,matches=stock.prepareCount(filter)
            assert(not query or query==key,'aliases should share the same rolling query')
            query=key
            assert(matches(obj) and not matches(fish) and filter.material==token)
        end
    end
    verify(log,'PLANT:OAK:WOOD','PLANT_MAT:OAK:WOOD',3,2)
    verify(hide,'CREATURE:COW:LEATHER','CREATURE_MAT:COW:LEATHER',4,1)
    verify(bar,'INORGANIC:IRON',nil,5,1)
    assert(stock.material(other:getToken()).token=='INORGANIC:PLANT_MAT')
    assert(host.material_token(0,1)=='INORGANIC:PLANT_MAT')
    assert(host.material_token(-2,0)=='INVALID:-2:0')
    assert(host.material_token(419,2)==nil and stock.material(missing)==nil)
    for _,raw in ipairs{'PLANT_MAT:', 'CREATURE_MAT::HAIR', 'XPLANT_MAT:OAK:WOOD',
            'PLANT_MAT:OAK:WOOD:EXTRA', 'PLANT_MATTER:OAK:WOOD', false} do
        assert(host.stable_token(raw)==raw,'unexpected rewrite of '..tostring(raw))
    end
    for _,bad in ipairs{'PLANT_MAT:UNKNOWN:WOOD','CREATURE:UNKNOWN:LEATHER','PLANT_MAT:',
            'PLANT_MAT::WOOD','XPLANT_MAT:OAK:WOOD','PLANT_MAT:OAK:WOOD:EXTRA'} do
        assert(stock.material(bad)==nil and not pcall(stock.items,{material=bad}),bad)
    end
    assert(not pcall(stock.material,' ') and not pcall(stock.items,{material=false}))

    -- A pass caches both successes and misses. Never store native handles or
    -- turn a host spelling change into an item change.
    local prior=previous or stock.itemInfo(log)
    local cache={}
    decodes=0
    assert(stock.describe(log,cache,prior)==prior)
    assert(stock.describe(log2,cache).material=='PLANT:OAK:WOOD' and decodes==1)
    assert(stock.describe(different,cache).material=='PLANT:PINE:WOOD')
    assert(stock.describe(hide,cache).material=='CREATURE:COW:LEATHER')
    assert(cache[419][0]=='PLANT:OAK:WOOD' and cache[19][0]=='CREATURE:COW:LEATHER')
    assert(stock.describe(fish,cache).material==nil and decodes==3)
    assert(stock.describe(missing,cache).material==nil and stock.describe(missing,cache).material==nil)
    assert(decodes==4 and cache[419][2]==false)
    return prior
end
local previous=check('53.17-r2',false)
check('53.18-r1',true,previous)
print('PASS API 1 material aliases, lookups, filters and snapshot caches on both host formats')
