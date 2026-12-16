-- Disposable, paused QA_ copy only. Pair setup/check with fortress-soak.lua.
-- Uses real participants but does not inject a line or move any citizen.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local t=reqscript('dwarf-talk')
assert(aw.INTERACTION_API==1 and t.status().anvilweave.interactions)
local a,b=aw.mod('aw_actor'),aw.mod('aw_monitor')
local function check_ui()
    local v=aw.show('interactions',b.id)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='interactions' and w.scope==b.id)
    w.query='busy'
    w:selectPage(w.page)
    assert(w.item and w.item.owner==b.id and w.item.detail:find(a.id,1,true))
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item and w.query=='busy' and w.scope==b.id)
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and not w.query)
    v:onInput{LEAVESCREEN=true}
end

local function sample_group()
    local function available(id)
        local u=df.unit.find(id)
        return u and u.hist_figure_id>=0 and dfhack.units.isActive(u)
            and dfhack.units.isCitizen(u) and u.counters.unconscious==0
    end
    for _,s in ipairs(a:unitsWithState()) do
        if available(s.id) then
            local ids={s.id}
            for _,row in ipairs(a:nearbyUnits(s.id,2)) do
                if available(row.id) then
                    ids[#ids+1]=row.id
                    if #ids==4 then return ids end
                end
            end
        end
    end
    error('need four awake nearby citizens')
end
if phase=='setup' then
    assert(#aw.interactions().active==0 and not aw.profile())
    local roster=sample_group()
    local four=table.remove(roster)
    local policy=assert(t._anvilweave.dispatch_policy())
    local group=assert(a:interact('probe',roster))
    local ok,why,busy,owner=b:interact('overlap',{four,roster[2]})
    assert(not ok and why=='busy' and busy==roster[2] and owner==a.id)
    assert(not a:isInteracting(four) and not b:cancelInteraction(group))
    assert(policy.busy({{id=four},{id=busy}}))
    check_ui()
    assert(a:finishInteraction(group) and not policy.busy({{id=busy}}))
    assert(b:interact('released',{four,busy}))
    b:clear()
    assert(#aw.interactions().active==0 and a:holder('dwarf.pose')=='dwarf_actions_playtest')
    print('PASS live three-person group, contention, no partial reservation, DwarfTalk wait and release, UI')
    local claims={}
    local results={starts=0,ends=0,dialogues=0,lines=0,held=0,greetings=0,comfort=0,lesson=0,tavern=0,
        completed=0,separated=0,initial=t.status().history}
    b:provide('results',function()return results end)
    b:on('interaction.start','audit',function(e)
        assert(not e.text and not e.turns and not e.ai and #e.participant_ids>=2)
        for i,id in ipairs(e.participant_ids) do
            local occupied,who,serial=b:isInteracting(id)
            assert(occupied and serial==e.id and who==e.owner and not claims[id])
            assert(df.unit.find(id).hist_figure_id==e.histfig_ids[i])
            claims[id]=e.id
        end
        results.starts=results.starts+1
        if e.owner=='dwarf_talk' then
            assert(e.kind=='dialogue' and e.duration==30)
            results.dialogues=results.dialogues+1
        elseif e.kind=='greeting' then results.greetings=results.greetings+1
        else
            if e.kind=='tavern' then assert(#e.participant_ids>=3) end
            results[e.kind]=results[e.kind]+1
        end
    end)
    b:on('interaction.end','audit',function(e)
        for _,id in ipairs(e.participant_ids) do
            assert(not b:isInteracting(id) and claims[id]==e.id)
            claims[id]=nil
        end
        results.ends=results.ends+1
        if e.reason=='completed' then results.completed=results.completed+1
        elseif e.reason=='out_of_range' then results.separated=results.separated+1 end
    end)
    b:listen('dwarf_talk','dialogue.delivered','line',function(e)
        assert(not e.text and not e.turns)
        results.lines=results.lines+1
        for _,id in ipairs(e.participant_ids) do
            local occupied,who=b:isInteracting(id)
            if occupied then assert(who=='dwarf_talk') end
        end
        if e.participant_ids[1] and b:isInteracting(e.participant_ids[1]) then
            results.held=results.held+1
        end
    end)
    dfhack.run_script('anvilweave-demo','interactions')
    assert(#aw.triggerStats('anvilweave_demo')==4)
    return
end
assert(phase=='check' and not aw.profile())
local ok,r=b:call(b.id,'results')
local s=t.status()
local h=s.anvilweave
assert(ok and #aw.performance().failures==0 and r.starts>0 and r.greetings>0)
assert(r.starts-r.ends==#aw.interactions().active and h.interaction_errors==0)
assert(r.dialogues==r.held and r.dialogues==h.interaction_starts)
assert(r.lines==s.history-r.initial and r.lines>0)
print('PASS starts, ends, completed, separated',r.starts,r.ends,r.completed,r.separated)
print('PASS greetings, comfort, lesson, tavern',r.greetings,r.comfort,r.lesson,r.tavern)
print('PASS lines, DwarfTalk reservations, skipped',r.lines,r.dialogues,h.interaction_skips)
dfhack.run_script('anvilweave-demo','uninteract')
assert(#aw.interactions('anvilweave_demo').active==0 and #aw.triggerStats('anvilweave_demo')==0)
assert(a:holder('dwarf.pose')=='dwarf_actions_playtest' and a:holder('dwarf.smooth_movement')=='dwarf_actions_playtest')
assert(#aw.performance().failures==0)
a:clear()
b:clear()
print('PASS cleanup and renderer ownership')
