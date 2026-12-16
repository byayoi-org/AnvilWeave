-- Run in a fresh, paused, disposable QA_ copy with Actions, Walking,
-- DwarfTalk and the demo installed. Pair setup/check with fortress-soak.
local guard,phase,mode=...
assert(not mode or mode=='spread' or mode=='mirror')
local spread=mode and true or nil
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local a,b=aw.mod('aw_rules'),aw.mod('aw_notify')
assert(aw.TRIGGER_API==1 and aw.DISPATCH_API==1)
assert(not spread or aw.SAMPLING_API==1)
if phase=='compare' then
    assert(not aw.profile())
    aw.invalidateCache()
    local directed={}
    for _,s in ipairs(a:unitsWithState()) do
        for _,p in ipairs(a:nearbyUnits(s.id,4)) do
            directed[#directed+1]={s.id,p.id,a:hasRelationship(s.id,p.id,'friend'),
                a:hasRelationship(s.id,p.id,'enemy')}
        end
    end
    local friends,enemies=0,0
    for _,p in ipairs(directed) do
        local full=a:relationship(p[1],p[2])
        assert(p[3]==(full and full.friend or false) and p[4]==(full and full.enemy or false))
        if p[3] then friends=friends+1 end
        if p[4] then enemies=enemies+1 end
    end
    print('PASS directed pair checks, friend, enemy',#directed,friends,enemies)
    return
end
local function inspect()
    local v=aw.show('triggers',a.id)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='triggers' and w.scope==a.id)
    w.query='relation=friend'
    w:selectPage(w.page)
    assert(w.item and w.item.owner==a.id and w.item.title=='company')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item and w.query=='relation=friend' and w.scope==a.id)
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and not w.query)
    v:onInput{LEAVESCREEN=true}
end

if phase=='setup' then
    assert(#aw.triggerStats()==0 and not aw.profile())
    dfhack.run_script('anvilweave-demo','triggers')
    assert(#aw.triggerStats('anvilweave_demo')==1)
    local r={sent=0,received=0,counts={},at={}}
    a:provide('report',function()return r.counts end)
    b:provide('delivery',function()return {sent=r.sent,received=r.received} end)
    b:listen(a.id,'candidate','receive',function(e,sender)
        assert(sender==a.id and e.event=='unit.trigger' and e.source=='sample')
        assert(e.tick<df.global.world.frame_counter)
        r.received=r.received+1
    end)
    local function observe(e)
        assert(e.tick==df.global.world.frame_counter and e.duration==e.tick-e.since)
        local k=e.key
        r.counts[k]=(r.counts[k] or 0)+1
        if k=='company' then
            assert(e.partner_id and e.distance<=4 and e.duration>=30)
            assert(a:hasRelationship(e.unit_id,e.partner_id,'friend'))
            assert(a:distance(e.unit_id,e.partner_id)==e.distance)
            local at=r.at[e.unit_id]
            assert(not at or e.tick-at>=300)
            r.at[e.unit_id]=e.tick
            assert(a:post('candidate',e,{priority=2,ttl=60}))
            r.sent=r.sent+1
        elseif k=='support' then
            assert(e.stress_gain>=1 and e.duration>=60 and #a:nearbyUnits(e.unit_id,3)==0)
        elseif k=='lesson' then
            assert(a:skill(e.unit_id,'COOK').level>=6 and a:skill(e.partner_id,'COOK').level<=2)
        end
    end
    local company={near={radius=4,relation='friend'},hold=30,cooldown=300,spread=spread}
    a:trigger('company',company,observe)
    if mode=='mirror' then
        b:trigger('same',company,function(e)
            assert(e.key=='same' and a:hasRelationship(e.unit_id,e.partner_id,'friend'))
        end)
    end
    a:trigger('support',{alone=3,stress_gain=1,hold=60,spread=spread},observe)
    a:trigger('lesson',{working=true,job='PrepareMeal',skill={name='COOK',min=6},spread=spread,
        near={radius=4,working=true,job='PrepareMeal',skill={name='COOK',max=2}}},observe)
    inspect()
    print('PASS rule registration and UI',#aw.triggerStats(),#a:unitsWithState())
    return
end
assert(phase=='check' and not aw.profile() and #aw.performance().failures==0)
inspect()
if spread then
    local company,mirror
    for _,s in ipairs(aw.performance().triggers) do
        local c=s.cost
        if s.owner==a.id or s.owner==b.id or s.owner=='anvilweave_demo' then
            assert(s.spread and s.parts>1 and c.timed>0 and c.timed==c.batches)
            assert(c.checked==c.evaluated+c.reused)
            print(('%s parts=%d timed=%d checks=%d reused=%d ms=%.1f peak=%.1f slow=%d'):format(
                s.key,s.parts,c.timed,c.checked,c.reused,c.total_ms,c.peak_ms,c.slow))
            if s.key=='company' then company=s elseif s.key=='same' then mirror=s end
        end
    end
    if mode=='mirror' then
        assert(mirror.fired==company.fired and mirror.matched==company.matched)
        assert(mirror.cost.checked==company.cost.checked)
        assert(mirror.cost.reused+company.cost.reused==company.cost.checked)
        assert(mirror.cost.evaluated+company.cost.evaluated==company.cost.checked)
    end
end
local ok,counts=a:call(a.id,'report')
assert(ok and counts.company and #aw.triggerStats(a.id)==3)
for _,s in ipairs(aw.triggerStats(a.id)) do
    assert(s.fired==(counts[s.key] or 0) and s.matched==s.waiting+s.cooling+s.latched)
    print('PASS rule, fired, matching',s.key,s.fired,s.matched)
end
local ok2,d=a:call(b.id,'delivery')
local q=aw.dispatchStats(a.id).pending
assert(ok2 and d.sent==counts.company and d.received>0 and d.received+#q==d.sent)
for _,row in ipairs(q) do assert(row.topic=='candidate' and row.age==0) end
print('PASS sent, received, pending, demo hints',d.sent,d.received,#q,
    aw.triggerStats('anvilweave_demo')[1].fired)
dfhack.run_script('anvilweave-demo','untrigger')
a:clear()
b:clear()
assert(#aw.triggerStats()==0 and aw.behavior().interval==3)
print('PASS trigger cleanup, other mods still sampling')
