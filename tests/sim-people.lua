-- Synthetic native vectors use zero-based indexes and never return default
-- records for invalid indexes. Drive the public wrapper through a real Client.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local h=boot('mod/anvilweave')
local g=getmetatable(h.aw).__index
local df,dfhack=g.df,g.dfhack
local function vec(...)
    local n=select('#',...)
    local t={}
    for i=1,n do t[i-1]=select(i,...) end
    return setmetatable(t,{__len=function() return n end,
        __index=function(_,k) error('bad native index '..tostring(k)) end})
end
local function enum(...)
    local r={}
    for i,v in ipairs({...}) do r[v]=i-1;r[i-1]=v end
    return r
end
local function version() return '53.18' end
dfhack.getDFVersion=version
dfhack.getDFHackVersion=function() return '53.18-r1' end
dfhack.getOSType=function() return 'win64' end
local world=df.global.world
world.frame_counter=100
df.need_type=enum('Socialize','MakeMerry')
df.emotion_type=enum('HAPPINESS','SADNESS')
df.emotion_type.attrs={[0]={divider=-2},[1]={divider=4}}
df.unit_thought_type=enum('WitnessDeath','Death','MadeFriend')
local function emotion(kind,thought,recalled)
    return {type=kind,thought=thought,subthought=51,year=103,year_tick=44,
        strength=40,severity=10,flags={remembered_shortterm=recalled,
        remembered_longterm=false,remembered_reflected_on=false}}
end
local happy,sad=emotion(0,2,true),emotion(1,0,false)
local need={id=0,need_level=5,focus_level=-4,deity_id=-1}
local p={stress=341,longterm_stress=45,emotions=vec(happy,sad),needs=vec(need),
    memories={core_memories=vec({memory=emotion(1,1,false),changed_facet=0}),
    longterm=vec(happy),shortterm=vec({type=-1})}}
local u={id=7,hist_figure_id=98,birth_year=82,birth_time=23,status={current_soul={personality=p}},
    flags2={vision_good=false},counters={pain=5,unconscious=0},counters2={fever=0,paralysis=0},
    status2={limbs_stand_count=1,limbs_stand_max=2},body={blood_count=300,blood_max=400,
    wounds=vec({id=4,age=56,syndrome_id=-1,flags={diagnosed=true},parts=vec({body_part_id=0,bleeding=31})}),
    body_plan={body_parts=vec({token='FOOT',con_part_id=-1})},
    components={body_part_status=vec({missing=false,bone_damage=true})}},
    syndromes={active=vec({type=55,year=102,year_time=42,ticks=13})},
    health={flags={needs_healthcare=true,rq_surgery=false},op_history=vec({job_type=0,doctor_id=17,year=102})},
    burrows=vec(6),inactive_burrows=vec(18)}
dfhack.units={isCitizen=function() return true end,isVisible=function() return true end,
    getStressCategory=function() return 2 end}
df.unit={find=function(n) if n==7 then return u end end}
local burrow={id=6,name='active',flags={suspended=false,limit_workshops=true},units=vec(7),block_x=vec(7,8)}
local suspended={id=18,name='off',flags={suspended=true,limit_workshops=false},units=vec(7),block_x=vec(9)}
df.global.plotinfo={site_id=4,burrows={list=vec(suspended,burrow)}}
df.burrow={find=function(n) if n==6 then return burrow elseif n==18 then return suspended end end}
dfhack.burrows={isAssignedTile=function(b,pos) return b==suspended or pos.x==3 end}
local function pos(x) return {x=x,y=2,z=1} end
df.tile_traffic=enum('Normal','Low','High','Restricted')
local designation={hidden=false,traffic=3}
dfhack.maps={isValidTilePos=function(x) return x<16 end,isTileVisible=function(x) return x~=4 end,
    getTileBlock=function() return {designation={[3]={[2]=designation}}} end}
df.abstract_building_type=enum('HOSPITAL','TEMPLE')
local hospital={id=11,getType=function() return 0 end,flags={VISITORS_ALLOWED=true},
    contents={building_ids=vec(30),count_thread=23,desired_thread=56,need_more={thread=true}}}
dfhack.world.getCurrentSite=function() return {id=4,buildings=vec(hospital)} end
df.building_type=enum('Civzone')
df.civzone_type=enum('Bedroom','Pen')
local function zone(n,kind)
    return {id=n,type=kind,getType=function() return 0 end,spec_sub_flag={active=true},
        site_id=4,location_id=11,assigned_units=vec(7),assigned_unit_id=7,x1=1,x2=2,y1=1,y2=2,z=1}
