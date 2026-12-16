-- Paused portable QA_ copy only. Extract the trusted reference release into
-- qa-reference/. Do not load the reference as a second installed mod.
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert((...)=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local start=aw.behavior().samples

-- Keep both query caches independent of existing subscriptions. Suppress
-- installation of state hooks and restoration of saved effects in both.
local function reader(dir)
    local cache={}
    local private=setmetatable({onStateChange={},isSiteLoaded=function() return false end,
        timeout=function() error('unexpected timer') end},{__index=dfhack})
    local function import(name)
        if not cache[name] then
            local env=setmetatable({reqscript=import,dfhack=private},{__index=_ENV})
            assert(loadfile(dir..name..'.lua','t',env))()
            cache[name]=env
        end
        return cache[name]
    end
    local runtime=import('internal/anvilweave/runtime')
    return {sampler=import('internal/anvilweave/behavior'),client=runtime.open('aw_query_benchmark')}
end
local a=reader(root..'/qa-reference/anvilweave/scripts_modinstalled/')
local b=reader(assert(dfhack.findScript('anvilweave'):match('^(.*/)anvilweave%.lua$')))
local rows=a.client:unitsWithState()
assert(#rows>0 and #rows==#b.client:unitsWithState())
for _,row in ipairs(rows) do
    for _,method in ipairs{'isMoving','isWorking','isEating','isDrinking','isSleeping',
            'isResting','isTalking','isSocializing','stress'} do
        local x,y=a.client[method](a.client,row.id)
        local u,v=b.client[method](b.client,row.id)
        assert(x==u and y==v,method..' mismatch on '..row.id)
    end
end

local function measure(label,n,fn)
    local times={{},{}}
    local expected=fn(a)
    assert(fn(b)==expected)
    for round=1,9 do
        -- Alternate which version runs first.
        for i=round,round+1 do
            local k=i%2+1
            local ref=k==1 and a or b
            local begin=os.clock()
            for _=1,n do assert(fn(ref)==expected,'inconsistent '..label) end
            table.insert(times[k],(os.clock()-begin)*1000/n)
        end
    end
    table.sort(times[1])
    table.sort(times[2])
    print(('%-18s median ms reference=%.3f installed=%.3f'):format(label,times[1][5],times[2][5]))
end
print(('AnvilWeave %s citizens=%d tick=%d'):format(aw.VERSION,#rows,df.global.world.frame_counter))
measure('fresh census',35,function(v)
    return v.sampler.new():state(rows[1].id).id
end)
measure('copied snapshots',65,function(v)
    local n=0
    for _,r in ipairs(rows) do
        local s=v.client:unitState(r.id)
        n=n+(s.moving and 1 or 0)+(s.working and 1 or 0)+(s.stress or 0)
    end
    return n
end)
measure('scalar queries',40,function(v)
    local n=0
    for _,r in ipairs(rows) do
        n=n+(v.client:isMoving(r.id) and 1 or 0)+(v.client:isWorking(r.id) and 1 or 0)
            +(v.client:stress(r.id) or 0)
    end
    return n
end)
assert(aw.behavior().samples==start)
