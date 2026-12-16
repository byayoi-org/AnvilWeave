-- Integration run with stock Actions, Walking and DwarfTalk settings.
-- Use only a disposable, paused, portable QA_ save. Unpause manually after
-- test-copy start. We pause at the target, never dismiss announcements.
local guard,phase,limit=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local probe=aw.mod('aw_soak')
local function tick() return df.global.world.frame_counter end
local function health()
    local function status(id)
        local ok,s=probe:call(id,'status')
        assert(ok and s,id..' service missing')
        return s
    end
    local a,w,t=status('dwarf_actions_playtest'),status('dwarf_step'),status('dwarf_talk')
    local b=aw.behavior()
    assert(a.enabled and a.state=='held' and w.preferred_enabled and not w.active)
    assert(probe:holder('dwarf.pose')=='dwarf_actions_playtest')
    assert(probe:holder('dwarf.smooth_movement')=='dwarf_actions_playtest')
    assert(t.enabled and b.active and b.interval==3 and b.emotions)
    assert(aw.mod('dwarf_talk'):isListening('unit.emotion.new','collector'))
    assert(aw.mod('dwarf_actions_playtest'):isListening('unit.move.step','animation'))
    assert(not aw.mod('dwarf_step'):isListening('unit.move.step','animation'))
    assert(#aw.performance().failures==0,'callback failures')
    return t.history
end
if phase=='start' then
    limit=tonumber(limit or '12000')
    assert(limit and limit>=600 and limit<=100000 and limit%600==0)
    assert(not aw.profile() and aw.performance().calls==0,'Use a fresh QA session')
    local r={start=tick(),target=limit,samples=aw.behavior().samples,events=aw.behavior().events,
        history=health(),checks=0}
    probe:provide('result',function() return r end)
    local function check()
        if not dfhack.isSiteLoaded() or dfhack.getSavePath()~=save then return end
        local ok,msg=pcall(health)
        r.checks=r.checks+1
        if not ok or tick()-r.start>=limit then
            df.global.pause_state=true
            -- Let all timers for this tick (including the last poll) fire.
            -- Wall time would include announcements or manual pauses.
            dfhack.timeout(1,'frames',function()
                if dfhack.isSiteLoaded() and dfhack.getSavePath()==save then
                    aw.profile('stop')
                    r.finish=tick()
                end
            end)
            if not ok then r.failure=tostring(msg) end
        else
            dfhack.timeout(600,'ticks',check)
        end
    end
    assert(dfhack.timeout(600,'ticks',check))
    aw.profile('start')
    print(('Ready %s at %d, unpause for %d ticks'):format(aw.VERSION,r.start,limit))
elseif phase=='check' then
    local ok,r=probe:call('aw_soak','result')
    assert(ok and r.finish,'Not finished')
    assert(not r.failure,r.failure)
    local b,p=aw.behavior(),aw.performance()
    local elapsed=r.finish-r.start
    local samples=b.samples-r.samples
    assert(elapsed>=r.target and samples>=math.floor(elapsed/3)-1 and samples<=math.ceil(elapsed/3)+1)
    assert(b.events>r.events and p.errors==0 and not p.active)
    local history=health()
    print(('PASS %s ticks=%d checks=%d samples=%d events=%d journal=%d calls=%d errors=%d')
        :format(aw.VERSION,elapsed,r.checks,samples,b.events-r.events,history-r.history,p.calls,p.errors))
    for _,row in ipairs(p.callbacks) do
        if row.owner=='anvilweave' then
            if row.label=='behavior.sample' then assert(row.calls==samples) end
            print(('%s calls=%d self_ms=%.1f total_ms=%.1f peak_self_ms=%.1f slow=%d'):format(
                row.label,row.calls,row.self_ms,row.total_ms,row.self_max_ms,row.slow))
        end
    end
    probe:clear()
else error('Expected start or check') end
