-- Standalone inventory-window comparison, Lua 5.4. Optional argument:
-- path to another AW tree. Uses synthetic rows and a simulated tick clock.
local base=arg[1] or '.'
local impl=setmetatable({},{__index=_G})
assert(loadfile(base..'/mod/anvilweave/scripts_modinstalled/internal/anvilweave/sim-inventory.lua','t',impl))()
local t,rows,live,reads=0,{},{},0
local function add(id)
    local r={id=id,quantity=1,available=1,type='BAR',complete=true,contents=0,status='available'}
    rows[#rows+1],live[id]=r,r
end
for i=1,4096 do add(i) end
local function snapshot(_,off,budget)
    local last=math.min(#rows,off+budget)
    local n=last-off
    reads=reads+1
    return {size=#rows,next_offset=last,scanned=n,done=last==#rows,last=rows[last].id,
        previous=rows[off] and rows[off].id,rows={table.unpack(rows,off+1,last)},complete=true,
        total=n,stacks=n,available=n,excluded=0,concealed=0,unknown=0,unknown_stacks=0,skipped=0}
end
local function copy(p)
    local c={}
    for k,v in pairs(p) do c[k]=v end
    return c
end
local function find(id) return live[id] end
local access={snapshot_page=snapshot}
local api=impl.new({clock={tick=function() return t end},copy=copy,access=function() return access end,
    items={in_play=function() return rows end,in_play_at=function(i) return rows[i] end,
        in_play_find=find,find=find,live=function(it) return it~=nil end}},1)
local m,cursor,stale,steps,max_age={},nil,0,0,0
local function round(expected)
    local calls,n=0,0
    while true do
        local p=assert(api.inventoryChanges(m,cursor,not cursor and {budget=64,limit=128} or nil))
        calls=calls+1
        assert(calls<256)
        cursor=p.cursor
        for _,r in ipairs(p.changes) do
            if expected then
                assert(expected[r.id]==r.kind and math.abs(r.available_delta)==1)
                assert((r.kind=='removed')==(r.before~=nil) and (r.kind=='added')==(r.after~=nil))
                expected[r.id]=nil
            end
            n=n+1
        end
        -- One synthetic slice per 16 ticks, drain output without time passing.
        if p.phase~='changes' then t=t+16 end
        if p.done then
            assert(n==(expected and 4 or 4096) and p.summary.available==4096 and p.consistent)
            if expected then
                assert(not next(expected))
                steps=steps+calls
                max_age=math.max(max_age,p.age_ticks)
                if p.stale then stale=stale+1 end
            end
            t=t+1
            return
        end
    end
end
collectgarbage('collect')
local mem=collectgarbage('count')
round()
for i=1,24 do
    local a=table.remove(rows,#rows-10).id
    local b=table.remove(rows,5).id
    live[a],live[b]=nil,nil
    local c=4096+i*2
    add(c-1)
    add(c)
    round{[a]='removed',[b]='removed',[c-1]='added',[c]='added'}
end
collectgarbage('collect')
local retained=collectgarbage('count')-mem
local stats=api.metrics()
assert(stats.scanned==4096*25 and reads==64*25)
if stats.verify_steps then
    assert(stats.verify_steps==24 and stats.gaps_verified==48 and stats.before_records==48)
    assert(stale==0 and steps==24*65 and stats.gap_fallbacks==0)
elseif not arg[1] then error('missing verification counters') end
assert(api.cancelInventoryChanges(m,cursor))
assert(api.metrics().streams==0)
print(('churn: 24 rounds, stale=%d calls=%d max_ticks=%d pages=%d retained_kib=%.1f')
    :format(stale,steps,max_age,reads,retained))
