-- Relationships read only the current citizen roster, not native event hooks.
local modules,errors,output={},{},{}
local loaded,reads,finds=false,0,0
SC_WORLD_UNLOADED,SC_MAP_LOADED,SC_MAP_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local units,figures,citizens={},{},{}
local world={frame_counter=1}
df={global={world=world,cur_year=20,cur_year_tick=5},
    unit={find=function(id) return units[id] end},
    historical_figure={find=function(hid) finds=finds+1; return figures[hid] end},
    histfig_hf_link_type={'MOTHER','FATHER','CHILD','SPOUSE','LOVER','FORMER_SPOUSE','DECEASED_SPOUSE'},
    vague_relationship_type={[0]='none',[1]='grudge',[2]='business_rival',[3]='persecution_grudge'}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    units={getCitizens=function(all) assert(all);reads=reads+1;return citizens end,
        getReadableName=function(u) return 'Citizen '..u.id end},
    printerr=function(s) errors[#errors+1]=s end,
    timeout=function() error('queries must not start timers') end}
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(msg) output[#output+1]=msg end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local function add(id)
    local u={id=id,hist_figure_id=id+100,relationship_ids={Spouse=-1}}
    units[id]=u
    figures[id+100]={id=id+100,unit_id=id,histfig_links={},info={relationships={hf_visual={}}}}
    table.insert(citizens,1,u)
end
local function link(a,b,kind)
    local list=figures[a+100].histfig_links
    list[#list+1]={target_hf=b+100,getType=function() return kind end}
end
local function record(a,b,score,year,tick,rank)
    local list=figures[a+100].info.relationships.hf_visual
    local r={histfig_id=b+100,core={love=score},last_meet_year=year,last_meet_season_tick=tick,
        meet_count=1,rank=rank or 0}
    list[#list+1]=r
    return r
end
local function both(a,b,x,y,year,tick)
    return record(a,b,x,year,tick),record(b,a,y,year,tick)
end
local function ids(rows)
    local t={}
    for i,row in ipairs(rows) do t[i]=row.unit_id end
    return table.concat(t,',')
end
for i=0,20 do add(i) end
link(0,1,1);link(1,0,3)
link(0,2,2);link(2,0,3)
link(3,1,1);link(1,3,3)
link(0,4,4);link(4,0,4)
units[0].relationship_ids.Spouse=4
units[4].relationship_ids.Spouse=0
for _=1,2 do link(0,5,5);link(5,0,5) end
-- Half-siblings via a shared parent who is not a citizen here.
link(3,200,2);link(6,200,2)
link(7,200,2);link(7,201,2)
link(0,8,1) -- conflicting mothers
local conflict=#figures[100].histfig_links
link(0,9,5) -- unreciprocated
local pos=both(0,5,50,100,19,402005) -- exactly one day ago
both(0,6,49,60,20,5)
both(0,7,-75,-100,19,402004)
record(0,8,0,20,2,1);record(8,0,10,20,2,3)
record(0,9,-75,20,2,2);record(9,0,-74,20,2)
both(0,10,100,101,20,6) -- invalid score and future
both(0,11,70,80,20,2)
record(0,11,70,20,2) -- duplicate visual evidence
record(0,12,90,20,2)
record(0,13,90,20,2);record(13,0,0,20,3)
both(0,14,10,10,20,-1)
both(0,15,10,10,19,403200)
local invalid=both(0,16,10,10,20,2);invalid.meet_count=0
figures[117].unit_id=18
figures[118].info=nil
units[19].hist_figure_id=-1
figures[120]=nil
local aw=reqscript('anvilweave')
assert(aw.RELATIONSHIP_API==1 and reads==0)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('reader'),aw.mod('other')
assert(not a:relationship(0,0) and reads==0)
-- Pair filters should agree with full reciprocity checks, including
-- duplicate visual edges and grudges, before any full queries warm the cache.
local sparse={}
for i=1,16 do
    sparse[i]={friend=a:hasRelationship(0,i,'friend'),enemy=a:hasRelationship(0,i,'enemy')}
end
for i,r in ipairs(sparse) do
    local full=a:relationship(0,i)
    assert(r.friend==(full and full.friend or false) and r.enemy==(full and full.enemy or false))
end
assert(not a:relationship(0,17) and not a:relationship(0,19) and not a:relationship(0,20))
assert(not a:relationship(0,999) and #a:relationships(999)==0)
assert(not a:relationship(0,18).friend and not a:hasRelationship(0,999,'friend'))
assert(not a:hasRelationship(0,1,'mother') and not a:hasRelationship(0,3,'sibling'))
table.remove(figures[100].histfig_links,conflict)
assert(not b:hasRelationship(0,1,'mother') and reads==1)
aw.invalidateCache()
assert(a:hasRelationship(0,1,'mother') and b:relationship(1,0).child and reads==2)
assert(ids(a:relationships(0,'family'))=='1,2,3' and ids(a:relationships(1,'child'))=='0,3')
assert(ids(a:relationships(3,'sibling'))=='0,6')
assert(ids(a:relationships(0,'partner'))=='4,5' and a:hasRelationship(4,0,'spouse'))
assert(ids(a:relationships(0,'friend'))=='5')
assert(ids(a:relationships(0,'enemy'))=='7,8')
assert(not a:relationship(0,9).grudge and not a:relationship(0,9).enemy)
assert(ids(a:recentContacts(0))=='6,8,9,5' and ids(a:recentContacts(0,0))=='6')
assert(ids(a:recentContacts(0,1201))=='6,8,9,5,7')
assert(ids(a:relationships(0))=='1,2,3,4,5,6,7,8,9')
local before=finds
local row=a:relationship(units[0],units[5])
assert(row.lover and row.friend and row.score==50 and row.reverse_score==100 and row.contact_age==1200)
row.score=-99
a:relationships(0,'partner')[1].unit_id=-1
assert(b:relationship(0,5).score==50 and b:relationships(0,'partner')[1].unit_id==4)
assert(finds==before and reads==2 and not aw.behavior().active)
assert(not pcall(a.relationship,a,0,-1) and not pcall(a.relationships,a,0,'unknown'))
assert(not pcall(a.hasRelationship,a,1,2) and not pcall(a.recentContacts,a,0,403201))
assert(not pcall(a.recentContacts,a,0,-1) and not pcall(a.recentContacts,a,0,1.5))
load_script('anvilweave','relations','0','friend')
assert(output[#output]:find('Citizen 5',1,true) and output[#output]:find('lover, friend',1,true))
assert(not pcall(load_script,'anvilweave','relations','0','bad'))
assert(not pcall(load_script,'anvilweave','relations','0','friend','extra'))
local catalog=reqscript('internal/anvilweave/catalog')
local items=catalog.content({id='behavior'},0)
assert(#items==9 and items[5].owner=='5' and items[5].action=='Citizen')
pos.core.love=49
units[4].relationship_ids.Spouse=9
assert(b:relationship(0,4).spouse and b:relationship(0,5).friend)
world.frame_counter=2
assert(not a:relationship(0,4).spouse and not b:relationship(0,5).friend)
units[4].relationship_ids.Spouse=0
link(4,0,6)
world.frame_counter=0
assert(not a:relationship(0,4).spouse and reads==4)
figures[104].histfig_links[2].getType=function() return 7 end
aw.invalidateCache()
assert(not a:relationship(0,4).spouse)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
pos.core.love=95
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(a.relationship,a,0,5) and not pcall(b.recentContacts,b,0))
assert(aw.mod('reader'):relationship(0,5).friend and #errors==0)
print('AnvilWeave reciprocal links, citizen networks, contact dates and cache isolation passed')
