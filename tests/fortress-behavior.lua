-- Portable QA copy only. Start paused, run the fortress until some citizens
-- move and start work, pause, then run check. No persistent state is written.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(aw.BEHAVIOR_API==1 and aw.LIFE_API==1 and not manager.view)
local a,b=aw.mod('aw_behavior_a'),aw.mod('aw_behavior_b')
local events={'unit.move.start','unit.move.step','unit.move.turn','unit.move.zchange','unit.move.stop',
    'unit.job.change','unit.work.start','unit.work.change','unit.work.stop','unit.work.complete',
    'unit.eat.start','unit.eat.stop','unit.drink.start','unit.drink.stop',
    'unit.sleep.start','unit.sleep.stop','unit.rest.start','unit.rest.stop'}
local lifeJobs={Eat='eating',Drink='drinking',DrinkItem='drinking',Sleep='sleeping',Rest='resting'}

if phase=='start' then
    assert(not aw.behavior().active,'Stop other behavior subscriptions first')
    local rows=a:unitsWithState()
    local last,moving,working,assigned=-1,0,0,0
    for _,s in ipairs(rows) do
        local u=assert(a:unit(s.id))
        assert(s.id>last and s.position.x==u.pos.x and s.position.y==u.pos.y and s.position.z==u.pos.z)
        assert(s.assigned==(u.job.current_job~=nil))
        assert(b:isMoving(u)==s.moving and b:isWorking(s.id)==s.working)
        assert(b:isEating(u)==(s.life=='eating') and b:isDrinking(u)==(s.life=='drinking'))
        assert(b:isSleeping(u)==(s.life=='sleeping') and b:isResting(u)==(s.life=='resting'))
        if s.life then
            assert(s.life==lifeJobs[s.job] and not s.moving and not s.working and s.assigned)
            assert(u.job.current_job.completion_timer>0 and s.life==s.activity)
            if s.life=='sleeping' then assert(u.counters.unconscious>0) end
        end
        if s.working then
            assert(s.category and s.assigned and not s.moving)
            working=working+1
        end
        if s.moving then moving=moving+1 end
        if s.assigned then assigned=assigned+1 end
        s.position.x=-1
        assert(b:unitState(s.id).position.x==u.pos.x)
        last=s.id
    end
    assert(moving==#a:unitsWithState('moving') and working==#a:unitsWithState('working'))
    assert(assigned==#b:unitsWithState('assigned') and not aw.behavior().active)
    local id=tostring(assert(rows[math.ceil(#rows/2)]).id)
    local v=aw.show('behavior',id)
    assert(v.subviews.manager.item.id=='citizen/'..id)
    v:onInput{CUSTOM_CTRL_R=true}
    assert(v.subviews.manager.item.id=='citizen/'..id)
    v:onInput{LEAVESCREEN=true}
    local r={samples=aw.behavior().samples,tick=df.global.world.frame_counter,counts={},mutated=0}
    a:provide('result',function() return r end)
    a:on('unit.move.step','mutate',function(e)
        e.to.x=-1
        r.mutated=r.mutated+1
    end)
    for _,event in ipairs(events) do
        r.counts[event]=0
        b:on(event,'record',function(e)
            assert(e.event==event and e.unit_id>=0 and e.tick>=r.tick)
            if event=='unit.work.complete' then
                assert(e.source=='job.completed' and e.job_id and e.category)
            else
                assert(e.source=='sample' and e.previous_tick<e.tick and e.to.x>=0 and e.from.x>=0)
                assert(not (e.moving and e.working))
                if event:find('^unit%.eat%.') or event:find('^unit%.drink%.')
                        or event:find('^unit%.sleep%.') or event:find('^unit%.rest%.') then
                    assert(e.life and e.life==lifeJobs[e.job])
                    if event:find('%.start$') then
                        assert(b:unitState(e.unit_id).life==e.life)
                    else
                        assert(e.job_id==e.previous_job_id and e.life==e.previous_life)
                    end
                end
            end
            r.counts[event]=r.counts[event]+1
        end)
    end
    assert(aw.behavior().interval==3 and aw.behavior().samples==r.samples)
    print(('PASS: %d citizens, %d moving, %d working, %d assigned. Ready to unpause.'):format(
        #rows,moving,working,assigned))
elseif phase=='check' then
    local ok,r=b:call(a.id,'result')
    assert(ok and aw.behavior().active)
    local samples=aw.behavior().samples-r.samples
    local ticks=df.global.world.frame_counter-r.tick
    for _,event in ipairs(events) do print(event,r.counts[event]) end
    assert(samples>0 and samples<=math.floor(ticks/3))
    assert(r.mutated==r.counts['unit.move.step'] and r.mutated>0)
    assert(r.counts['unit.job.change']>0 and r.counts['unit.work.start']>0,'Run a busy fortress longer')
    for _,m in ipairs({a,b}) do assert(aw.performance(m.id).errors==0) end
    local moving=#a:unitsWithState('moving')
    local working=#a:unitsWithState('working')
    a:clear()
    assert(aw.behavior().active)
    b:clear()
    assert(not aw.behavior().active)
    assert(moving==#a:unitsWithState('moving') and working==#a:unitsWithState('working'))
    print(('PASS: %d shared polls in %d ticks, independent payloads and clean shutdown'):format(samples,ticks))
else
    error('Expected start or check')
end
