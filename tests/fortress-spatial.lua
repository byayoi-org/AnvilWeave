-- On a paused portable copy run test-copy compare [dwarf-talk], then
-- test-copy start. Run fortress-soak and use test-copy finish after it pauses.
local guard,phase,extra=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.SPATIAL_API==1)
local a,b=aw.mod('aw_space_probe'),aw.mod('aw_space_reader')
local function dist(p,q)
    return math.max(math.abs(p.x-q.x),math.abs(p.y-q.y),math.abs(p.z-q.z))
end
if phase=='finish' then
    local ok,r=a:call(a.id,'results')
    assert(ok and r.enter>0 and r.leave>0 and r.moving>0)
    assert(r.enter==r.enter2 and r.leave==r.leave2 and r.sum==r.sum2 and #aw.performance().failures==0)
    if extra=='dwarf-talk' then
        local t=reqscript('dwarf-talk')
        local s=t.status()
        local stats=s.anvilweave
        assert(stats.spatial and stats.room_errors==0 and s.procedural_failures==0)
        local J=reqscript('internal/dwarf-talk/journal').journal
        local now=df.global.cur_year*403200+df.global.cur_year_tick
        local h,world=t.state.model.history,t.state.store_key
        local packed=assert(J.pack(h,world,now,{compact=true,unread={}}))
        local restored=assert(J.restore(packed,world,now)).history
        assert(#h==#restored)
        local count=0
        for i,m in ipairs(h) do
            local copy=restored[i]
            assert(m.serial==copy.serial and #m.turns==#copy.turns)
            for j,turn in ipairs(m.turns) do assert(copy.turns[j].text==turn.text) end
            if m.template_id=='procedural-everyday-place' then
                local x,y=m.procedural.everyday,copy.procedural.everyday
                assert(x.route==y.route and x.place.id==y.place.id and x.place.distance==y.place.distance)
                print('Natural place dialogue',m.serial,x.route,x.place.id,m.turns[1].text)
                count=count+1
            end
        end
        assert(stats.place_dialogues==count,'Run with a fresh journal')
        print('PASS compact journal',#h,'place chats',count,'room queries',stats.room_queries)
    end
    assert(a:unwatchRange('gate') and b:isListening('unit.range','gate'))
    a:clear()
    b:clear()
    print(('PASS two gate observers each enter=%d leave=%d, moving=%d'):format(r.enter,r.leave,r.moving))
    return
end
local citizens=dfhack.units.getCitizens(true)
local focus=assert(citizens[1])
if phase=='start' then
    local r={enter=0,leave=0,enter2=0,leave2=0,moving=0,sum=0,sum2=0}
    local function verify(e,id)
        assert(e.previous_tick<e.tick and e.center_id==id and e.unit_id~=id)
        assert(e.previous_distance==dist(e.from,e.previous_center) and e.distance==dist(e.to,e.center))
        local inside=e.to.z==e.center.z and e.distance<=e.radius
        local before=e.from.z==e.previous_center.z and e.previous_distance<=e.radius
        assert(e.z_range==0 and inside~=before)
        assert(e.event==(inside and 'range.enter' or 'range.leave'))
        return inside and 'enter' or 'leave'
    end
    local id=focus.id
    local gate={x=focus.pos.x,y=focus.pos.y,z=focus.pos.z}
    local function gate_check(suffix)
        return function(e)
            local key=verify(e)..suffix
            assert(e.key=='gate' and e.radius==4 and dist(gate,e.center)==0 and dist(gate,e.previous_center)==0)
            r[key]=r[key]+1
            r['sum'..suffix]=r['sum'..suffix]+e.tick*e.unit_id
            if suffix=='' then e.to.x=-1;e.center.z=-1 end
        end
    end
    a:watchRange('gate',gate,4,gate_check(''))
    b:watchRange('gate',gate,4,gate_check('2'))
    a:watchRange('moving',id,3,function(e)
        verify(e,id)
        assert(e.key=='moving' and e.radius==3)
        r.moving=r.moving+1
    end)
    a:provide('results',function()return r end)
    print('Ready for crossings',id,gate.x,gate.y,gate.z)
    return
end
assert(phase=='compare')
local samples=aw.behavior().samples
local buildings={}
for _,building in ipairs(df.global.world.buildings.all) do
    if building:getType()~=df.building_type.Civzone then
        buildings[#buildings+1]={b=building,z=building.z,x1=building.x1,y1=building.y1,
            x2=building.x2,y2=building.y2}
    end
end
local locations={}
for _,place in ipairs(df.world_site.find(df.global.plotinfo.site_id).buildings) do
    locations[place.id]=df.abstract_building_type[place:getType()]
end
local function compare(rows,expected)
    local last,previous=-1,-1
    for _,row in ipairs(rows) do
        assert(expected[row.id]==row.distance,'unexpected distance for '..row.id)
        assert(row.distance>last or row.distance==last and row.id>previous)
        last,previous=row.distance,row.id
        expected[row.id]=nil
    end
    assert(not next(expected),'missing result')
    return #rows
end
local n,zone_count,room_count,near,other,hits,shared=0,0,0,0,0,0,0
local active={}
for _,u in ipairs(citizens) do
    local p=u.pos
    local same,above,tile={},{},{}
    for _,v in ipairs(citizens) do
        local d=dist(p,v.pos)
        if u.id<v.id then
            assert(b:distance(u.id,v.id)==d)
            n=n+1
        end
        if d<=5 then
            if p.z==v.pos.z then
                tile[v.id]=d
                if u.id~=v.id then same[v.id]=d end
            end
            if u.id~=v.id and math.abs(p.z-v.pos.z)<=1 then above[v.id]=d end
        end
    end
    near=near+compare(a:nearbyUnits(u.id,5),same)
    other=other+compare(b:nearbyUnits(u,5,{z_range=1}),above)
    compare(a:nearbyUnits(u.pos,5),tile)
    local zones,rooms={},{}
    active[u.id]={}
    for _,z in ipairs(dfhack.buildings.findCivzonesAt(p) or {}) do
        if z.z==p.z and dfhack.buildings.containsTile(z,p.x,p.y) then zones[z.id]=z end
    end
    for _,row in ipairs(a:zonesAt(u)) do
        local z=assert(zones[row.id])
        assert(row.type==df.civzone_type[z.type] and row.active==z.spec_sub_flag.active)
        assert(row.location==locations[z.location_id])
        if row.room then
            rooms[z.id]=true
            if row.active then active[u.id][z.id]=true end
        end
        zones[z.id]=nil
        zone_count=zone_count+1
    end
    assert(not next(zones))
    for _,row in ipairs(b:roomsAt(u.id)) do
        assert(rooms[row.id])
        rooms[row.id]=nil
        room_count=room_count+1
    end
    assert(not next(rooms))
    local expected={}
    for _,t in ipairs(buildings) do
        if t.z==p.z then
            local best=6
            for x=math.max(t.x1,p.x-5),math.min(t.x2,p.x+5) do
                for y=math.max(t.y1,p.y-5),math.min(t.y2,p.y+5) do
                    if dfhack.buildings.containsTile(t.b,x,y) then
                        best=math.min(best,math.max(math.abs(x-p.x),math.abs(y-p.y)))
                    end
                end
            end
            if best<=5 then expected[t.b.id]=best end
        end
    end
    hits=hits+compare(a:nearbyBuildings(u,5),expected)
end
-- Exercise the optional writer in memory only, never feed a scene to the collector.
local tested={}
local function try_room(u,v,kind)
    if extra~='dwarf-talk' or tested[kind] then return end
    local G=reqscript('internal/dwarf-talk/procedural').procedural
    local now=df.global.cur_year*403200+df.global.cur_year_tick
    local function person(unit)
        return {id=unit.id,histfig_id=unit.hist_figure_id,name='QA',emotion='INTEREST'}
    end
    local scene={kind='chat',key='qa_place',verified=true,year=df.global.cur_year,
        year_tick=df.global.cur_year_tick,participants={person(u),person(v)},
        source={method='exact_two_person_socialize',participants_explicit=true,pool_complete=true,
            everyday_sample_tick=now,emotion_link_inferred=true}}
    local m=G.generate(scene,{world=save,now=now,
        relationship=function(x,y) return b:relationship(x,y) end,
        shared_room=function(x,y) return a:sharedRoom(x,y,5) end})
    if m and m.template_id=='procedural-everyday-place' then
        assert(G.valid(m,save,now))
        tested[kind]=true
        print('Controlled place conversation',kind,m.procedural.everyday.route,u.id,v.id)
    end
end
for i,u in ipairs(citizens) do
    for j=i+1,#citizens do
        local v=citizens[j]
        local row,why=b:sharedRoom(u,v,5)
        local count,common=0
        if u.pos.z==v.pos.z and dist(u.pos,v.pos)<=5 then
            for id in pairs(active[u.id]) do
                if active[v.id][id] then count,common=count+1,id end
            end
        end
        if count==1 then
            assert(row and row.id==common and row.distance==dist(u.pos,v.pos))
            shared=shared+1
            try_room(u,v,row.location or row.type)
        else assert(not row and (count==0 or why=='ambiguous')) end
    end
end
assert(extra~='dwarf-talk' or next(tested),'Need an occupied venue with a neutral pair')
assert(aw.behavior().samples==samples)
local view=aw.show('behavior',tostring(focus.id))
local w=view.subviews.manager
for _,key in ipairs{'CUSTOM_CTRL_P','CUSTOM_CTRL_M','SELECT'} do
    view:onInput{[key]=true}
    view:onInput{CUSTOM_CTRL_R=true}
    local id=type(w.scope)=='table' and (w.scope.nearby or w.scope.memory) or w.scope
    assert(id==focus.id)
    view:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and w.item.citizen_id==focus.id)
end
view:onInput{LEAVESCREEN=true}
a:clear()
b:clear()
print(('PASS citizens=%d pairs=%d zones=%d rooms=%d shared=%d same=%d vertical=%d buildings=%d UI OK')
    :format(#citizens,n,zone_count,room_count,shared,near,other,hits))