end
local bedroom,pen=zone(30,0),zone(31,1)
world.buildings={other={ACTIVITY_ZONE=vec(bedroom,pen)}}
df.building={find=function(n) if n==30 then return bedroom elseif n==31 then return pen end end}
df.announcement_type=enum('COMBAT_DODGE','CANCEL_JOB','CITIZEN_DEATH')
local first={type=0,id=7,year=100,time=8,text='dodges',pos=pos(4),speaker_id=-1}
local second={type=1,id=11,year=103,time=7,text='cancels',pos=pos(3),speaker_id=7}
world.status={reports=vec(first,second),announcements=vec(second)}
df.job_type=enum('Surgery','ConstructBuilding')
df.general_ref_type=enum('UNIT_PATIENT')
dfhack.job={getWorker=function() return {id=8} end}
local job={id=90,flags={suspend=false},job_type=0,general_refs=vec({getType=function()return 0 end,unit_id=7})}
world.jobs={list={next={item={id=81,job_type=1},next={item=job}}}}
h.enter({})
local m=h.aw.mod('people_probe',1)
local other=h.aw.mod('other_probe',1)
local emotions=assert(m:unitEmotions(7,{limit=1}))
assert(emotions.rows[1].incident_id==51 and emotions.rows[1].valence=='negative'
    and emotions.rows[1].link_confidence=='inferred' and emotions.next_offset==1)
