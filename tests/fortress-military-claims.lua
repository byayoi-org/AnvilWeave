-- Optional QA probe. Temporary AW-only claims, no native military action.
-- Run separately, on a paused, isolated and otherwise idle fortress copy.
local guard=...
assert(guard=='test-copy' and df.global.pause_state and dfhack.isSiteLoaded())
assert(dfhack.world.isFortressMode() and dfhack.getSavePath():gsub('\\','/'):match('/QA_A$'))
local aw=reqscript('anvilweave')
local a,b='qa_aw_first_observer','qa_aw_second_observer'
local function other_claims()
    local other={}
    for _,c in ipairs(aw.claims()) do
        assert(not c.resource:match('^military%.'),'Military claims in use')
        other[#other+1]=c.resource..'/'..c.owner..'/'..c.waiting
    end
    table.sort(other)
    return table.concat(other,';'),#other
end
local original,count=other_claims()
for _,entry in ipairs(aw.diagnose()) do assert(entry.id~=a and entry.id~=b) end
local function reject(expected,value,code)
    assert(value==nil and code==expected,tostring(code))
end
local function open(id)
    aw.register(id,{version='1.0.0',requires={anvilweave='^1.52.0'}})
    return aw.mod(id,1)
end
local ok,err=xpcall(function()
    local first,second=open(a),open(b)
    local roster=assert(first:squadRoster())
    local squad=assert(roster.squads[1])
    local id=squad.id
    local start=assert(first:observeExpedition(id))
    reject('stale_session',second:observeExpedition(id,start.baseline))
    local key='military.hf.'..assert(squad.members[1].hf_id)
    assert(first:claim(key,2) and first:claim(key,2))
    local accepted,owner=second:claim(key,1)
    assert(not accepted and owner==a and first:holder(key)==a and #aw.claims()==count+1)
    reject('stale_revision',first:planExpedition(id,start.revision))
    local current=assert(first:observeExpedition(id,start.baseline))
    assert(current.compared and not current.equipment_changed and not current.orders_changed)
    assert(not current.roster_changed and not current.exclusive_verified)
    assert(not first:planExpedition(id,current.revision).ok)
    assert(not second:planExpedition(id,second:squadRoster().squads[1].revision).ok)
    second:release(key)
    first:release(key)
    assert(other_claims()==original)
    reject('stale_revision',first:planExpedition(id,current.revision))
    assert(first:observeExpedition(id,start.baseline).revision~=start.revision)
    aw.unregister(a)
    local reopened=open(a)
    reject('stale_session',reopened:observeExpedition(id,start.baseline))
    reject('stale_session',first:observeExpedition(id))
    assert(not reopened:militaryCapabilities().depart)
end,debug.traceback)
aw.unregister(b)
aw.unregister(a)
assert(other_claims()==original)
if not ok then error(err) end
print('PASS local AW claim replay, two clients, single owner, release, reopened observer and zero military claims')
