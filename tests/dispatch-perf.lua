-- A full multi-owner queue with live mutations and bounded history.
local world={frame_counter=0}
local timer
df={global={world=world}}
dfhack={
    timeout=function(n,unit,fn)
        assert(n==1 and unit=='ticks' and not timer)
        timer=fn
        return fn
    end,
    timeout_active=function(id) assert(timer==id);timer=nil end,
}
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({os={clock=function()return 0 end},dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local function name(x)return x end
local dispatch=reqscript('internal/anvilweave/dispatch')
local bus=reqscript('internal/anvilweave/bus').new(name,function(entry,...)
    entry.fn(...)
    return true
end)
local q=dispatch.new(function()return true end,bus,name)
local owners={{id='a'},{id='b'},{id='c'},{id='d'}}
local seen={}
local function receive(n)
    seen[#seen+1]=n
    if n==1 then
        assert(q:cancelPost(owners[2],'test','2'))
        assert(q:post(owners[4],'test',258,{key='200',priority=2})=='merged')
        assert(q:post(owners[1],'test',257,{priority=3,ttl=1})=='queued')
    end
end
for _,owner in ipairs(owners) do bus:listen(owners[1],owner.id,'test','all',receive) end
for i=1,256 do
    local o=owners[(i-1)%4+1]
    assert(q:post(o,'test',i,{key=tostring(i),ttl=i==1 and 1 or 1200,priority=0})=='queued')
end
for i=1,32 do
    local run=assert(timer)
    timer=nil
    world.frame_counter=i
    run()
    assert(#seen==8*i)
end
assert(not timer and seen[1]==1 and seen[2]==258 and seen[9]==257)
local expected=3
for i=3,256 do
    if i~=9 then
        if expected==200 then expected=201 end
        assert(seen[i]==expected)
        expected=expected+1
    end
end
local s=q:snapshot()
assert(#s.pending==0 and #s.recent==128 and s.turn==256)
local filtered=q:snapshot('b').recent
local count=0
for i,r in ipairs(s.recent) do
    assert(r.seq==515-128+i and r.outcome=='delivered' and tonumber(r.key)==seen[128+i])
    if r.owner=='b' then count=count+1;assert(filtered[count].seq==r.seq) end
end
assert(count==#filtered)
local rows={{age=0,ttl=2,priority=0},{age=0,ttl=2},{age=0,ttl=2,priority=1}}
assert(dispatch.pick(rows,1,1)==2 and dispatch.pick(rows,4,1)==1)
assert(rows[2].priority==nil)
assert(not pcall(dispatch.pick,{[2]=rows[1]},1,1))
assert(not pcall(dispatch.pick,{rows[1],{age=0,ttl=1,priority=false}},1,1))
assert(not pcall(dispatch.pick,{rows[1],{age=0,ttl=1,extra=1}},1,1))
q:shutdown()
assert(#q:snapshot().recent==0)
print('Full event queue, first-tick delay, live reprioritization and history ordering passed')
