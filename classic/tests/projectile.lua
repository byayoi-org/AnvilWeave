-- Offline, synthetic snapshots. Does not start DF, create a projectile or
-- infer a hit. Exercises the real delta compiler and animated palette.
local path=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local tick=0
local empty={next=nil}
local world={projectiles={all=empty}}
local df={global={world=world},proj_itemst={is_instance=function(self,p)return self==p.class end},
    item_type={AMMO=0,WEAPON=1,BOULDER=2,[0]='AMMO',[1]='WEAPON',[2]='BOULDER'}}
local block={designation={}}
for x=0,15 do
    block.designation[x]={}
    for y=0,15 do block.designation[x][y]={hidden=false} end
end
local function tile(x,y)return block.designation[x][y] end
local modules={
    hosts={tile_block=function(x,y,z)
        assert(z==2 and x>=0 and x<=15 and y>=0 and y<=15)
        return block
    end},
    ['host-time']={tick=function()return tick end},
    ['host-items']={
        kind=function(item)return item.ty end,
        subtype=function(item)return item.sub end,
        subtype_count=function(ty)assert(ty==0);return 2 end,
        subtype_def=function(ty,i)
            assert(ty==0 and (i==0 or i==1))
            return {id=i==0 and 'ITEM_AMMO_BOLTS' or 'ITEM_AMMO_ARROWS'}
        end,
    },
}
for _,name in ipairs{'projectile','patterns','manifest'} do
    local env=setmetatable({df=df,reqscript=function(s)return assert(modules[s:match('([^/]+)$')],s) end},{__index=_G})
    assert(loadfile(path..name..'.lua','t',env))()
    modules[name]=env
end
local parse,compile=modules.projectile.parse,modules.projectile.compile
local pack=assert(modules.manifest.parse([[format=10
projectile=0
projectile[dir:auto,trail:4]=1,2@4
projectile[ammo:ITEM_AMMO_BOLTS,dir:nw]=2|3]],'flights'))
assert(pack.projectiles==3 and pack.directions==2 and pack.trails==1 and pack.animations==1 and pack.variants==1)
assert(not modules.manifest.parse('format=9\nprojectile=1','flights'))
assert(not modules.manifest.parse('format=10\nprojectile[trail:5]=1','flights'))
assert(modules.manifest.parse('projectile[dir:auto]=0\ntile=1023x4\nformat=10','flights'))
local bad,why=modules.manifest.parse('projectile[dir:auto]=0\ntile=1024\nformat=10','flights')
assert(not bad and why=='range')
assert(modules.manifest.parse('projectile[dir:e]=0\ntile=1024\nformat=10','flights'))
assert(parse('projectile'))
local fields=parse('projectile[ammo:ITEM_AMMO_ARROWS,dir:ne,trail:4]')
assert(fields.ammo=='ITEM_AMMO_ARROWS' and fields.item=='AMMO' and fields.dir=='ne' and fields.trail==4)
for _,bad in ipairs{'item','projectile[]','projectile[dir:n,dir:e]','projectile[trail:0]','projectile[trail:5]',
        'projectile[dir:W]','projectile[dir:idle]','projectile[item:ammo]','projectile[ammo:BOLTS]',
        'projectile[item:WEAPON,ammo:ITEM_AMMO_BOLTS]','projectile[dir:auto,]','projectile[,dir:auto]',
        'projectile[rank:1]','projectile[trail:1.1]','projectile[dir:e]x'} do assert(not parse(bad),bad) end
local function reject(rules,reason,format,lines)
    local fn,why,key=compile{format=format or 10,rules=rules,lines=lines}
    assert(not fn and why==reason and rules[key]~=nil)
    return key
end
reject({projectile=0},'unknown_rule',9)
reject({['projectile[item:OTHER]']=0},'unknown_rule')
local a,b='projectile[dir:e,ammo:ITEM_AMMO_BOLTS]','projectile[ammo:ITEM_AMMO_BOLTS,item:AMMO,trail:3,dir:e]'
assert(reject({[a]=1,[b]=2},'duplicate_condition',10,{[a]=9,[b]=3})==a)
reject({projectile=0,['projectile[trail:4]']=1},'duplicate_condition')

