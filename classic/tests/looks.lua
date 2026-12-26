-- Stock Lua 5.3. All samples are synthetic, including combat and bleeding.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function vec(...)
    local a={...}
    local n=#a
    for i=0,n-1 do a[i]=a[i+1] end
    a[n]=nil
    return setmetatable(a,{__len=function() return n end,
        __ipairs=function(t)
            local function iter(list,i)
                i=i+1
                if i<n then return i,list[i] end
            end
            return iter,t,-1
        end})
end
local function field(name)
    return function(u)return u.stage==name end
end
local function style(id,name,index,bp,layer)
    return {id=id,token=name,list_idx=vec(index),part_idx=vec(bp),layer_idx=vec(layer)}
end
local function color(part,bps,layers,pattern,from,to)
    return {part=part,body_part_id=bps,tissue_layer_id=layers,start_date=from or 0,
        end_date=to or 0,pattern_index=vec(pattern)}
end
local hair,beard=style(36,'HAIR',1,3,6),style(37,'BEARD',2,71,0)
local head=color('hair',vec(3,71),vec(6,0),2)
local skin=color('skin',vec(3),vec(8),1)
local timed=color('hair',vec(3,71),vec(6,0),0,26880,43680)
local caste={tissue_styles=vec(hair,beard),color_modifiers=vec(timed,skin,head)}
local descriptors={patterns=vec({id='GRAY'},{id='COPPER'},{id='CINNAMON'}),
    colors=vec({id='PEARL'},{id='LAVENDER_BLUSH'},{id='CHESTNUT'})}
local df={global={world={raws={creatures={all=vec({caste=vec(caste)})},descriptors=descriptors}}},
    pronoun_type={[0]='she','he',[-1]='it'},job_type={[0]='Sleep','Eat'},
    unit_action_type={[0]='Attack','Shoot','Block','Parry','Dodge','Move'},
    tissue_style_type={[0]='NEATLY_COMBED','BRAIDED','DOUBLE_BRAIDS','PONY_TAIL','CLEAN_SHAVEN'},
    inv_item_role_type={Weapon=1,Strapped=2,Worn=3,Hauled=4},
    improvement_type={[0]='COLORATION','THREAD','CLOTH'}}
local units={isBaby=field('baby'),isChild=field('child'),isAdult=field('adult')}
local m=setmetatable({df=df,dfhack={units=units}},{__index=_G})
assert(loadfile(dir..'looks.lua','t',m))()
local checked=0
local function eq(a,b)
    assert(a==b,('expected %s, got %s'):format(tostring(b),tostring(a)))
    checked=checked+1
end
local a={colors=vec(0,0,0),tissue_length=vec(0,51,26),tissue_style=vec(-1,3,1),
    tissue_style_type=vec(-1,36,37)}
local left,right={flags={LEFT=true,RIGHT=false,GRASP=true}},{flags={LEFT=false,RIGHT=true,GRASP=true}}
local u={sex=0,stage='child',race=0,caste=0,appearance=a,job={},
    body={size_info={size_cur=1000},wounds=vec(),body_plan={body_parts=vec(right,left)}},
    counters={unconscious=0},actions=vec()}
local function get(name) return m.person(u,{[name]=true})[name] end
local all=setmetatable({},{__index=function()return true end})
local f=m.person(u,all)
eq(f.sex,'female');eq(f.age,'child');eq(f.size,'medium')
eq(f.hair,'CINNAMON');eq(f.skin,'COPPER');eq(f.beard,'CINNAMON')
eq(f.hairstyle,'PONY_TAIL');eq(f.beardstyle,'BRAIDED')
eq(f.injury,'healthy');eq(f.combat,nil)
for _,stage in ipairs{'baby','child','adult','other'}do
    u.stage=stage;eq(get('age'),stage~='other' and stage or nil)
end
u.sex=1;eq(get('sex'),'male');u.sex=-1;eq(get('sex'),nil)
for n,word in pairs{[1]='tiny',[99]='tiny',[100]='small',[999]='small',
    [1000]='medium',[9999]='medium',[10000]='large',[99999]='large',[100000]='huge'} do
    u.body.size_info.size_cur=n;eq(get('size'),word)
end
for _,bad in ipairs{0,-1,0.5,math.huge,'1000'} do
    u.body.size_info.size_cur=bad;eq(get('size'),nil)
end

