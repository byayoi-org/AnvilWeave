-- Paused, disposable portable fortress only. Start, run for at least a few
-- hundred ticks in a busy fortress, pause and check. No save data is written.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(aw.SOCIAL_API==1 and not manager.view)
local a,b=aw.mod('aw_social_probe'),aw.mod('aw_social_recorder')
local keys={'unit.talk.start','unit.talk.stop','unit.social.start','unit.social.change',
    'unit.social.stop','unit.stress.change','unit.stress.category','unit.emotion.new'}
local function date() return df.global.cur_year*403200+df.global.cur_year_tick end

if phase=='start' then
    local monitor=aw.behavior()
    assert(not monitor.active and not monitor.emotions)
    local rows=a:unitsWithState()
    local speakers,participants=0,0
    local find,category=df.unit.find,dfhack.units.getStressCategory
    local talk=df.unit_action_type.Talk
    for _,s in ipairs(rows) do
        local u=assert(find(s.id))
        local n=0
        for _,action in ipairs(u.actions) do if action.type==talk then n=n+1 end end
        assert(s.talking==(n>0) and b:isTalking(u)==s.talking and b:isSocializing(u)==s.socializing)
        if s.talking then
            speakers=speakers+1
            assert(#s.talks==n)
            s.talks[1].action_id=-1
            assert(b:unitState(u).talks[1].action_id>=0)
        end
        if s.socializing then
            participants=participants+1
            local ids=s.social_groups[1].participant_ids
            assert(#ids>1)
            ids[1]=-1
            assert(b:unitState(u).social_groups[1].participant_ids[1]>=0)
        end
        if u.status.current_soul then
            local stress,level=b:stress(u)
            assert(stress==u.status.current_soul.personality.stress and level==category(u))
        end
    end
    assert(speakers==#b:unitsWithState('talking') and participants==#a:unitsWithState('socializing'))
    local id=rows[1].id
    local latest=a:latestEmotion(id)
    if latest then
        latest.year=-1
        assert(b:latestEmotion(id).year>=0)
    end
    local v=aw.show('behavior',tostring(id))
    assert(v.subviews.manager.subviews.detail.text_to_wrap:find('Last feeling',1,true))
    v:onInput{LEAVESCREEN=true}
    assert(not aw.behavior().active)
    local r={at=df.global.world.frame_counter,since=date(),samples=monitor.samples,counts={},
        modes={},mutated=0}
    a:provide('result',function()return r end)
    a:on('unit.emotion.new','isolate',function(e) e.year=-1; r.mutated=r.mutated+1 end)
    assert(aw.behavior().interval==6)
    for _,key in ipairs(keys) do
        r.counts[key]=0
        b:on(key,'check',function(e)
            assert(e.event==key and e.source=='sample' and e.tick>e.previous_tick)
            r.counts[key]=r.counts[key]+1
            if key=='unit.emotion.new' then
                assert(e.year*403200+e.year_tick>r.since and e.emotion)
            elseif key:find('^unit%.stress') then
                assert(e.stress==b:stress(e.unit_id) and e.delta==e.stress-e.previous_stress)
                if key=='unit.stress.category' then assert(e.previous_stress_category~=e.stress_category) end
            elseif key:find('^unit%.talk') then
                assert(e.action_id and e.mode and (e.mode=='direct')==(e.target_id~=nil))
                if key=='unit.talk.start' then
                    assert(a:isTalking(e.unit_id))
                    r.modes[e.mode]=(r.modes[e.mode] or 0)+1
                end
            else
                local found=false
                for i,peer in ipairs(e.participant_ids) do
                    if peer==e.unit_id then found=true end
                    assert(i==1 or peer>e.participant_ids[i-1])
                end
                assert(found and #e.participant_ids>1)
            end
        end)
    end
    assert(aw.behavior().interval==3 and aw.behavior().emotions and r.mutated==0)
    print(('PASS: %d citizens, %d speaking, %d socializing. Ready to unpause.'):format(
        #rows,speakers,participants))
elseif phase=='check' then
    local ok,r=b:call(a.id,'result')
    assert(ok)
    local elapsed=df.global.world.frame_counter-r.at
    local polls=aw.behavior().samples-r.samples
    for _,key in ipairs(keys) do print(key,r.counts[key]) end
    for mode,count in pairs(r.modes) do print(mode,count) end
    assert(elapsed>0 and polls>0 and polls<=math.floor(elapsed/3))
    assert(r.counts['unit.emotion.new']==r.mutated and r.mutated>0,'Run a busy map longer')
    assert(aw.performance(a.id).errors==0 and aw.performance(b.id).errors==0)
    b:clear()
    assert(aw.behavior().interval==6 and aw.behavior().emotions)
    a:clear()
    assert(not aw.behavior().active and not aw.behavior().emotions)
    print(('PASS: %d polls in %d ticks, separate payloads and no leaked listeners'):format(polls,elapsed))
else
    error('Expected start or check')
end
