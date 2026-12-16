-- Run on a fresh disposable portable copy. Compare before and after the
-- four-mod soak, with "start" and "finish" around the unpaused period.
local guard,phase,extra=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.NEEDS_API==1)
local a,b=aw.mod('aw_need_probe'),aw.mod('aw_need_reader')
local limits={hunger=28000,thirst=14000,fatigue=30000,exhaustion=500,
    stress=100,social=1000,entertainment=1000}
local keys={'hunger','thirst','fatigue','exhaustion','stress','social','entertainment'}
if phase=='start' then
    local tally={}
    for _,k in ipairs(keys) do
        local threshold=limits[k]
        local r={high=0,recovered=0,peak=0}
        tally[k]=r
        a:watchNeed(k,k,threshold,function(e)
            local unit=df.unit.find(e.unit_id)
            assert(e.need==k and e.threshold==threshold and unit.hist_figure_id==e.histfig_id)
            assert(e.tick-e.previous_tick==30 and b:need(unit,k)==e.value)
            if e.event=='need.high' then
                assert(e.previous_value<threshold and e.value>=threshold)
                r.high=r.high+1
            else
                assert(e.event=='need.recovered' and e.previous_value>=threshold and e.value<threshold)
                r.recovered=r.recovered+1
                r.peak=math.max(r.peak,e.previous_value)
            end
            e.value=-1
        end)
    end
    tally.other=0
    b:watchNeed('thirst','thirst',limits.thirst,function(e)
        assert(e.value>=0 and e.value==df.unit.find(e.unit_id).counters2.thirst_timer)
        tally.other=tally.other+1
    end)
    a:provide('needs_result',function()return tally end)
    print('Ready for seven readings and duplicate thirst watch')
    return
