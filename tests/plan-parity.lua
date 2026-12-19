-- Differential test. Enumerate every nonempty subset independently and ask
-- the public update preview for the outcome of that exact simultaneous change.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,touches={},0
local function unloaded() return false end
local function forbidden()
    touches=touches+1
    error('unexpected game or storage operation during planning')
end
dfhack={onStateChange={},isMapLoaded=unloaded,isSiteLoaded=unloaded,
    world={isFortressMode=unloaded},getDFVersion=function() return '53.18' end,
    getDFHackVersion=function() return '53.18-r1' end,getOSType=function() return 'windows' end,
    printerr=error,run_command=forbidden,run_command_silent=forbidden,timeout=forbidden,
    persistent={getSiteData=forbidden,saveSiteData=forbidden,deleteSiteData=forbidden}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end

local function same(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

-- Count each client once per effect. A ready client may both gain and lose
-- optional providers, even though the preview gives it only one primary action.
local function outcome(aw,changes)
    local preview=assert(aw.updateImpact(changes))
    local result={restored={},blocked={},gained={},lost={},remaining=0,steps=#preview.changes}
    for _,m in ipairs(preview.mods) do
        if m.after=='blocked' then result.remaining=result.remaining+1 end
        if m.before=='blocked' and m.after=='ready' then
            table.insert(result.restored,m.id)
        elseif m.before=='ready' and m.after=='blocked' then
            table.insert(result.blocked,m.id)
        elseif m.before=='ready' and m.after=='ready' then
            local lost,gained=false,false
            for _,edge in ipairs(m.dependencies) do
                if edge.optional then
                    if edge.before=='ready' and edge.after~='ready' then lost=true end
                    if edge.before~='ready' and edge.after=='ready' then gained=true end
                end
            end
            if gained then table.insert(result.gained,m.id) end
            if lost then table.insert(result.lost,m.id) end
        end
    end
    return result
end

local function safer_first(a,b)
    if #a.restored~=#b.restored then return #a.restored>#b.restored end
    if a.steps~=b.steps then return a.steps<b.steps end
    return #a.gained>#b.gained
end

local old,new='1.0.0','2.0.0'
local function check(ids,clients)
    modules={}
    local aw=reqscript('anvilweave')
    local candidates,reverse={},{}
    for i,id in ipairs(ids) do
        aw.register(id,{version=old})
        candidates[id],reverse[ids[#ids-i+1]]=new,new
    end
    for id,spec in pairs(clients) do
        aw.register(id,{version=old,requires=spec.requires,optional=spec.optional})
    end
    local before,blocked=aw.diagnose(),0
    for _,m in ipairs(before) do if not m.ok then blocked=blocked+1 end end
    local total=(1 << #ids)-1
    local expected,safe,beneficial={},{},0
    for mask=1,total do
        local changes,names={},{}
        for i,id in ipairs(ids) do
            if mask & (1 << (i-1)) ~= 0 then
                changes[id]=new
                table.insert(names,id)
            end
        end
        local result=outcome(aw,changes)
        if #result.restored+#result.gained>0 then
            beneficial=beneficial+1
            expected[table.concat(names,',')]=result
            if #result.blocked+#result.lost==0 then table.insert(safe,result) end
        end
    end
    table.sort(safe,safer_first)
    local r=assert(aw.repairPlans(candidates))
    assert(r.scope=='registered' and r.blocked==blocked and r.evaluated==total and not r.truncated)
    assert(#r.plans==math.min(8,beneficial) and r.omitted==beneficial-#r.plans)
    local shown={}
    for i,p in ipairs(r.plans) do
        local names,changes={},{}
        for _,step in ipairs(p.steps) do
            assert(step.before==old and step.after==new and step.source=='candidate')
            assert(not changes[step.id] and candidates[step.id]==new)
            changes[step.id]=new
            table.insert(names,step.id)
        end
        assert(same(changes,p.changes) and #p.removed==0)
        table.sort(names)
        local key=table.concat(names,',')
        local want=assert(expected[key],'no benefit or duplicate plan: '..key)
        expected[key],shown[key]=nil,p
        for _,field in ipairs{'restored','blocked','gained','lost','remaining'} do
            assert(same(p[field],want[field]),key..' mismatched '..field)
        end
        if #want.blocked+#want.lost>0 then
            assert(not safe[i] and p.status=='risk',key..' unsafe recommendation')
        else
            local rank=assert(safe[i])
            assert(not safer_first(rank,want) and not safer_first(want,rank),key..' wrong ranking')
            assert(p.status==(i==1 and 'recommended' or 'alternative'))
        end
    end
    assert(same(candidates,reverse) and same(r,aw.repairPlans(reverse)),'unstable result order')
    assert(touches==0 and same(before,aw.diagnose()),'planning changed registrations')
    return shown,r
end

-- Neither individual upgrade can restore the pair. Updating both restores the
-- pair and its three downstream clients, including the shared leaf only once.
local v1,v2='^1.0.0','^2.0.0'
local joint=check({'a','b','c'},{
    pair={requires={a=v2,b=v2}},
    left={requires={pair='*'}}, right={requires={pair='*'}},
    leaf={requires={left='*',right='*'}},
    optional={optional={left='*',right='*',c=v2}},
    independent={requires={missing='*'}},
})
assert(not joint.a and not joint.b and #joint['a,b'].restored==4)
assert(joint['a,b'].status=='recommended' and #joint.c.gained==1)

-- All beneficial changes carry a cost. In a single preview, switcher gains
-- two optional edges and loses another. A newly blocked client counts only once.
local risks=check({'a','b','c'},{
    next_a={requires={a=v2}}, next_b={requires={b=v2}}, next_c={requires={c=v2}},
    legacy={requires={a=v1,b=v1},optional={c=v2}},
    switcher={optional={a=v2,b=v2,c=v1}},
})
local all=risks['a,b,c']
assert(#all.blocked==1 and #all.gained==1 and #all.lost==1 and risks.c.status=='risk')

-- A larger apparent recovery cannot displace a smaller safe option.
local mixed=check({'a','b'},{
    one={requires={a=v2}}, two={requires={b=v2}}, three={requires={b=v2}},
    keep={optional={b=v1}},
})
assert(mixed.a.status=='recommended' and mixed['a,b'].status=='risk')

-- All 15 combinations help. The eight-row display cap must not stop the search.
local _,many=check({'a','b','c','d'},{
    one={requires={a=v2}}, two={requires={b=v2}},
    three={requires={c=v2}}, four={requires={d=v2}},
    extra={requires={a=v2,b=v2}}, combined={requires={extra='*',c=v2,d=v2}},
    opt={optional={a=v2,b=v2}}, bonus={optional={combined='*'}},
})
assert(many.omitted==7 and #many.plans[1].restored==6)
print('PASS public impact parity across 32 version combinations, shared dependents, risks and display limit')
