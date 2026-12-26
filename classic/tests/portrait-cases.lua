-- Additional selector cases run by actors.lua using its in-memory host.
local markers,schema,modules,world,view,unit,equip,advance=...
local calls,seen,missing=0,0,false
modules.manifest=schema
modules.looks={
    person=function(u,need)
        calls=calls+1
        if missing then error('unavailable') end
        local r={}
        for k in pairs(need) do r[k]=u.facts[k] end
        return r
    end,
    piece=function(_,e,_,need)
        seen=seen+1
        if missing then error('unavailable') end
        return {hand=need.hand and e.hand,wear=need.wear and e.wear,dye=need.dye and e.dye}
    end,
}
local a=unit(5,true)
a.facts={sex='female',hair='FLAX',skin='OCHRE',age='adult',size='medium',hairstyle='BRAIDED',
    beardstyle='CLEAN_SHAVEN',injury='bleeding',combat='shoot'}
world.units.active={a}
local function pack(raw)
    local spec,why,detail=schema.parse(raw..'\nformat=7','fresh')
    assert(spec,tostring(why)..' '..tostring(detail))
    return assert(markers.compile(spec)),spec
end
for _,raw in ipairs{'part:hair','part:beard','sex:male','age:adult','size:small','skin:OCHRE',
    'hairstyle:WAVY','combat:block','injury:healthy','part:weapon,hand:left','part:head,dye:BLUE'} do
    assert(not schema.parse('format=6\ncitizen['..raw..']=1','old'))
end
for _,raw in ipairs{'hand:left','part:torso,hand:right','part:beard,wear:1','part:hair,dye:RED','part:body,dye:RED',
    'part:shield,hand:L','age:old','size:0','sex:other','move:es','injury:bad','combat:chase','hair:blue',
    'part:head,wear:01','part:legs,wear:4','part:hair,item:HELM','part:torso,dye:RED,dye:BLUE'} do
    local key='citizen['..raw..']'
    assert(not schema.parse('format=7\n'..key..'=0','bad'),key)
    assert(not markers.compile{format=7,rules={[key]=0}},key)
end
local long='citizen[part:weapon,race:DWARF,profession:MINER,age:adult,hairstyle:NEATLY_COMBED,combat:attack,injury:wounded,hand:left,gear:ITEM_WEAPON_PICK,material:INORGANIC.STEEL,wear:1]'
assert(#long>128 and pack(long..'=0'))
assert(not schema.parse('format=7\ncitizen[hair:'..('A'):rep(245)..']=1','bad'))
local dup=schema.parse('format=7\ncitizen[age:baby,sex:male]=1\ncitizen[sex:male,age:baby]=2','test')
assert(not markers.compile(dup))
local function held(kind,hand,color,wear)
    local e=equip(kind,'Weapon',1,0)
    e.hand,e.dye,e.wear=hand,color,wear
    return e
end
local l=held('WEAPON','left','BLUE','0')
local r=held('WEAPON','right','RED','2')
a.inventory={l,r,held('SHIELD','left'),held('SHIELD','right')}
local draw,s=pack([[
citizen[sex:female,age:adult,size:medium,skin:OCHRE]=1
citizen[part:hair,hair:FLAX,hairstyle:BRAIDED]=2
citizen[part:beard,beardstyle:CLEAN_SHAVEN]=3
citizen[part:weapon]=4
citizen[part:weapon,hand:left,dye:RED,wear:0]=5
citizen[part:weapon,hand:left,dye:BLUE,wear:0]=6
citizen[part:weapon,hand:right,wear:2]=7
citizen[part:shield,hand:left]=8
citizen[part:shield,hand:right]=9
citizen=10]])
assert(s.appearances==3 and s.finishes==3 and s.hands==5 and s.outfits==6)
local result={[0]=1,[5]=2,[6]=3,[8]=8,[9]=6,[10]=9,[11]=7}
local added=draw(view)
assert(#added==7 and calls==1 and seen==4)
for _,v in ipairs(added) do assert(result[v.layer]==v.index);result[v.layer]=nil end
assert(not next(result) and not draw(view))
l.dye='GREEN'
local changed,gone=draw(view)
assert(#changed==0 and #gone==1 and gone[1]=='u5.weapon.left')
r.hand=nil
changed,gone=draw(view)
assert(#changed==1 and changed[1].index==4 and gone[1]=='u5.weapon.right')
missing=true
changed,gone=draw(view)
assert(#changed==1 and changed[1].index==10 and #gone==4)
missing=false
assert(not markers.compile{format=7,layer=32757,rules={['citizen[part:weapon,hand:right]']=1}})
assert(markers.compile{format=7,layer=32756,rules={['citizen[part:weapon,hand:right]']=1}})
local walk={'citizen=0'}
local dirs={'n','ne','e','se','s','sw','w','nw'}
for i,d in ipairs(dirs) do walk[#walk+1]='citizen[move:'..d..']='..i end
local move=pack(table.concat(walk,'\n'))
assert(move(view)[1].index==0)
local count=calls
for i,step in ipairs{{0,-1},{1,-1},{1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1}} do
    a.x,a.y=a.x+step[1],a.y+step[2]
    advance()
    assert(move(view)[1].index==i and not move(view))
end
assert(calls==count)
local test=pack('citizen[combat:shoot,injury:bleeding]=11\ncitizen[combat:block]=12\ncitizen[injury:wounded]=13\ncitizen=0')
assert(test(view)[1].index==11)
a.facts.combat='block'
assert(test(view)[1].index==12)
a.facts.combat,a.facts.injury=nil,'wounded'
assert(test(view)[1].index==13)
a.facts.injury=nil
assert(test(view)[1].index==0)
world.units.active={}
print('PASS format 7 profiles, equipment isolation, handed layers, eight directions, wounds and combat')
