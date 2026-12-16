-- Native vectors are zero-based. Exercise visibility, direction, sparse
-- form IDs, material/food identity, temporary changes and session teardown.
local modules,output={},{}
local loaded=true
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function enum(...)
    local e={_last_item=select('#',...)-1}
    for i,v in ipairs{...} do e[v]=i-1;e[i-1]=v end
    return e
end
local function vec(t)
    local out={}
    for i,v in ipairs(t) do out[i-1]=v end
    return setmetatable(out,{__len=function()return #t end})
end
local people,world={}, {frame_counter=3}
local function form(id)
    if id==42 then return {id=42,name='The Quiet Hall'} end
end
df={global={world=world},unit={find=function(i)return people[i] end},
    personality_facet_type=enum('CURIOUS','GREGARIOUSNESS','POLITENESS'),
    unitpref_type=enum('LikeMaterial','LikeCreature','LikeFood','HateCreature','LikeItem',
        'LikePlant','LikeTree','LikeColor','LikeShape','LikePoeticForm','LikeMusicalForm','LikeDanceForm'),
    item_type=enum('DRINK','TOY','FISH','MEAT'),matter_state={Solid=0,Liquid=1},
    poetic_form={find=form},musical_form={find=form},dance_form={find=form}}
local calls=0
local function ready()return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d)return d end},printerr=error,timeout=function()error('unexpected timer') end,
    translation={translateName=function(name)return name end},
    items={getSubtypeCount=function()return 1 end,getSubtypeDef=function()return {id='BOAT',name='toy boat'} end},
    matinfo={decode=function(t,i)
        calls=calls+1
        if t==999 then error('unknown material') end
        return {type=t,index=i,material={prefix=t==1 and 'pear' or '',state_name={[0]='silver',[1]='wine'}}}
    end,getToken=function(t,i)return t==1 and 'PLANT:PEAR:DRINK' or 'INORGANIC:SILVER' end}}
world.raws={creatures={all=vec{{creature_id='COD',name={[0]='cod'}},{creature_id='CAT',name={[0]='cat'}}}},
    plants={all=vec{{id='OATS',name='oat'},{id='OAK',name='oak'}}},
    descriptors={colors=vec{{id='BLUE',name='blue'}},shapes=vec{{id='CUBE',name='cube'}}}}
local function pref(kind,fields)
    fields.type=kind
    fields.flags={visible=not fields.hidden}
    fields.item_type=fields.item_type or -1
    fields.item_subtype=fields.item_subtype or -1
    return fields
end
local list=vec{
    pref(0,{mattype=0,matindex=1,mat_state=0}),pref(1,{creature_id=1}),
    pref(2,{item_type=2,mattype=0,matindex=-1,mat_state=0}),pref(3,{creature_id=0}),
    pref(4,{item_type=1,item_subtype=0}),pref(5,{plant_id=0}),pref(6,{plant_id=1}),
    pref(7,{color_id=0}),pref(8,{shape_id=0}),pref(9,{poetic_form_id=42}),
    pref(10,{musical_form_id=42}),pref(11,{dance_form_id=42}),
    pref(1,{creature_id=0,hidden=true}),pref(4,{item_type=1,item_subtype=1}),
    pref(0,{mattype=999,matindex=0}),pref(3,{creature_id=-1}),pref(11,{dance_form_id=0}),
    pref(2,{item_type=0,mattype=1,matindex=1,mat_state=0})}
local personality={traits={[0]=50,90,0},temporary_trait_changes={traits={[0]=-20,15,0}}}
local soul={personality=personality,preferences=list}
local u={id=0,hist_figure_id=17,status={current_soul=soul}}
people[0]=u
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(x)output[#output+1]=x end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local aw=reqscript('anvilweave')
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local v,base,change=a:trait(0,'CURIOUS')
assert(v==30 and base==50 and change==-20 and calls==0)
local small=a:personality(u,{'POLITENESS'})
assert(small.traits.POLITENESS==0 and not small.traits.CURIOUS)
local all=b:personality(0)
assert(all.tick==3 and all.unit_id==0 and all.histfig_id==17 and not all.traits.GREGARIOUSNESS)
assert(all.base.GREGARIOUSNESS==90 and all.modifiers.GREGARIOUSNESS==15)
all.base.CURIOUS=-1;all.traits.CURIOUS=99
assert(a:personality(0).base.CURIOUS==50 and b:trait(u,'CURIOUS')==30)
assert(not pcall(a.trait,a,0,'UNKNOWN') and not pcall(a.personality,a,0,{}))
local rows=b:preferences(0)
assert(#rows==13 and rows[1].label=='silver' and rows[13].index==17 and rows[13].label=='pear wine')
assert(a:likes(u,'food','FISH:COD') and a:dislikes(u,'creature','COD') and not b:likes(0,'creature','COD'))
assert(b:likes(0,'creature','CAT') and not a:dislikes(0,'creature','CAT'))
assert(a:likes(0,'item','TOY') and b:likes(0,'item','TOY:BOAT') and not a:likes(0,'item','TOY:BALL'))
assert(a:likes(0,'plant','OATS') and a:likes(0,'tree','OAK') and #b:preferences(0,'creature')==2)
assert(a:likes(0,'color','BLUE') and a:likes(0,'shape','CUBE') and #a:interests(0)==3)
assert(a:interests(0)[1].form_id==42 and a:interests(0)[2].label=='The Quiet Hall')
assert(not pcall(a.preferences,a,u,'invalid') and calls==3)
rows[2].token='COD'
assert(b:preferences(0)[2].token=='CAT' and not a:preferences(7))
load_script('anvilweave','personality','0')
assert(table.concat(output,' '):find('CURIOUS') and calls==3)
personality.temporary_trait_changes=nil
list[1].flags.visible=false
assert(b:trait(u,'CURIOUS')==30 and a:likes(0,'creature','CAT'))
aw.invalidateCache()
assert(b:trait(u,'CURIOUS')==50 and not a:likes(u,'creature','CAT'))
list[1].flags.visible=true;world.frame_counter=4
assert(b:likes(u,'creature','CAT'))
list[1].flags.visible=false;world.frame_counter=1
assert(not b:likes(u,'creature','CAT'))
list[1].flags.visible=true;u.hist_figure_id=18
assert(b:likes(u,'creature','CAT') and b:personality(0).histfig_id==18)
u.status.current_soul=nil
assert(not b:trait(0,'CURIOUS') and not a:likes(u,'creature','CAT') and not b:preferences(0))
u.status.current_soul=soul;soul.preferences=vec{}
assert(#a:preferences(0)==0)
soul.preferences=setmetatable({},{__len=function()return 129 end})
world.frame_counter=5
assert(not b:preferences(0))
loaded=false;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true;dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(a.personality,a,u))
soul.preferences=list
assert(aw.mod('alpha'):likes(0,'creature','CAT'))
print('AnvilWeave personality facets, 12 preference types, visibility and cache lifecycle passed')
