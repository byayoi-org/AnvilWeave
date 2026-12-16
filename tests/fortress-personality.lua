-- Run on a paused, portable QA_ copy only. With DwarfTalk installed, pass
-- "test-copy compare dwarf-talk" before the soak and "test-copy journal" after.
local guard,phase,extra=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.PERSONALITY_API==1)
local talk=(extra=='dwarf-talk' or phase=='journal') and reqscript('dwarf-talk')
local bridge=talk and talk._anvilweave
local G=talk and reqscript('internal/dwarf-talk/procedural').procedural
local J=talk and reqscript('internal/dwarf-talk/journal').journal
local now=df.global.cur_year*403200+df.global.cur_year_tick
local key=talk and talk.state.store_key
local function replay(messages)
    local packed=assert(J.pack(messages,key,now,{compact=true,unread={}}))
    local rows=assert(J.restore(packed,key,now+1200)).history
    assert(#messages==#rows)
    local count=0
    for i,m in ipairs(messages) do
        local r=rows[i]
        assert(r.serial==m.serial and #r.turns==#m.turns)
        for j,line in ipairs(r.turns) do assert(line.text==m.turns[j].text) end
        if m.template_id=='procedural-everyday-interest' then
            local x,y=m.procedural.everyday.interest,r.procedural.everyday.interest
            assert(x.form_id==y.form_id and x.kind==y.kind and x.unit_id==r.turns[1].speaker_id)
            assert(G.valid(r,save,now+1200) and not y.label and y.visible and y.opinion=='like')
            count=count+1
            print(phase,m.serial,y.kind,y.unit_id,y.form_id,r.turns[1].text)
        end
    end
    return count
end
if phase=='journal' then
    local state=talk.status()
    local s=state.anvilweave
    local history=talk.state.model.history
    assert(s.personality and s.personality_errors==0 and s.trait_reads>0 and s.preference_reads>0)
    assert(state.procedural_failures==0 and #aw.performance().failures==0)
    local count=replay(history)
    assert(count==s.interest_dialogues,'use a fresh journal')
    print('PASS natural records, interest topics, trait, preference and interest lookups',
        #history,count,s.trait_reads,s.preference_reads,s.interest_reads)
    return
end
assert(phase=='compare')
local a,b=aw.mod('aw_traits_probe'),aw.mod('aw_traits_reader')
local roster=dfhack.units.getCitizens(true)
local traits,invalid,preferences,dislikes,arts=0,0,0,0,0
local S=talk and reqscript('internal/dwarf-talk/social').social
local before=aw.behavior()
local function same(x,y)
    if type(x)~='table' then return x==y end
    if type(y)~='table' then return false end
    for k,v in pairs(x) do if not same(v,y[k]) then return false end end
    for k in pairs(y) do if x[k]==nil then return false end end
    return true
end
local raw=df.global.world.raws
local function identity(p)
    local t=df.unitpref_type[p.type]
    if t=='LikeCreature' or t=='HateCreature' then return raw.creatures.all[p.creature_id].creature_id end
    if t=='LikeItem' then
        local token=df.item_type[p.item_type]
        if p.item_subtype<0 then return token end
        return token..':'..dfhack.items.getSubtypeDef(p.item_type,p.item_subtype).id
    end
    if t=='LikePlant' or t=='LikeTree' then return raw.plants.all[p.plant_id].id end
    if t=='LikeColor' then return raw.descriptors.colors[p.color_id].id end
    if t=='LikeShape' then return raw.descriptors.shapes[p.shape_id].id end
    if t=='LikeMusicalForm' then return tostring(p.musical_form_id) end
    if t=='LikeDanceForm' then return tostring(p.dance_form_id) end
    if t=='LikePoeticForm' then return tostring(p.poetic_form_id) end
    local item=df.item_type[p.item_type]
    if t=='LikeFood' and (item=='FISH' or item=='FISH_RAW' or item=='EGG') then
        return item..':'..raw.creatures.all[p.mattype].creature_id
    end
    return dfhack.matinfo.getToken(p.mattype,p.matindex)
end
local tested={}
local function controlled(u,v)
    local function person(x)return {id=x.id,histfig_id=x.hist_figure_id,name='QA',emotion='INTEREST'} end
    local scene={kind='chat',key='qa_interest',verified=true,year=df.global.cur_year,
        year_tick=df.global.cur_year_tick,participants={person(u),person(v)},
        source={method='exact_two_person_socialize',participants_explicit=true,pool_complete=true,
            everyday_sample_tick=now,emotion_link_inferred=true}}
    -- In memory only. Never enqueue or persist the simulated encounter.
    local m=G.generate(scene,{world=save,now=now,relationship=bridge.relationship,prior=bridge.prior,
        shared_room=bridge.shared_room,pair_needs=bridge.pair_needs,pair_interests=bridge.pair_interests})
    if not m or m.template_id~='procedural-everyday-interest' then return end
    local p=m.procedural.everyday.interest
    if not tested[p.kind] then
        assert(a:likes(p.unit_id,p.kind,tostring(p.form_id)))
        m.serial=1
        assert(replay({m})==1)
        tested[p.kind]=true
    end
end
for i,u in ipairs(roster) do
    local soul=u.status.current_soul
    local p=soul.personality
    local sample=assert(a:personality(u))
    assert(sample.unit_id==u.id and sample.histfig_id==u.hist_figure_id and sample.tick==df.global.world.frame_counter)
    for j=0,#p.traits-1 do
        local token=df.personality_facet_type[j]
        local value,base,change=b:trait(u.id,token)
        local mod=p.temporary_trait_changes and p.temporary_trait_changes.traits[j] or 0
        assert(base==p.traits[j] and base==sample.base[token] and mod==change and mod==sample.modifiers[token])
        assert(sample.traits[token]==value)
        if base+mod<0 or base+mod>100 then assert(not value);invalid=invalid+1
        else assert(value==base+mod) end
        traits=traits+1
    end
    local rows,visible,forms=assert(a:preferences(u)),0,0
    for j=0,#soul.preferences-1 do
        local n=soul.preferences[j]
        if n.flags.visible then
            visible=visible+1
            local r=assert(rows[visible])
            assert(r.index==j and r.unit_id==u.id and r.histfig_id==u.hist_figure_id and r.visible)
            assert(r.type==df.unitpref_type[n.type] and r.token==identity(n))
            if n.type==df.unitpref_type.HateCreature then
                assert(r.opinion=='dislike' and b:dislikes(u,r.kind,r.token));dislikes=dislikes+1
            else assert(r.opinion=='like' and b:likes(u,r.kind,r.token)) end
            if r.form_id then forms=forms+1 end
        end
    end
    assert(visible==#rows and forms==#b:interests(u))
    preferences,arts=preferences+visible,arts+forms
    if S then
        local voice,taste=S.personality(u),S.preferences(u,{})
        assert(same(voice,S.personality(u,bridge.personality)),'voice #'..u.id)
        assert(same(taste,S.preferences(u,{},bridge.preferences)),'taste #'..u.id)
        -- Deny the native fallback its usual data to prove the shared path
        -- can actually supply the same evidence for this unit on its own.
        local stub={id=u.id,hist_figure_id=u.hist_figure_id,status={current_soul={preferences={}}}}
        assert(same(voice,S.personality(stub,bridge.personality)),'shared traits #'..u.id)
        assert(same(taste,S.preferences(stub,{},bridge.preferences)),'shared preferences #'..u.id)
        if not (tested.poetry and tested.dance and tested.music) then controlled(u,roster[i%#roster+1]) end
    end
end
if S then assert(next(tested) and talk.status().anvilweave.personality_errors==0) end
local id=roster[1].id
local v=aw.show('behavior',tostring(id))
local w=v.subviews.manager
assert(w.item.citizen_id==id and w.subviews.personality.visible)
v:onInput{CUSTOM_CTRL_K=true}
assert(w.scope.personality==id and w.item)
w.query='CURIOUS';w:selectPage(w.page)
assert(w.item.id=='trait/CURIOUS')
v:onInput{CUSTOM_CTRL_R=true}
assert(w.scope.personality==id)
v:onInput{CUSTOM_CTRL_G=true}
assert(not w.scope and w.item.citizen_id==id)
v:onInput{LEAVESCREEN=true}
assert(aw.behavior().samples==before.samples)
a:clear();b:clear()
print('PASS citizens, facets, out of range, visible preferences, dislikes, art forms',
    #roster,traits,invalid,preferences,dislikes,arts)