elseif phase=='finish' then
    local ok,r=a:call(a.id,'needs_result')
    assert(ok and #aw.performance().failures==0)
    local high,low=0,0
    for _,k in ipairs(keys) do
        assert(a:isListening('unit.need',k))
        high,low=high+r[k].high,low+r[k].recovered
        print(k,r[k].high,r[k].recovered,r[k].peak)
    end
    assert(high>0 and low>0 and r.other==r.thirst.high+r.thirst.recovered and r.other>0)
    if extra=='dwarf-talk' then
        local t=reqscript('dwarf-talk')
        local status=t.status()
        local stats=status.anvilweave
        assert(stats.needs and stats.need_errors==0 and stats.need_queries>0 and status.procedural_failures==0)
        local J=reqscript('internal/dwarf-talk/journal').journal
        local P=reqscript('internal/dwarf-talk/presentation').presentation
        local history,key=t.state.model.history,t.state.store_key
        local now=df.global.cur_year*403200+df.global.cur_year_tick
        local packed=assert(J.pack(history,key,now,{compact=true,unread={}}))
        local restored=assert(J.restore(packed,key,now)).history
        local found=0
        assert(#history==#restored)
        for i,m in ipairs(history) do
            local copy=restored[i]
            assert(m.serial==copy.serial and #m.turns==#copy.turns)
            for j,line in ipairs(m.turns) do assert(line.text==copy.turns[j].text) end
            if m.template_id=='procedural-everyday-condition' then
                local x,y=m.procedural.everyday.condition,copy.procedural.everyday.condition
                assert(x.unit_id==copy.turns[1].speaker_id and x.kind==y.kind and x.value==y.value)
                assert(table.concat(P.details(copy,{},100,true),' '):find('AnvilWeave recorded'))
                found=found+1
                print(m.serial,x.kind,x.value,copy.turns[1].text)
            end
        end
        assert(found==stats.need_dialogues,'use an empty journal for this test')
        print('PASS dialogue queries, messages, natural need chats',stats.need_queries,#history,found)
    end
    assert(a:unwatchNeed('thirst') and b:isListening('unit.need','thirst'))
    a:clear();b:clear()
    print('PASS high, recovered, duplicate watch',high,low,r.other)
    return
end
assert(phase=='compare')
local roster=dfhack.units.getCitizens(true)
local now=df.global.cur_year*403200+df.global.cur_year_tick
local total,present,shared=0,0,{}
local N=extra=='dwarf-talk' and reqscript('internal/dwarf-talk/needs').needs
local before=aw.behavior()
for _,u in ipairs(roster) do
    local s=a:needs(u.id)
    assert(s.unit_id==u.id and s.histfig_id==u.hist_figure_id and s.tick==df.global.world.frame_counter)
    local c=u.counters2
    local expected={hunger=c.hunger_timer,thirst=c.thirst_timer,fatigue=c.sleepiness_timer,exhaustion=c.exhaustion}
    local soul=u.status.current_soul
    if soul then
        local p=soul.personality
        expected.stress=p.stress
        assert(s.stress_category==dfhack.units.getStressCategory(u))
        if #p.needs<=128 then
            assert(#s.entries==#p.needs)
            local count={}
            for i=0,#p.needs-1 do
                local n,e=p.needs[i],s.entries[i+1]
                assert(e.index==i and n.id==e.id and df.need_type[n.id]==e.token and
                    n.need_level==e.need_level and n.focus_level==e.focus_level and n.deity_id==e.deity_id)
                local k=n.id==df.need_type.Socialize and 'social' or n.id==df.need_type.MakeMerry and 'entertainment'
                if k then
                    count[k]=(count[k] or 0)+1
                    if count[k]==1 and n.need_level>0 then expected[k]=math.max(0,-n.focus_level)
                    else expected[k]=nil end
                end
                total=total+1
            end
        else assert(not s.entries) end
    else assert(not s.entries) end
    for _,key in ipairs(keys) do
        assert(s[key]==expected[key] and b:need(u,key)==expected[key],key..' #'..u.id)
        if s[key]~=nil then present=present+1 end
    end
    if N then
        local x=N.collect(u,df.need_type,now)
        local y=N.collect(u,df.need_type,now,shared,function(id)return b:needs(id)end)
        assert((x==nil)==(y==nil))
        if x then
            assert(#x.entries==#y.entries)
            for i,e in ipairs(x.entries) do
                for k,v in pairs(e) do assert(y.entries[i][k]==v) end
            end
        end
    end
end
assert(not N or shared.shared>0)
if N then
    -- Use the actual adapter in a controlled encounter. Only its query
    -- counters advance. Never insert a synthetic conversation into history.
    local G=reqscript('internal/dwarf-talk/procedural').procedural
    local J=reqscript('internal/dwarf-talk/journal').journal
    local talk=reqscript('dwarf-talk')
    local bridge=talk._anvilweave
    local key=talk.state.store_key
    local function person(u)
        return {id=u.id,histfig_id=u.hist_figure_id,name='QA',emotion='INTEREST'}
    end
    local function simulate(u,v)
        local scene={kind='chat',key='qa_needs',verified=true,year=df.global.cur_year,
            year_tick=df.global.cur_year_tick,participants={person(u),person(v)},
            source={method='exact_two_person_socialize',participants_explicit=true,pool_complete=true,
                everyday_sample_tick=now,emotion_link_inferred=true}}
        return G.generate(scene,{world=save,now=now,relationship=bridge.relationship,prior=bridge.prior,
            shared_room=bridge.shared_room,pair_needs=bridge.pair_needs})
    end
    local tested={}
    for _,u in ipairs(roster) do
        local s=a:needs(u.id)
        local k=s.fatigue>=50000 and 'fatigue' or s.thirst>=20000 and 'thirst' or
            s.hunger>=40000 and 'hunger' or (s.entertainment or 0)>=1000 and 'entertainment'
        if k and not tested[k] then
            for _,v in ipairs(roster) do
                if u.id~=v.id then
                    local msg=simulate(u,v)
                    if msg and msg.template_id=='procedural-everyday-condition' and msg.turns[1].speaker_id==u.id then
                        local proof=msg.procedural.everyday.condition
                        assert(proof.kind==k and proof.value==s[k] and G.valid(msg,save,now))
                        msg.serial=1
                        local packed=assert(J.pack({msg},key,now,{compact=true,unread={}}))
                        local copy=assert(J.restore(packed,key,now+1200)).history[1]
                        assert(copy and G.valid(copy,save,now+1200) and copy.turns[1].text==msg.turns[1].text)
                        assert(copy.procedural.everyday.condition.value==s[k])
                        tested[k]=true
                        print('Controlled pair',k,u.id,v.id,s[k],msg.turns[1].text)
                        break
                    end
                end
            end
        end
    end
    assert(next(tested),'need an eligible citizen and a compatible partner')
end
local id=roster[1].id
local view=aw.show('behavior',tostring(id))
local w=view.subviews.manager
assert(w.item.citizen_id==id and w.subviews.needs.visible)
view:onInput{CUSTOM_CTRL_N=true}
assert(w.scope.needs==id and w.item.id=='need/hunger')
view:onInput{CUSTOM_CTRL_R=true}
assert(w.scope.needs==id)
view:onInput{CUSTOM_CTRL_G=true}
assert(w.item.citizen_id==id and not w.scope)
view:onInput{LEAVESCREEN=true}
assert(before.samples==aw.behavior().samples)
print('PASS citizens, raw entries, values, absent, shared reads',#roster,total,present,#roster*7-present,shared.shared)
