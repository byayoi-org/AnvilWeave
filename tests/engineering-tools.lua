-- Pure rules. No game globals, simulated armies or real identities.
local script=assert(loadfile('tests/fortress-engineering-tools.lua'))
local p=script('offline')
local function denied(...)
    local v,err=script(...)
    assert(v==nil and err=='invalid_argument')
end
denied()
denied('test-copy','dispatch')
denied('test-copy','start',{x=0})
assert(p.kind('ITEM_WEAPON_PICK',true)=='pick')
assert(p.kind('ITEM_WEAPON_PICK_GREAT',true)=='great')
assert(p.kind('ITEM_WEAPON_PICK',false)=='other')
assert(p.kind('ITEM_WEAPON_PICK_LOOKALIKE',true)=='unverified')
local tools={}
p.reference(tools,1,2,'assigned')
assert(p.evidence(tools[1])=='assigned_only')
p.reference(tools,1,2,'inventory')
assert(p.evidence(tools[1])=='carried')
p.reference(tools,1,2,'weapon')
assert(p.evidence(tools[1])=='wielded' and p.count(tools)==1)
p.reference(tools,1,3,'assigned')
assert(p.evidence(tools[1])=='conflict' and p.count(tools)==1 and p.count(tools[1].people)==2)
assert(p.evidence({stockpile=true})=='stored')
assert(p.evidence({weapon=true,uncertain=true})=='unknown')
assert(p.reason({verified=true,trained=true})=='skill_only')
assert(p.reason({verified=true,assigned=true})=='assigned_only')
assert(p.reason({verified=true,carried=true})=='not_wielded')
assert(p.reason({verified=true,other=true})=='wrong_weapon')
assert(p.reason({verified=true,pick=true,conflict=true})=='duplicate_tool')
assert(p.reason({verified=true,pick=true,blocked=true})=='busy')
assert(p.reason({verified=true,pick=true,mismatch=true})=='equipment_unknown')
assert(p.reason({verified=false,pick=true})=='unknown')
assert(p.reason({verified=true,pick=true})=='tool_observed')
local first={assigned=1,holder=2,weapon=1,health='well',job='idle',claimed=false}
assert(p.diff(nil,first)=='initial' and p.diff(first,first)=='unchanged')
for k,v in pairs{assigned=2,holder=3,weapon=2,health='injured',job='haul',claimed=true} do
    local after={}
    for key,value in pairs(first) do after[key]=value end
    after[k]=v
    assert(p.diff(first,after)=='stale')
end
assert(p.diff(first,{})=='stale')
print('PASS engineering tool identity, duplicates, evidence gaps, stale changes and input guards')
