-- Optional DwarfTalk integration. First run after natural offline chatter in
-- a fresh portable QA_ copy. Save, restart and run again with "verify".
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local t=reqscript('dwarf-talk')
local s=t.status()
assert(s.anvilweave.memory and s.anvilweave.memory_errors==0 and s.procedural_failures==0)
assert(s.fortress_dialogue=='offline' and aw.MEMORY_API==1)
local a,b=aw.mod('aw_memory_probe'),aw.mod('aw_memory_reader')
local now=df.global.cur_year*403200+df.global.cur_year_tick
local first,second,expected
if phase=='record' then
    assert(not a:get('checkpoint') and s.anvilweave.memory_writes>0)
    expected=0
    for _,msg in ipairs(t.state.model.history) do
        if msg.kind=='chat' or msg.kind=='comfort' then
            local p,q=msg.participants[1],msg.participants[2]
            local kind=msg.kind=='chat' and 'chat' or msg.procedural.support.mode
            local actor=kind=='chat' and msg.turns[1].speaker_id or kind=='support' and q.id or p.id
            local found=0
            for _,r in ipairs(b:memories(p.id,{source='dwarf_talk',kind=kind,other=q.id})) do
                if r.year==msg.year and r.year_tick==msg.year_tick then
                    assert(r.actor_id==actor and not r.text and not r.name and not r.serial)
                    assert(r.age==now-r.tick and r.other_hf==q.histfig_id)
                    found=found+1
                end
            end
            assert(found==1,'expected one event for each delivered pair')
            expected=expected+1
            first,second=p.id,q.id
        end
    end
    assert(expected==s.anvilweave.memory_writes)
    assert(a:remember(first,'qa_checkpoint',{other=second,value=expected}))
    local _,created=a:remember(first,'qa_checkpoint',{other=second,value=expected})
    assert(created==false and b:forgetMemories(first,'qa_checkpoint')==0)
    a:set('checkpoint',{first=first,second=second,count=expected,tick=now})
elseif phase=='verify' then
    local state=assert(a:get('checkpoint'),'save and restart the same test copy first')
    first,second,expected=state.first,state.second,state.count
    assert(now>=state.tick)
else error('expected record or verify') end
aw.invalidateCache()
local last=b:lastMemory(second,'qa_checkpoint',{source=a.id,other=first,role='target'})
assert(last and last.value==expected and last.other_id==first)
local count,sides=0,0
local samples,focus={}
-- A resident in the journal can be a visitor. The Behavior page and the
-- relationship graph intentionally cover citizens only.
local citizens={}
for _,u in ipairs(a:citizens()) do citizens[u.id]=true end
for _,u in ipairs(df.global.world.units.active) do
    for _,r in ipairs(b:memories(u,{source='dwarf_talk'})) do
        if citizens[u.id] then focus=focus or u.id end
        if r.role=='actor' then
            count=count+1
            if (r.kind=='chat' and r.tag=='conversation' or r.kind=='support' and r.tag=='listener') and
                    r.age>=1200 and r.age<=8400 and
                    citizens[r.actor_id] and citizens[r.target_id] and
                    a:memories(u,{other=r.target_id,source='dwarf_talk',limit=1})[1].tick==r.tick then
                local relation=a:relationship(r.actor_id,r.target_id)
                if relation and not relation.grudge and not relation.reverse_grudge and
                        (relation.score or 0)>-75 and (relation.reverse_score or 0)>-75 then
                    samples[r.kind]=r
                end
            end
        else sides=sides+1 end
    end
end
assert(count==expected and sides==count,'unexpected saved participant totals')
local view=aw.show('behavior',tostring(assert(focus)))
local w=view.subviews.manager
assert(w.item.citizen_id==focus and w.subviews.memory.visible)
view:onInput{CUSTOM_CTRL_M=true}
assert(w.scope.memory==focus and w.item and w.item.detail:find('Source',1,true))
view:onInput{CUSTOM_CTRL_R=true}
assert(w.scope.memory==focus)
view:onInput{CUSTOM_CTRL_G=true}
assert(not w.scope and w.item.citizen_id==focus)
view:onInput{LEAVESCREEN=true}
for kind,sample in pairs(samples) do
    -- A test encounter in memory only. No injection into the queue or history.
    local G=reqscript('internal/dwarf-talk/procedural').procedural
    local function person(id,hf)return {id=id,histfig_id=hf,name='QA',emotion='INTEREST'}end
    local x={kind='chat',key='test_reunion',verified=true,year=df.global.cur_year,year_tick=df.global.cur_year_tick,
        participants={person(sample.target_id,sample.target_hf),person(sample.actor_id,sample.actor_hf)},
        source={method='exact_two_person_socialize',participants_explicit=true,pool_complete=true,
            everyday_sample_tick=now,emotion_link_inferred=true}}
    local message=assert(G.generate(x,{world=save,now=now,relationship=t._anvilweave.relationship,prior=t._anvilweave.prior}))
    assert(message.procedural.everyday.mode=='reunion' and message.procedural.everyday.route==kind)
    assert(message.turns[1].speaker_id==sample.target_id and G.valid(message,save,now))
    local J=reqscript('internal/dwarf-talk/journal').journal
    message.serial=1
    local packed=assert(J.pack({message},save,now,{compact=true,unread={}}))
    local restored=assert(J.restore(packed,save,now)).history[1]
    assert(restored.turns[1].text==message.turns[1].text)
    print('Synthetic reunion after recorded '..kind..' passed. Age '..sample.age..' ticks.')
    for _,turn in ipairs(message.turns) do print(turn.text) end
end
print(('PASS %s, %d delivered pair events, %d perspectives, %d natural reunions, UI and ownership'):format(
    phase,count,count+sides,s.anvilweave.reunions))