-- A bald style remains queryable. Color selectors need positive length
-- and the declared body-part and tissue layer, including on modded castes.
a.tissue_style[1]=4;eq(get('hairstyle'),'CLEAN_SHAVEN');eq(get('hair'),nil)
a.tissue_style[1]=3;a.tissue_length[2]=0;eq(get('beard'),nil)
a.tissue_length[2]=26;beard.layer_idx[0]=9;eq(get('beard'),nil)
eq(get('hair'),'CINNAMON')
beard.layer_idx[0]=0;beard.part_idx[0]=70;eq(get('beard'),nil)
beard.part_idx[0]=71
a.tissue_style_type[2]=99;eq(get('beardstyle'),nil)
a.tissue_style_type[2]=37
caste.tissue_styles=vec(hair);eq(get('beard'),nil)
caste.tissue_styles=vec(hair,beard)
head.pattern_index[0]=99;eq(get('hair'),nil);eq(get('skin'),'COPPER')
head.pattern_index[0]=2
a.colors[2]=-1;eq(get('hair'),nil);a.colors[2]=0
caste.color_modifiers=vec(skin,head,color('hair',vec(3),vec(6),0))
eq(get('hair'),nil);eq(get('beard'),'CINNAMON')
caste.color_modifiers=vec(timed,skin,head)
u.race=10;eq(get('skin'),nil);u.race=0
u.caste=-1;eq(get('hairstyle'),nil);u.caste=0

local function layer()
    return {bleeding=0,pain=0,swelling=0,impaired=0,cur_penetration_perc=0,
        max_penetration_perc=100,flags1={scar_cut=true,edged_damage=true}}
end
local scar,damage=layer(),layer()
u.body.wounds=vec({parts=vec()},{parts=vec(scar,damage)})
eq(get('injury'),'healthy')
damage.flags1.broken=true;eq(get('injury'),'wounded')
damage.flags1.broken=false;damage.impaired=8;eq(get('injury'),'wounded')
damage.bleeding=30;eq(get('injury'),'bleeding')
u.counters.unconscious=5;eq(get('injury'),'unconscious')
u.job.current_job={job_type=0};eq(get('injury'),'bleeding')
damage.bleeding=0;damage.impaired=0;eq(get('injury'),'healthy')
u.job.current_job.job_type=1;eq(get('injury'),'unconscious')
u.counters.unconscious=-1;eq(get('injury'),nil)
u.counters.unconscious=0;damage.bleeding=nil;eq(get('injury'),nil)
u.body.wounds=vec({parts=vec(damage,{bleeding=1})})
eq(get('injury'),'bleeding')
u.body.wounds=vec({parts=vec({flags1={},bleeding=0})})
eq(get('injury'),nil)
for i,label in ipairs{'attack','shoot','block','parry','dodge'} do
    u.actions=vec({type=5},{type=i-1})
    eq(get('combat'),label)
end
local huge=setmetatable({},{__len=function()return 9999 end})
u.actions=huge;u.body.wounds=huge;eq(get('combat'),nil);eq(get('injury'),nil)
u.body.wounds=vec({parts=huge});eq(get('injury'),nil)

local entry={body_part_id=0,mode=1}
local function imp(k,n)
    return {getType=function()return k end,dye_profile={color_index=n}}
end
local item={getWear=function(self)return self.wear end,wear=0,improvements=vec(imp(1,0))}
local function piece(name)return m.piece(u,entry,item,{[name]=true})[name] end
eq(piece('hand'),'right');entry.body_part_id=1;eq(piece('hand'),'left')
entry.mode=2;eq(piece('hand'),'left')
left.flags.GRASP=false;eq(piece('hand'),nil);left.flags.GRASP=true
left.flags.RIGHT=true;eq(piece('hand'),nil);left.flags.RIGHT=false
entry.mode=4;eq(piece('hand'),nil);entry.mode=1
entry.body_part_id=-1;eq(piece('hand'),nil);entry.body_part_id=8;eq(piece('hand'),nil)
entry.body_part_id=1
for n=0,3 do item.wear=n;eq(piece('wear'),tostring(n)) end
item.wear=4;eq(piece('wear'),nil);item.wear=-1;eq(piece('wear'),nil)
eq(piece('dye'),'PEARL')
item.improvements=vec(imp(1,0),imp(1,1));eq(piece('dye'),nil)
item.improvements=vec(imp(0,1),imp(1,0),imp(1,1));eq(piece('dye'),'LAVENDER_BLUSH')
item.improvements=vec(imp(0,1),imp(0,2));eq(piece('dye'),nil)
item.improvements=vec(imp(1,-1),imp(2,2));eq(piece('dye'),nil)
item.improvements=vec(imp(1,2),imp(0,-1));eq(piece('dye'),'CHESTNUT')
item.improvements=vec(imp(0,99999));eq(piece('dye'),nil)
item.improvements=huge;eq(piece('dye'),nil)

-- Unrelated fields survive an absent/throwing host. No probing unrequested
-- fields even if the object's other getters are present.
local reads=0
local blank=setmetatable({},{__index=function()reads=reads+1;error('unavailable') end})
eq(next(m.person(blank,{})),nil);eq(next(m.piece(blank,blank,blank,{})),nil);eq(reads,0)
item.wear=1
eq(m.piece(blank,blank,item,{wear=true}).wear,'1');eq(reads,0)
eq(m.piece(u,entry,blank,all).hand,'left')
u.sex=1
u.appearance=blank
eq(m.person(u,all).sex,'male')
eq(next(m.person(blank,all)),nil);eq(next(m.piece(blank,blank,blank,all)),nil)
print(('PASS %d appearance, native life stages, wounds, combat, dye profiles, wear, anatomical sides and unknown facts'):format(checked))