local view={x1=0,x2=15,y1=0,y2=15,z=2}
local function pos(x,y)return {x=x,y=y,z=2} end
local function missile(id,x,y)
    return {class=df.proj_itemst,id=id,bow_id=111,cur_pos=pos(x,y),prev_pos=pos(x-1,y),
        flags={has_hit_ground=false,to_be_deleted=false,item_link_deleted=false},
        item={id=id+1000,ty=0,sub=0,flags={hidden=false,removed=false,garbage_collect=false,
            in_inventory=false,on_ground=false}}}
end
local function bind(...)
    local node=empty
    for _,p in ipairs{...} do
        node.next={item=p}
        node=node.next
    end
    node.next=nil
end
local function move(p,x,y)
    p.prev_pos,p.cur_pos=p.cur_pos,pos(x,y)
end
local function run(rules,effects)
    local data={format=10,rules=rules,effects=effects or {},layer=93,opacity=255,id='arrows'}
    local prepared,wrap,timeline=modules.patterns.prepare(data,rules)
    data.rules=prepared
    local provider=assert(compile(data))
    if wrap then provider=wrap(provider) end
    local state={}
    return function(n)
        tick=n
        local up,del=provider(view)
        local seen={}
        for _,k in ipairs(del or {}) do
            assert(state[k] and not seen[k])
            seen[k]=true
            state[k]=nil
        end
        for _,p in ipairs(up or {}) do
            assert(not seen[p.id] and p.layer==93 and p.atlas=='art' and p.z==2)
            seen[p.id]=true
            assert(p.x>=view.x1 and p.x<=view.x2 and p.y>=view.y1 and p.y<=view.y2)
            assert(p.index>=0 and p.index<=65535 and p.opacity>0 and p.opacity<=255)
            assert(not tile(p.x,p.y).hidden)
            state[p.id]=p
        end
        local update,remove=provider(view)
        assert(not update and not remove,'pause instability')
        return state
    end,timeline
end
local function none(state)assert(not next(state)) end
local p=missile(0,3,3)
bind(p)
-- A native launch may be observed before its first step. Target and origin
-- are deliberately ignored even when a ranged actor already has a target.
local launch=run{projectile=0,['projectile[dir:auto,trail:3]']=1}
p.target_pos=pos(0,0)
p.prev_pos=pos(3,3)
p.item.flags.in_job=true
assert(launch(0).p0.index==0)
p.prev_pos=pos(2,3)
local all=run{projectile=0,['projectile[dir:auto]']=1,['projectile[item:AMMO]']=2,
    ['projectile[ammo:ITEM_AMMO_BOLTS]']=3,['projectile[dir:e,ammo:ITEM_AMMO_BOLTS]']=4}
assert(all(0).p0.index==4)
move(p,3,4)
assert(all(1).p0.index==3)
p.item.sub=1
assert(all(2).p0.index==2)
p.item.sub=50
assert(all(3).p0.index==2)
p.item.ty=1
assert(all(4).p0.index==1)
tile(3,3).hidden=true
assert(all(5).p0.index==0)
tile(3,3).hidden=false
p.bow_id=-1
none(all(6)) -- falling object
p.firer={} -- thrown
assert(all(7).p0)
for _,name in ipairs{'has_hit_ground','to_be_deleted','item_link_deleted'} do
    p.flags[name]=true;none(all(8))
    p.flags[name]=false;assert(all(8).p0)
end
for _,name in ipairs{'hidden','removed','garbage_collect','in_inventory','on_ground'} do
    p.item.flags[name]=true;none(all(9))
    p.item.flags[name]=false;assert(all(9).p0)
