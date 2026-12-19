-- External SDK probe for the unchanged Pantry Runway 1.0.0 distribution.
local aw, ctx = ...
if ctx.phase ~= 'loaded' then return end
local id = 'pantry_runway'
local m = aw.mod(id)
local where = ('%s %s %s #%d'):format(ctx.stage,ctx.order,ctx.site,ctx.index)
local function eq(field,actual,expected)
    assert(actual==expected,('%s %s expected %s, got %s'):format(
        where,field,tostring(expected),tostring(actual)))
end
eq('site',ctx.site,({'A','B','A'})[ctx.index])
eq('managed',aw.lifecycle(id).running,1)
assert(ctx.stage=='fresh' or ctx.stage=='baseline' or ctx.stage=='candidate')
local delta = ctx.order=='reverse' and 3 or 0
local defaults = {rounds=4,guests=5}
local a = {rounds=6+delta,guests=8+delta}
local b = {rounds=3+delta,guests=17+delta}
local upgraded = {rounds=9+delta,guests=12+delta}
local foodOK, emptyMeals = pcall(m.cachedCountItems,m,{type='FOOD',rotten=false})
if foodOK then
    eq('empty FOOD',emptyMeals,0)
else
    assert(tostring(emptyMeals):find('unknown item type: FOOD',1,true), tostring(emptyMeals))
end
local function shared(key)
    local ok,value,version = m:readShared(id,key,'^1.0.0')
    assert(ok,where..' missing '..key..' '..tostring(value))
    eq(key..' version',version,'1.0.0')
    return value
end
local function snapshot(s)
    for _,k in ipairs({'rounds','guests'}) do
        eq('saved '..k,m:config(k),s[k])
        eq('published '..k,shared(k),s[k])
    end
    local p = shared('plan')
    eq('citizens',p.citizens,0)
    eq('guests',p.guests,s.guests)
    eq('people',p.people,s.guests)
    eq('rounds',p.rounds,s.rounds)
    eq('goal',p.goal,s.guests*s.rounds)
    eq('drink category',p.drinks.available,true)
    eq('empty drinks',p.drinks.units,0)
    eq('drink shortfall',p.drinks.shortfall,p.goal)
    eq('meal category',p.meals.available,foodOK)
    if foodOK then
        eq('empty meals',p.meals.units,0)
        eq('meal shortfall',p.meals.shortfall,p.goal)
        eq('coverage',p.covered,0)
        eq('priority',p.priority,'both')
    else
        eq('no invented meals',p.meals.units,nil)
        eq('no invented shortfall',p.meals.shortfall,nil)
        eq('unknown coverage',p.covered,nil)
        eq('unknown priority',p.priority,'unknown')
    end
    p.drinks.units=100
    eq('detached publication',shared('plan').drinks.units,0)
end
local function scenario(c,food,drink)
    local ok,reply = m:call(id,'forecast',{citizens=c,meals=food,drinks=drink})
    assert(ok,where..' missing service '..tostring(reply))
    return reply
end
local function business(s)
    local c=25
    local people=c+s.guests
    local target=people*s.rounds
    local meals=scenario(c,target-1,target+20)
    eq('bottleneck',meals.priority,'meals')
    eq('meal gap',meals.meals.shortfall,1)
    eq('excess drinks',meals.drinks.shortfall,0)
    eq('just below target',meals.covered,s.rounds-1)
    local drinks=scenario(c,target,target-people-2)
    eq('drink bottleneck',drinks.priority,'drinks')
    eq('drink gap',drinks.drinks.shortfall,people+2)
    eq('two incomplete rounds',drinks.covered,s.rounds-2)
    eq('equal deficits',scenario(c,2,2).priority,'both')
    eq('exact reserve',scenario(c,target,target).priority,'none')
    eq('invalid request',scenario(c,-1,target).error,'invalid_counts')
    eq('fractional request',scenario(c,3.5,target).error,'invalid_counts')
    snapshot(s)
end

local replay = ctx.stage=='candidate'
local before = replay and ({a,b,upgraded})[ctx.index] or ({defaults,defaults,a})[ctx.index]
snapshot(before)
business(before)
local after=before
if replay and ctx.index==1 then
    after=upgraded
elseif not replay and ctx.index<3 then
    after=ctx.index==1 and a or b
end
if before~=after then
    m:configure{rounds=after.rounds}
    snapshot{rounds=after.rounds,guests=before.guests}
    m:configure{guests=after.guests}
    snapshot(after)
    business(after)
end
print(('Pantry %s | FOOD=%s DRINK=0 | rounds %d -> %d guests %d -> %d | forecast verified'):format(
    where,foodOK and '0' or 'unknown',before.rounds,after.rounds,before.guests,after.guests))
return true
