-- Run paused on a disposable, populated portable QA_ fortress.
-- Pass "dwarf-talk" as a second argument to compare DwarfTalk 0.71, too.
local guard,compare=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.RELATIONSHIP_API==1 and not reqscript('internal/anvilweave/manager').view)
local a,b=aw.mod('aw_graph_a'),aw.mod('aw_graph_b')
local before=aw.behavior()
local roster=a:citizens()
local seen,counts,focus={},{}
local kinds={'mother','father','child','sibling','spouse','lover','friend','enemy','recent','family','partner'}
local function native_contact(u,v,age)
    local profile=df.historical_figure.find(u.hist_figure_id).info.relationships
    local n=0
    for _,item in ipairs(profile.hf_visual) do
        if item.histfig_id==v.hist_figure_id then
            local delta=(df.global.cur_year-item.last_meet_year)*403200+
                df.global.cur_year_tick-item.last_meet_season_tick
            assert(item.meet_count>0 and delta==age)
            n=n+1
        end
    end
    assert(n==1)
end
for _,u in ipairs(roster) do
    local selected={}
    local last=-1
    for _,r in ipairs(a:relationships(u)) do
        assert(r.source_id==u.id and r.unit_id~=u.id and r.unit_id>last)
        local v=b:unit(r.unit_id)
        local reverse=b:relationship(v,u)
        assert(reverse and reverse.score==r.reverse_score and reverse.reverse_score==r.score)
        for _,key in ipairs{'friend','enemy','partner','lover','spouse','sibling','family','recent'} do
            assert(r[key]==reverse[key],key)
        end
        assert(r.child==(reverse.mother or reverse.father))
        if r.spouse then assert(v.relationship_ids.Spouse==u.id and u.relationship_ids.Spouse==v.id) end
        if r.recent then
            assert(r.contact_age>=0 and r.contact_age<=1200)
            native_contact(u,v,r.contact_age)
            native_contact(v,u,r.contact_age)
        end
        if r.friend then assert(r.score>=50 and r.reverse_score>=50) end
        for _,key in ipairs(kinds) do
            if r[key] then counts[key]=(counts[key] or 0)+1 end
        end
        selected[r.unit_id]=r
        last=r.unit_id
        if not focus and r.friend then focus=u.id end
    end
    seen[u.id]=selected
    for _,key in ipairs(kinds) do
        local expected,matched=0,0
        for _,r in pairs(selected) do if r[key] then expected=expected+1 end end
        local prior=-1
        for _,r in ipairs(b:relationships(u.id,key)) do
            assert(selected[r.unit_id][key] and a:hasRelationship(u,r.unit_id,key))
            if key=='recent' then assert(r.contact_age>=prior); prior=r.contact_age end
            matched=matched+1
        end
        assert(expected==matched,key)
    end
end
assert(focus,'Use a populated fortress with at least one mutual friendship')
local after=aw.behavior()
assert(after.active==before.active and after.samples==before.samples)
local pairs_checked=0
if compare=='dwarf-talk' then
    local talk=reqscript('internal/dwarf-talk/social').social
    local cache={figures={},profiles={}}
    for i,u in ipairs(roster) do
        for j=i+1,#roster do
            local v=roster[j]
            local observed=talk.relationship(u,v,cache)
            local r=seen[u.id][v.id]
            local kind=r and (r.spouse and 'spouses' or r.friend and 'friends' or nil)
            assert(kind==(observed and observed.kind),u.id..'/'..v.id)
            pairs_checked=pairs_checked+1
        end
    end
end
local view=aw.show('behavior',tostring(focus))
local w=view.subviews.manager
assert(w.item.citizen_id==focus)
view:onInput{SELECT=true}
assert(w.scope==focus and w.item.action=='Citizen')
local target=w.item.owner
view:onInput{CUSTOM_CTRL_R=true}
assert(w.scope==focus and w.item.owner==target)
view:onInput{CUSTOM_CTRL_G=true}
assert(not w.scope and w.item.citizen_id==focus)
view:onInput{SELECT=true}
view:onInput{SELECT=true}
assert(not w.scope and w.item.citizen_id==tonumber(target))
view:onInput{LEAVESCREEN=true}
a:clear()
b:clear()
print(('PASS %d citizens, %d DwarfTalk comparisons, filters, contacts and navigation'):format(#roster,pairs_checked))
for _,key in ipairs(kinds) do print(key,counts[key] or 0) end