end
p.item.flags.hidden=nil
none(all(9))
p.item.flags.hidden=false
p.class='unit'
none(all(9))
p.class=df.proj_itemst
p.cur_pos.z=3
none(all(9))
p.cur_pos.z=2
p.prev_pos.z=3
assert(all(9).p0.index==0)
local rows={['projectile[dir:auto]']=0}
local motion=run(rows)
local exact={}
local dir={{1,0,'e',0},{1,1,'se',45},{0,1,'s',90},{-1,1,'sw',135},{-1,0,'w',180},
    {-1,-1,'nw',-135},{0,-1,'n',-90},{1,-1,'ne',-45}}
for i,d in ipairs(dir) do exact['projectile[dir:'..d[3]..']']=i end
local compass=run(exact)
for i,d in ipairs(dir) do
    p.prev_pos,p.cur_pos=pos(8,8),pos(8+d[1],8+d[2])
    local w=motion(10+i).p0.warp
    assert(d[4]==0 and not w or w and w.angle==d[4] and w.x==8 and w.y==8 and w.px==8 and w.py==8)
    assert(compass(10+i).p0.index==i)
end
view.x2=8
none(compass(19))
view.x2=15
p.prev_pos=pos(3,3)
none(motion(20)) -- no projected target line
local key='projectile[dir:auto,trail:4]'
local shots=run{[key]=0}
p=missile(5,2,7)
bind(p)
assert(shots(20).p5)
for i=1,6 do
    move(p,i+2,7)
    local state=shots(20+i)
    for age=1,math.min(i,4) do
        local row=state['p5.t'..age]
        assert(row and row.x==i+2-age and row.y==7 and row.trail_age==age)
        assert(row.opacity==math.floor(255*(5-age)/10+.5))
    end
    assert(not state['p5.t5'])
end
local q=missile(3,7,7)
local function tips()
    local state=shots(26)
    assert(state.p3 and state.p5 and not state['p5.t1'] and state['p5.t2'])
end
bind(p,q);tips()
bind(q,p);tips()
move(q,8,7)
local atTip=shots(26)
assert(atTip.p3 and not atTip.p5)
bind(p)
tile(6,7).hidden=true
local clipped=shots(26)
assert(clipped.p5 and clipped['p5.t1'] and not clipped['p5.t2'] and not clipped['p5.t3'])
tile(6,7).hidden=false
assert(not shots(26)['p5.t2'])
move(p,8,8)
local bent=shots(27)
assert(bent.p5.warp.angle==90 and not bent['p5.t1'].warp)
move(p,8,9)
p.item.id=999
assert(not shots(28)['p5.t1'])
move(p,8,10)
assert(not shots(30)['p5.t2'])
move(p,8,11)
assert(shots(31)['p5.t1'])
assert(not shots(30)['p5.t1'])
move(p,8,12)
tile(8,12).hidden=true
none(shots(31))
tile(8,12).hidden=false
assert(not shots(31)['p5.t1'])
move(p,8,13)
assert(shots(32)['p5.t1'])
move(p,8,13)
assert(shots(33).p5.warp.angle==90 and not shots(33)['p5.t1'])
bind();none(shots(34))
local bad=missile(1,8,3)
bad.item.flags=nil
move(p,8,14)
bind(bad,p);assert(shots(35).p5)
bind(p,p);none(shots(36))
bind(p);empty.next.next=empty.next;none(shots(37))
local chain=empty
for i=1,4097 do chain.next={};chain=chain.next end
chain.item=p
none(shots(38))
world.projectiles=nil;none(shots(39))
world.projectiles={all=empty}
local varied=run({[key]=8},{[key]={frames={8,10,12,14}}})
p=missile(42,7,8)
bind(p)
local original=varied(40).p42.index
move(p,8,8)
assert(varied(41)['p42.t1'].index==original)
local animated,clock=run({[key]=1},{[key]={frames={1,6},ticks=2}})
local function frame(n)
    local s=animated(n)
    local bytes=string.pack('<I4I4I2I2',0,0,s.p42.index,0)
    local output=assert(clock.apply({layers={[93]=bytes}}))
    return string.unpack('<I2',output[93],9)
end
assert(frame(44)==1 and frame(45)==1 and frame(46)==6)
print('PASS simulated projectile selectors, 8 rotations, ammo variants, timeline, masked trails, overlaps, pause, reset and list bounds')