emotions.rows[1].flags.remembered_longterm=true
assert(not sad.flags.remembered_longterm and #m:unitThoughts(7).rows==1)
local memories=assert(m:unitMemories(7))
assert(memories.total==3 and #memories.rows==2 and memories.rows[1].related_histfig_id==51)
assert(memories.rows[1].source=='core_memories' and memories.rows[2].valence=='positive')
local bank=p.memories
p.memories=nil
assert(select(2,m:unitMemories(7))=='memory_unavailable')
assert(m:unitEmotions(7).total==2)
p.memories={longterm=vec()}
assert(select(2,m:unitMemories(7))=='memory_unavailable')
p.memories=bank
assert(m:unitStressFactors(7).delta==nil)
assert(m:unitNeedStatus(7).entries[1].observed_span==0)
p.stress=367
world.frame_counter=149
assert(m:unitStressFactors(7).delta==26 and not other:unitStressFactors(7).delta)
local status=m:unitNeedStatus(7)
assert(status.entries[1].observed_span==49 and status.entries[1].duration_confidence=='unknown')
u.hist_figure_id=99
world.frame_counter=159
assert(m:unitNeedStatus(7).entries[1].observed_span==0)
assert(m:unitStressFactors(7).delta==nil)
world.frame_counter=5
assert(m:unitStressFactors(7).delta==nil)
assert(#m:burrows().rows==2 and m:burrowInfo(6,pos(3)).contains)
assert(m:unitBurrows(7).rows[2].suspended and m:unitRestrictions(7,pos(3)).within)
assert(m:unitRestrictions(7,pos(2)).within==false)
assert(m:unitRestrictions(7,pos(2),{limit=1}).within==nil)
burrow.flags.suspended=true
assert(not m:unitRestrictions(7,pos(2)).complete)
burrow.flags.suspended=false
assert(#m:zones({location_id=11,type='Pen'}).rows==1)
assert(m:zoneInfo(30).location.type=='HOSPITAL' and m:roomInfo(30).owner_unit_id==7)
assert(select(2,m:roomInfo(31))=='not_room')
assert(m:locations().rows[1].flags.VISITORS_ALLOWED and m:hospitalStatus(11).resources.thread.count==23)
assert(m:trafficInfo(pos(3)).restricted and m:trafficInfo(pos(3)).passability=='unknown')
assert(select(2,m:trafficInfo(pos(4)))=='hidden_tile')
designation.hidden=true
assert(not m:trafficInfo(pos(3)))
designation.hidden=false
assert(m:combatReports().rows[1].id==7 and not m:combatReports().rows[1].pos)
assert(m:announcements().rows[1].category=='job_cancelled')
assert(m:gameReports({after_id=7}).rows[1].id==11)
assert(select(2,m:gameReports({limit=0}))=='invalid_query')
local large={}
for i=1,280 do large[i]={type=1,id=i,text='cancel'} end
large[1].type=0
world.status.reports=vec(table.unpack(large))
world.frame_counter=6
local scan=m:combatReports()
assert(not scan.done and scan.next_offset==256 and scan.scanned==256 and #scan.rows==0)
local tail=m:combatReports({offset=scan.next_offset})
assert(tail.rows[1].id==1 and tail.done and tail.complete and not tail.full)
assert(scan.last==tail.previous and scan.size==tail.size and scan.size==280)
local tiny=m:combatReports({scan_budget=2})
assert(tiny.scanned==2 and tiny.last==279 and tiny.next_offset==2)
assert(select(2,m:gameReports({scan_budget=0}))=='invalid_query')
assert(m:gameReports({offset=281}).shifted)
local snap=assert(m:createSnapshot{zones=true,burrows=true,locations=true,budget=1})
for _=1,6 do
    if snap.done then break end
    snap=assert(m:continueSnapshot(snap.revision))
end
assert(snap.done and snap.complete and snap.sections.zones.count==2)
world.status.reports=vec(first,second)
local stream=assert(m:createSnapshot{reports=true,budget=1})
assert(not stream.done and stream.sections.reports.scanned==1)
-- The previous boundary changed but length did not. No deletion may be inferred.
world.status.reports=vec(first,{type=2,id=23,text='different'})
stream=assert(m:continueSnapshot(stream.revision))
assert(stream.done and not stream.complete and stream.sections.reports.reason=='source_changed')
assert(m:cancelSnapshot(stream.revision))
assert(m:unitHealth(7).syndromes[1].type_id==55 and m:unitHealth(7).blood_count==300)
assert(m:unitWounds(7).rows[1].parts[1].bleeding==31)
assert(m:unitBodyParts(7).rows[1].flags.bone_damage)
assert(m:unitMedicalNeeds(7).flags.rq_surgery==false and m:unitMedicalNeeds(7).history[1].doctor_id==17)
assert(m:medicalJobs({patient_id=7}).rows[1].worker_id==8 and #m:medicalJobs({patient_id=3}).rows==0)
assert(select(2,m:unitHealth(100))=='unit_unavailable')
u.health=nil
world.frame_counter=7
assert(select(2,m:unitMedicalNeeds(7))=='no_medical_record')

-- Drive real AW one-shot scheduling without starting any native clocks.
local timers,serial={},0
function dfhack.timeout(n,unit,fn)
    serial=serial+1
    timers[serial]={n=n,unit=unit,fn=fn}
    return serial
end
function dfhack.timeout_active(k)
    assert(timers[k])
    timers[k]=nil
end
local function pump(unit)
    local n,entry=next(timers)
    assert(n and not next(timers,n) and entry.unit==unit,'unexpected scheduled work')
    timers[n]=nil
    if unit=='ticks' then world.frame_counter=world.frame_counter+entry.n end
    entry.fn()
end
local function poll()
    pump('ticks')
    pump('frames')
end
local function message(n)
    return {id=n,type=2,year=103,time=n+7,text='event',repeat_count=1}
end
local events={}
second.repeat_count=1
world.status.reports=vec(first,second)
assert(m:onGameReport('native',{limit=2},function(row) events[#events+1]=row end))
poll()
assert(#events==0,'initial history was replayed')
second.repeat_count=2
poll()
assert(#events==1 and events[1].id==11 and events[1].repeated==true and events[1].repeat_count==2)
events[1].repeat_count=88
poll()
assert(#events==1 and second.repeat_count==2)
-- Three additions, two visible slots. Deliver only the sampled tail in order.
world.status.reports=vec(first,second,message(12),message(13),message(14))
poll()
assert(#events==3 and events[2].id==13 and events[3].id==14 and events[2].may_have_missed)
assert(m:offGameReport('native') and next(timers)==nil)
local notice
assert(m:onAnnouncement('cancel',{category='death'},function(row)
    notice=row
    assert(m:offAnnouncement('cancel'))
end))
world.status.announcements=vec(second,message(21),message(22))
poll()
assert(notice and notice.id==21 and next(timers)==nil)

local batch={}
for i=1,18 do batch[i]=message(i) end
world.status.reports=vec(table.unpack(batch))
assert(m:subscribeHistory('events',{reports=true,capacity=2,interval=20,budget=32}))
pump('frames')
local history=m:exportHistory('events')
local summary=history.rows[1].events
assert(#summary==16 and summary[1].id==18 and summary[16].id==3)
assert(summary[1].type=='CITIZEN_DEATH' and summary[1].category=='death'
    and summary[1].year==103 and summary[1].tick==25 and summary[1].repeat_count==1)
assert(not summary[1].text,'raw message retained in aggregate history')
summary[1].id=0
assert(m:exportHistory('events').rows[1].events[1].id==18)
poll()
poll()
history=m:exportHistory('events')
assert(#history.rows==2 and history.dropped==1)
assert(m:unsubscribeHistory('events') and next(timers)==nil)
assert(select(2,m:exportHistory('events'))=='history_not_found')

-- Unload with a live timer. No old call may reach the next map.
assert(m:onGameReport('pending',function() error('stale callback') end))
local stale=assert(timers[serial]).fn
h.leave()
assert(next(timers)==nil)
assert(not m:unitHealth(7))
h.enter({})
stale()
assert(next(timers)==nil)
local reloaded=h.aw.mod('people_probe',1)
assert(reloaded:unitStressFactors(7).delta==nil)
h.leave()
assert(h.writes==0)
print('PASS native people, stress snapshots, locations, burrow restrictions, reports, treatment, reload')
