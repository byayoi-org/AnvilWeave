-- Start with a fresh journal on a disposable portable QA_ copy only.
-- While paused run test-copy compare, test-copy watch, then the soak.
-- After it stops, run test-copy check and test-copy compare. For longer
-- observations, use test-copy journal to check the natural history again.
-- With a known recent gain, test-copy gain <unit_id> <skill> simulates only
-- the encounter, requiring a matching observation from the actual bridge.
local guard,phase,subject,key=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.SKILLS_API==1)
local a=aw.mod('aw_skill_probe')
local t=reqscript('dwarf-talk')
local native=dfhack.units
local roster=native.getCitizens(true)
local now=df.global.cur_year*403200+df.global.cur_year_tick
local frame=df.global.world.frame_counter
local G=reqscript('internal/dwarf-talk/procedural').procedural
local J=reqscript('internal/dwarf-talk/journal').journal
local function replay(messages)
    local key=t.state.store_key
    local packed=assert(J.pack(messages,key,now,{compact=true,unread={}}))
    local rows=assert(J.restore(packed,key,now+1200)).history
    assert(#messages==#rows)
    local count=0
    for i,m in ipairs(messages) do
        local r=rows[i]
        assert(r.serial==m.serial and #r.turns==#m.turns)
        for j,line in ipairs(r.turns) do assert(line.text==m.turns[j].text) end
        if m.template_id=='procedural-everyday-practice' then
            local x,y=m.procedural.everyday.practice,r.procedural.everyday.practice
            for k,v in pairs(x) do assert(y[k]==v) end
            assert(G.valid(r,save,now+1200))
            print(phase,r.serial,r.procedural.everyday.route,y.first_id,y.first_level,y.second_id,y.second_level,r.turns[1].text)
            count=count+1
        end
    end
    return count
end
if phase=='watch' then
    local log={gains=0,jobs=0,topics=0}
    assert(#t.state.model.history==0 and t.status().anvilweave.levelups==0)
    a:provide('counts',function()return log end)
    a:on('unit.skill.levelup','qa',function(e)
        local u=df.unit.find(e.unit_id)
        assert(e.tick>e.previous_tick and e.level>e.previous_level and e.delta==e.level-e.previous_level)
        assert(e.histfig_id==u.hist_figure_id and e.level==native.getNominalSkill(u,e.skill_id,false))
        assert(a:skill(e.unit_id,e.skill).level==e.level)
        log.gains=log.gains+1
        if e.skill=='POETRY' or e.skill=='DANCE' or e.skill=='COOK' then
            log.topics=log.topics+1
            log.recent=e.skill..' #'..e.unit_id..' at '..e.tick
        end
    end)
    a:on('unit.profession.change','qa',function(e)
        assert(e.profession==df.profession[df.unit.find(e.unit_id).profession] and e.previous_profession~=e.profession)
        log.jobs=log.jobs+1
    end)
    print('Watching progression at',frame)
    return
elseif phase=='check' or phase=='journal' then
    local s=t.status()
    local b=s.anvilweave
    assert(b.skills and b.skill_errors==0)
    assert(s.procedural_failures==0 and #aw.performance().failures==0)
    local rows=t.state.model.history
    local n=replay(rows)
    assert(n==b.skill_dialogues)
    if phase=='journal' then
        print('PASS frame, gains, journal, skill topics',frame,b.levelups,#rows,n)
        return
    end
    local ok,log=a:call('aw_skill_probe','counts')
    assert(ok and log.gains==b.levelups)
    print('PASS gains, jobs, relevant gains, journal, skill topics',log.gains,log.jobs,log.topics,#rows,n)
    a:clear()
    return
end
assert(phase=='compare' or phase=='gain')
local function check_person(id)
    local u=assert(df.unit.find(id))
    return {id=u.id,histfig_id=u.hist_figure_id,name='QA',emotion='INTEREST'}
end
local function trial(u,v,skill,gain)
    local scene={kind='chat',key='qa_practice',verified=true,year=df.global.cur_year,
        year_tick=df.global.cur_year_tick,participants={check_person(u.id),check_person(v.id)},
        source={method='exact_two_person_socialize',participants_explicit=true,pool_complete=true,
            everyday_sample_tick=now,emotion_link_inferred=true}}
    local bridge=t._anvilweave
    local m=G.generate(scene,{world=save,now=now,relationship=bridge.relationship,pair_skills=bridge.pair_skills})
    if not m or m.template_id~='procedural-everyday-practice' then return end
    local r=m.procedural.everyday.practice
    if r.skill~=skill or gain and r.gain~=1 then return end
    assert(r.first_level==a:skill(u,skill).level and r.second_level==a:skill(v,skill).level)
    if gain then
        assert(r.before<r.first_level and r.age<=1200 and m.turns[1].speaker_id==u.id)
        print('Observed level change',r.before,r.first_level,'age',r.age)
    end
    m.serial=1
    assert(replay({m})==1)
    return true
end
if phase=='gain' then
    local u=assert(df.unit.find(assert(tonumber(subject))))
    local initial=#t.state.model.history
    for _,v in ipairs(roster) do
        if v.id~=u.id and trial(u,v,key,true) then
            assert(initial==#t.state.model.history)
            return
        end
    end
    error('No eligible pair for a current gain')
end
local count,rust,high,total=0,0,0,0
local participants={}
for _,u in ipairs(roster) do
    local p=assert(a:profession(u))
    assert(p.profession==df.profession[u.profession] and p.title==native.getProfessionName(u))
    assert(p.histfig_id==u.hist_figure_id and p.tick==frame and p.custom==u.custom_profession)
    local list=assert(a:skills(u))
    local skills=u.status.current_soul.skills
    assert(#list==#skills)
    local best=a:bestSkill(u)
    if best then assert(best.skill==list[1].skill) end
    for _,k in ipairs(skills) do
        local s=a:skill(u,df.job_skill[k.id])
        assert(s.trained and s.level==k.rating and s.rusty==k.rusty and s.experience==k.experience)
        assert(s.effective==native.getEffectiveSkill(u,k.id) and s.total_experience==native.getExperience(u,k.id,true))
        assert(s.level==native.getNominalSkill(u,k.id,false))
        assert(s.tick==frame and s.histfig_id==p.histfig_id and best.level>=s.level)
        count=count+1
        if k.rusty>0 then rust=rust+1 end
        high=math.max(high,s.level)
        if k.rating>df.skill_rating._last_item then assert(not s.rank and not s.next_xp) end
    end
    for _,key in ipairs{'COOK','POETRY','DANCE'} do
        local r=a:skill(u,key)
        if r.level>=2 then
            participants[key]=participants[key] or {}
            table.insert(participants[key],u)
        end
    end
end
assert(a:jobSkill('PrepareMeal')=='COOK')
local candidates=a:workersFor('COOK')
local prior
for _,r in ipairs(candidates) do
    local u=df.unit.find(r.unit_id)
    assert(native.isAdult(u) and native.isValidLabor(u,df.job_skill.attrs[df.job_skill.COOK].labor))
    assert(r.level+r.experience>0 and r.effective==native.getEffectiveSkill(u,df.job_skill.COOK))
    if prior then
        local d=a:skillGap(prior.unit_id,r.unit_id,'COOK')
        assert(prior.effective>=r.effective and d==prior.level-r.level)
    end
    prior=r
end
local id=roster[1].id
local view=aw.show('behavior',tostring(id))
local w=view.subviews.manager
assert(w.item.citizen_id==id and w.subviews.skills.visible)
view:onInput{CUSTOM_CTRL_S=true}
assert(w.scope.skills==id and w.item.id=='profession')
w.query=a:bestSkill(id).skill;w:selectPage(w.page)
local found=false
for _,item in ipairs(w.subviews.list:getChoices()) do if item.item.id=='skill/'..w.query then found=true end end
assert(found)
view:onInput{CUSTOM_CTRL_R=true}
assert(w.scope.skills==id)
view:onInput{CUSTOM_CTRL_G=true}
assert(not w.scope and w.item.citizen_id==id)
view:onInput{LEAVESCREEN=true}
-- Real skill records with in-memory simulated meetings. Never enqueue a line.
for key,group in pairs(participants) do
    local done=false
    for i,u in ipairs(group) do
        for j=i+1,#group do if trial(u,group[j],key) then done=true;break end end
        if done then total=total+1;break end
    end
end
assert(t.status().anvilweave.skill_errors==0 and total>0)
print('PASS occupations, skills, rust, highest, cooks, controlled topics',#roster,count,rust,high,#candidates,total)
