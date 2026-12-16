-- From the project root: lua tests/claims.lua (Lua 5.3).
local api = dofile('tests/fixtures/claims.lua')
local function name(s)
    assert(type(s)=='string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'))
    return s
end
local a,b,c = {id='actions'}, {id='walking'}, {id='other'}
local render = 'render.dwarf'
local claims = api.new(name)

local function expect(owner, priority, waiting)
    for _,client in ipairs({a,b,c}) do
        assert(claims:holder(client,render)==(owner and owner.id))
        assert(claims:owns(client,render)==(client==owner))
    end
    local snapshot = claims:snapshot()
    if not owner then assert(#snapshot==0); return end
    local row = snapshot[1]
    assert(#snapshot==1 and row.resource==render and row.owner==owner.id)
    assert(row.priority==priority and row.waiting==waiting)
end
local function request(client, priority, owner)
    local held, id = claims:claim(client,render,priority)
    assert(held==(client==owner) and id==owner.id)
end

expect(nil)
assert(not claims:release(b,render))
request(b,nil,b)
expect(b,0,0)
request(a,nil,a)
request(c,-5,a)
expect(a,0,2)
request(b,12,b)
request(b,12,b)
expect(b,12,2)
request(b,-10,a)
expect(a,0,2)
assert(claims:release(c,render) and not claims:release(c,render))
expect(a,0,1)
assert(claims:release(a,render))
expect(b,-10,0)
claims:clear(b)
expect(nil)

-- Order of arrival cannot decide ties, including after the first handoff.
for _,order in ipairs({{a,b,c},{a,c,b},{b,a,c},{b,c,a},{c,a,b},{c,b,a}}) do
    for _,client in ipairs(order) do claims:claim(client,render,2) end
    expect(a,2,2)
    claims:clear(a)
    expect(c,2,1)
    claims:clear(c)
    expect(b,2,0)
    claims:clear(b)
    expect(nil)
end

-- Validation must occur before changing the existing request.
request(a,7,a)
for _,bad in ipairs({'1',false,{},0.1,math.huge,-math.huge,0/0}) do
    assert(not pcall(claims.claim,claims,a,render,bad))
    expect(a,7,0)
end
for _,method in ipairs({'claim','release','holder','owns'}) do
    for _,bad in ipairs({'','-foo','a/b','two words',7,false,{}}) do
        assert(not pcall(claims[method],claims,a,bad))
    end
    expect(a,7,0)
end

-- A client can hold one resource and wait on another. Snapshots and status
-- labels carry no writable references to the current requests.
request(b,1,a)
assert(claims:claim(b,'camera',5))
assert(not claims:claim(a,'camera',2))
assert(claims:claim(a,'overlay'))
local rows = claims:snapshot()
assert(#rows==3 and rows[1].resource=='camera' and rows[1].owner==b.id)
assert(rows[2].resource=='overlay' and rows[2].waiting==0)
assert(rows[3].resource==render and rows[3].waiting==1)
rows[1].owner, rows[3].waiting = 'other',99
assert(claims:snapshot()[1].owner==b.id and claims:snapshot()[3].waiting==1)
local labels = claims:labels(b)
assert(#labels==2 and labels[1]=='claim/camera (held)')
assert(labels[2]=='claim/render.dwarf (waiting for actions)')
assert(#claims:labels(c)==0)
claims:clear(a)
assert(#claims:labels(a)==0 and #claims:snapshot()==2)
assert(claims:owns(b,'camera') and claims:owns(b,render))
assert(claims:snapshot()[1].waiting==0 and claims:snapshot()[2].waiting==0)

-- New sessions and stale client handles cannot inherit control by ID.
local next_map = api.new(name)
local next_b = {id=b.id}
assert(not next_map:owns(b,render) and next_map:claim(next_b,render))
assert(not next_map:owns(b,render) and not next_map:release(b,render))
claims:clear(b)
claims:clear(b)
expect(nil)
assert(next_map:owns(next_b,render))

-- A renderer can keep its hook through ordinary polling. The old callback
-- runs exactly once, synchronously, before the winner becomes visible.
local losses, warnings = {}, {}
claims=api.new(name,function(message) warnings[#warnings+1]=message end)
local function lost(resource, owner, reason)
    losses[#losses+1] = {resource,owner,reason,claims:holder(b,resource)}
end
local function loss(n, from, to, reason)
    local event = assert(losses[n])
    assert(#losses==n and event[1]==render and event[2]==to)
    assert(event[3]==reason and event[4]==from)
end
assert(claims:claim(b,render,10,lost))
assert(claims:claim(b,render,10,lost))
assert(claims:claim(b,render,11))
assert(not pcall(claims.claim,claims,a,render,30,true))
assert(not claims:claim(c,render,2,lost))
assert(claims:release(c,render))
assert(not claims:claim(c,render,3,lost))
assert(#losses==0)
assert(claims:claim(a,render,11,lost))
loss(1,b.id,a.id,'preempted')
expect(a,11,2)
assert(not claims:claim(a,render,0))
loss(2,a.id,b.id,'preempted')
assert(claims:release(b,render))
loss(3,b.id,c.id,'released')
claims:clear(c)
loss(4,c.id,a.id,'cleared')
claims:clear(a)
claims:clear(a)
loss(5,a.id,nil,'cleared')
assert(#warnings==0)
expect(nil)

-- Vetoes leave both the previous owner and the previous waiting order intact.
-- A failed attempt to demote the owner must also retain its old callback.
local failures = 0
local function reject()
    failures=failures+1
    error('native teardown failed')
end
assert(claims:claim(b,render,20,reject))
assert(not claims:claim(a,render,2,lost))
assert(not claims:claim(c,render,3,lost))
for _, client in ipairs{a,b} do
    local held, owner, why = claims:claim(client,render,client==a and 40 or 0,lost)
    assert(not held and owner==b.id and why:find('native teardown failed',1,true))
    expect(b,20,2)
end
assert(failures==2 and #warnings==0)
assert(claims:release(b,render))
assert(failures==3 and #warnings==1 and warnings[1]:find('released',1,true))
expect(c,3,1)
claims:clear_clients()
loss(6,c.id,nil,'cleared')
expect(nil)

-- Reentrant mutation (including clear) fails before touching any resource.
local function reenter()
    assert(not pcall(claims.release,claims,b,render))
    assert(not pcall(claims.claim,claims,a,'other',100))
    assert(not pcall(claims.clear,claims,b))
    assert(not pcall(claims.clear_clients,claims))
    return false,'still attached'
end
assert(claims:claim(b,render,10,reenter))
local held, owner, why = claims:claim(a,render,15)
assert(not held and owner==b.id and why:find('still attached',1,true))
expect(b,10,0)
assert(not claims:release(a,render))
assert(claims:claim(b,render,10,function()
    error(setmetatable({},{__tostring=function()error('formatting')end}))
end))
assert(claims:claim(b,'aux',10,reject))
claims:clear(b)
assert(#warnings==3 and failures==4)
assert(table.concat(warnings):find('unprintable error',1,true))
expect(nil)
print('AnvilWeave cooperative claim tests passed')
