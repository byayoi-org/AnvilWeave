-- Offline integration of the real inventory, manifest, selector compilers and
-- pack manager. In-memory files, fortress storage and renderer. No DF process.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local base='Q:/fixture/mods'
local png='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',32,16)..string.rep('\0',9)..'payload'
local files={
    amber={['aw-ascii.txt']='name=Amber\npriority=5\nfloor=0\ncitizen=1',['tiles.png']=png},
    slate={['aw-ascii.txt']='wall=0',['tiles.png']=png},
    unread={['main.lua']='error("must never execute")'},
}
local fault,site,scans,reads,writes='','one',0,0,0
local saves={}
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local data={}
function data.read(path,default)
    assert(path=='anvilweave.ascii/preferences' and fault~='read')
    return copy(saves[site] or default)
end
function data.write(path,value)
    assert(path=='anvilweave.ascii/preferences' and fault~='write')
    writes=writes+1
    saves[site]=copy(value)
end
local function list(path,depth,follow)
    scans=scans+1
    assert(path==base and depth==0 and follow==false)
    if fault=='scan' then error('disk inaccessible') end
    local entries={{path='loose',isdir=false},{path='../escape',isdir=true}}
    for name in pairs(files) do entries[#entries+1]={path=name,isdir=true} end
    return entries
end
local media={}
function media.read_file(origin,rel,limit)
    local name=assert(origin:match('^@Q:/fixture/mods/([^/]+)/aw%-ascii%.txt$'))
    assert((rel=='aw-ascii.txt' and limit==65536) or (rel=='tiles.png' and limit==8388608))
    if rel=='tiles.png' then
        reads=reads+1
        if fault=='vanished' then return nil,'missing' end
        if fault=='replaced' then return 'bad' end
    end
    local bytes=files[name][rel]
    if not bytes then return nil,'missing' end
    return bytes
end
local function header(path,mode)
    assert(mode=='rb')
    local name=assert(path:match('^Q:/fixture/mods/([^/]+)/tiles%.png$'))
    local bytes=files[name]['tiles.png']
    if not bytes then return end
    return {
        seek=function(_,mode) return mode=='end' and #bytes or 0 end,
        read=function(_,n) assert(n==33);return bytes:sub(1,n) end,
        close=function() end,
    }
end
local root='internal/anvilweave/'
local deps={
    ['data']=data,['media-files']=media,['host-site']={loaded=function() return site~=nil end},
    ['host-time']={tick=function()return 1 end},['hosts']={},['host-items']={},['host-buildings']={},['host-jobs']={},['host-units']={},
}
for _,file in ipairs{'manifest','mapping','markers','projectile','patterns','encounter',
        'signals','effects','weather','smoke','surface','sky','wind','contact','river','optics','wake','climate','grove','meadow','orchard','canopy','arbor','forest','wild','habitat','goods','interior','rooms','decor','citadel','district','ward','keep','catalog','brush-atlas','brush','art'} do
    local mod=setmetatable({
        dfhack={getDFPath=function() return 'Q:\\fixture' end,filesystem={listdir_recursive=list}},
        io={open=header},df={},
        reqscript=function(name)
            assert(name:sub(1,#root)==root)
            return assert(deps[name:sub(#root+1)],name)
        end,
    },{__index=_G})
    assert(loadfile(dir..'/../'..file..'.lua','t',mod))()
    deps['ascii-v1/'..file]=mod
end

local api,live,opened=nil,{},0
local function open(p,bytes)
    assert(bytes==png)
    local shot=p.kind=='projectiles'
    local fx=p.kind=='effects'
    local sky=p.kind=='weather'
    local env=p.kind=='smoke' or p.kind=='surface' or p.kind=='sky' or p.kind=='river' or p.kind=='contact'
        or p.kind=='optics' or p.kind=='wake' or p.kind=='climate' or p.kind=='meadow' or p.kind=='grove' or p.kind=='orchard' or p.kind=='canopy' or p.kind=='arbor' or p.kind=='forest' or p.kind=='wild' or p.kind=='habitat' or p.kind=='goods' or p.kind=='interior' or p.kind=='rooms' or p.kind=='keep' or p.kind=='citadel' or p.kind=='decor'
    local actor=p.kind=='actors'
    if actor and fault=='open' then return nil,'capacity' end
    local key=p.id..'.'..p.kind..'.'..p.slot
    assert(not live[key],'tried to replace the live channel')
    opened=opened+1
    local h={key=key}
    live[key]=h
    function h:atlas(alias,path,tw,th)
        if p.kind=='keep' or p.kind=='citadel' or p.kind=='decor' or p.kind=='rooms' or p.kind=='interior' or p.kind=='goods' or p.kind=='habitat' or p.kind=='wild' or p.kind=='forest' or p.kind=='arbor' then
            assert(alias=='art' and path=='tiles.png' and tw==2 and th==2)
            return 128
        end
        if p.kind=='canopy' then
            assert(alias=='art' and path=='tiles.png' and tw==4 and th==2)
            return 64
        end
        if p.kind=='orchard' then
            assert(alias=='art' and path=='tiles.png' and tw==8 and th==4)
            return 16
        end
        assert(alias=='art' and path=='tiles.png' and tw==16 and th==16)
        if actor and fault=='atlas' then return nil,'decode' end
        return 2
    end
    function h:composition(policy)
        assert(policy.group==(env and p.kind..'.terrain' or sky and 'weather.terrain' or fx and 'effects.terrain' or shot and 'projectiles.terrain'
            or actor and 'actors.terrain' or 'terrain'))
        if actor and fault=='policy' then return nil,'policy_failed' end
        self.priority=policy.priority
        return true
    end
    function h:onRegion(fn,opts)
        assert(not actor and type(fn)=='function' and opts.watch=='terrain' and opts.budget_us>0)
        if fault=='region' then return nil,'unsupported_clock' end
        if fault=='reenter' then
            local ok,why=api.change('disable',p.id)
            assert(not ok and why=='busy')
        end
        return true
    end
    function h:onDelta(fn)
        assert((actor or env or (shot or fx or sky) and p.interpolate) and type(fn)=='function')
        self.delta=fn
        if fault=='delta' then return nil,'delta_failed' end
        if fault=='throw' then error('simulated callback bind failure') end
        return true
    end
    function h:status()
        return {closed=not live[key],visible=actor and 2 or 41,suppressed=actor and 1 or 3,
            pending=actor and 0 or 5,updates=actor and 3 or 1,error=self.err}
    end
    function h:stop()
        if not live[key] then return nil,'closed' end
        assert(live[key]==self)
        live[key]=nil
        return true
    end
    return h
end
api=deps['ascii-v1/art'].new(open,function() return fault=='drawing' end)
local function row(name)
    for _,r in ipairs(assert(api.list())) do
        if r.dir==name then return r end
    end
    error('no catalog row for '..name)
end
local function reject(reason,...)
    local ok,why,detail=api.change(...)
    assert(not ok and why==reason,tostring(why)..' expected '..reason)
    return detail
end
local function pair_of(slot,priority)
    local a,b=live['amber.ground.'..slot],live['amber.actors.'..slot]
    assert(a and b and a.priority==priority and b.priority==priority)
    local n=0
    for _ in pairs(live) do n=n+1 end
    assert(n==2,'staged channel leak')
    return a,b
end

-- No enabled IDs means no startup scan. Browsing reads headers only.
local ok,n=api.change('reload')
assert(ok and n==0 and scans==0)
local rows,err,token=api.list()
assert(#rows==2 and not err and rows[1].name=='Amber' and rows[1].tiles==2)
assert(rows[1].rules[1]=='citizen = 1' and not rows[1].active and not rows[1].enabled)
assert(opened==0 and writes==0 and reads==0)
reject('invalid_id','enable','../x')
reject('missing_pack','enable','unknown')
reject('invalid_priority','priority','amber',1000)
reject('stale_selection','enable','amber',nil,token)
files.collision={['aw-ascii.txt']='id=amber\nfloor=0',['tiles.png']=png}
assert(row('collision').error=='duplicate_id' and row('amber').error=='duplicate_id')
reject('duplicate_id','enable','amber')
files.collision=nil
files.bad={['aw-ascii.txt']='floor=0\nitem.NOPE=1\nnot_a_rule=0',['tiles.png']=png}
assert(row('bad').error=='unknown_rule' and row('bad').detail:find('line 2',1,true))
files.bad['aw-ascii.txt']='floor=2'
reject('invalid_index','enable','bad')
files.bad['aw-ascii.txt']='floor=0\nfloor=1'
assert(row('bad').error=='duplicate_key')
files.bad=nil
for i=1,255 do files['pack'..i]=files.slate end
reject('pack_limit','enable','amber')
for i=1,255 do files['pack'..i]=nil end
assert(opened==0 and writes==0 and reads==0)

-- Preferences are isolated per fortress. Invalid or inaccessible data must
-- never be replaced by a default or written through a failed enable.
site=nil
reject('no_fortress','enable','amber')
site='one'
saves.one={version=1,enabled={amber=true},priority={amber=-1}}
reject('preferences_unavailable','enable','amber')
assert(saves.one.priority.amber==-1 and writes==0)
saves.one=nil
fault='read'
reject('preferences_unavailable','enable','amber')
fault='write'
reject('save_failed','enable','amber')
assert(not next(live) and not saves.one)
fault=''
assert(api.change('priority','amber',0))
assert(not next(live) and row('amber').pinned and row('amber').priority==0)
fault='reenter'
assert(api.change('enable','amber',nil,row('amber').revision))
fault=''
local a,b=pair_of(0,0)
local live_row=row('amber')
assert(live_row.enabled and live_row.active and live_row.current==0)
assert(live_row.visible==43 and live_row.suppressed==4 and live_row.pending==5 and live_row.updates==4)
b.err='callback_failed'
assert(row('amber').render_error=='callback_failed')
b.err=nil

-- Fail both before staging and in each step of a two-channel replacement.
-- Old render handles and the stored priority must survive every failure.
local before=writes
local original=files.amber['aw-ascii.txt']
files.amber['aw-ascii.txt']='format=6\ncitizen[part:torso,item:SHOES]=0'
assert(reject('invalid_condition','reload','amber'):find('line 2',1,true))
assert(row('amber').active and row('amber').error=='invalid_condition')
assert(pair_of(0,0)==a and before==writes)
files.amber['aw-ascii.txt']=original
fault='drawing'
reject('busy','disable','amber')
local reset,reason=api.reset()
assert(not reset and reason=='busy' and pair_of(0,0)==a)
for bad,reason in pairs{vanished='missing',replaced='invalid_png',open='capacity',atlas='decode',
        policy='policy_failed',region='unsupported_clock',delta='delta_failed',throw='activation_failed',
        write='save_failed',scan='inventory_unavailable'} do
    fault=bad
    reject(reason,'priority','amber',71)
    fault=''
    local x,y=pair_of(0,0)
    assert(x==a and y==b and saves.one.priority.amber==0 and writes==before)
end
fault='write'
reject('save_failed','disable','amber')
fault=''
assert(pair_of(0,0)==a)
assert(api.change('priority','amber',999))
pair_of(1,999)
assert(api.change('priority','amber',nil))
pair_of(0,5)
assert(not row('amber').pinned)
files.amber['aw-ascii.txt']='priority=17\nfloor=0\ncitizen=1'
before=writes
assert(api.change('reload','amber'))
a,b=pair_of(1,17)
assert(writes==before and not row('amber').error)
assert(b:stop() and row('amber').closed and not row('amber').active)
assert(api.change('reload','amber'))
a,b=pair_of(0,17)
assert(row('amber').active)

-- One broken pack does not prevent another from reloading. The manager
-- still accepts disable when a directory or even the entire scan vanishes.
assert(api.change('enable','slate'))
local other=assert(live['slate.ground.0'])
files.duplicate={['aw-ascii.txt']='id=amber\nfloor=0',['tiles.png']=png}
before=writes
local detail=reject('reload_incomplete','reload')
assert(detail:find('amber duplicate_id',1,true))
assert(row('amber').active and not row('duplicate').active and row('duplicate').visible==0)
assert(live[a.key]==a and live[b.key]==b and not live[other.key] and live['slate.ground.1'])
assert(saves.one.enabled.amber and writes==before)
files.duplicate=nil
local amber=files.amber
files.amber=nil
reject('missing_pack','reload','amber')
assert(row('?').id=='amber' and row('?').active and row('?').error=='missing_pack')
fault='scan'
assert(api.change('disable','amber'))
fault=''
assert(not live[a.key] and not live[b.key] and not saves.one.enabled.amber)
files.amber=amber
api.reset()
assert(not next(live) and saves.one.enabled.slate and not row('slate').active)
site='two'
before=scans
assert(api.change('reload') and before==scans and not next(live))
site='one'
ok,n=api.change('reload')
assert(ok and n==1 and row('slate').active and not row('amber').enabled)
api.reset()
assert(not next(live))
-- A normal graphics Packs page does not even load the optional manager.
local loads=0
local view=setmetatable({
    dfhack={screen={inGraphicsMode=function()return true end}},
    reqscript=function(path)
        assert(path=='anvilweave-ascii')
        loads=loads+1
        return {packs=function()return api end}
    end,
},{__index=_G})
assert(loadfile(dir..'/../art-view.lua','t',view))()
local regular={{id='ordinary'}}
before=scans
local result,heading=view.extend(regular,'Resources')
assert(result==regular and #result==1 and heading=='Resources' and loads==0 and scans==before)
view.dfhack.screen=nil
result,heading=view.extend(regular,'Resources')
assert(result==regular and #result==1 and heading=='Resources' and loads==0 and scans==before)
view.dfhack.screen={inGraphicsMode=function()return false end}
result,heading=view.extend(regular,'Resources')
assert(#result==6 and result[1].id=='ordinary' and result[5].studio and result[6].id=='ascii/reload')
assert(loads==1 and scans==before+1)
do
    local row=result[4]
    assert(row.id=='ascii/@scan' and row.fort_scan and row.action=='Scan')
    local called=0
    view.CR_OK,view.COLOR_LIGHTGREEN,view.COLOR_LIGHTRED=0,10,12
    view.dfhack.run_command_silent=function(cmd)
        assert(cmd=='aw-art scan')
        called=called+1
        if called==1 then return 'Exported',0 end
        return 'no_enclosed_floor\nignored',1
    end
    local w={guard=function(_,fn)return fn()end,message=function(self,msg,pen)self.msg,self.pen=msg,pen end}
    assert(not pcall(view.submit,w,row) and called==0)
    w.item=row
    view.priority(w,row)
    assert(called==0)
    view.submit(w,row)
    assert(w.pen==10 and w.msg:find('aw-fort.json',1,true))
    view.submit(w,row)
    assert(w.pen==12 and w.msg=='no_enclosed_floor' and called==2)
    for _,it in ipairs(view.extend({},'Packs','ascii/test'))do assert(not it.fort_scan)end
end
print('PASS graphics and unknown modes skip optional pack scans, Classic lists packs')
print('PASS ASCII catalog, duplicate IDs, isolated preferences, staged rollback, partial reload and closed handles')

-- A mixed map / projectile pack is installed transactionally. The first
-- illegal height must leave the previous dynamic provider in service.
files.bolt={['aw-ascii.txt']='format=10\nlayer=32726\nfloor=0\nprojectile[dir:auto,trail:2]=1',['tiles.png']=png}
assert(api.change('enable','bolt'))
local h=assert(live['bolt.projectiles.0'])
assert(live['bolt.ground.0'] and row('bolt').active and row('bolt').projectiles==1)
files.bolt['aw-ascii.txt']='format=10\nlayer=32727\nfloor=0\nprojectile[dir:auto,trail:2]=1'
reject('range','reload','bolt')
assert(live[h.key]==h and row('bolt').active)
assert(api.change('disable','bolt') and not live[h.key] and not live['bolt.ground.0'])
print('PASS mixed projectile pack, separate group, high-layer rollback and unload')

-- Share a visible target between two shooters. Neither shot is evidence of
-- a hit. The only effect on the target cell is an independent spell cue.
local fx=deps['ascii-v1/effects']
local block={designation={},flows={}}
for x=5,7 do block.designation[x]={[6]={hidden=false}} end
deps.hosts.tile_block=function()return block end
deps.hosts.is_active=function()return true end
deps.hosts.is_alive=function()return true end
deps.hosts.is_citizen=function()return true end
deps.hosts.unit_position=function(u)return u.x,6,0 end
fx.dfhack.units={isVisible=function(u)return not u.hidden end}
fx.df.flow_type={[0]='Dragonfire',Dragonfire=0}
local function shooter(id,x)
    return {id=id,x=x,flags1={caged=false},actions={{type=7,id=19,
        data={shootrangedweapon={movewait=1,target_unid=9}}}}}
end
local target={id=9,x=7,flags1={caged=false},actions={}}
fx.df.global={world={units={active={shooter(1,5),shooter(2,6),target}}}}
deps['ascii-v1/encounter'].df.unit_action_type={[7]='ShootRangedWeapon'}
files.flare={['tiles.png']=png,['aw-ascii.txt']=[[
format=10
layer=32725
effect[flow:Dragonfire]=0|1
effect[event:shot,style:burst]=1
effect[spell:WIND,style:rise,count:3,life:5]=1
]]}
assert(api.change('enable','flare'))
local handle=assert(live['flare.effects.0'])
local info=row('flare')
assert(info.active and info.fx_rules==3 and info.particles==2 and info.spells==1 and info.variants==1)
assert(api.accepts_effect('WIND'))
local viewport={x1=0,x2=15,y1=0,y2=15,z=0}
assert(deps['ascii-v1/signals'].push('sample','WIND',7,6,0,1))
local edits,removed=handle.delta(viewport)
local counts={}
for _,particle in ipairs(edits) do
    assert(particle.layer==32767 and particle.index==1)
    counts[particle.x]=(counts[particle.x] or 0)+1
end
assert(#edits==11 and #removed==0 and counts[5]==4 and counts[6]==4 and counts[7]==3)
assert(not handle.delta(viewport))
target.hidden=true
edits,removed=handle.delta(viewport)
assert(#edits==0 and #removed==8)
block.designation[7][6].hidden=true
edits,removed=handle.delta(viewport)
assert(#edits==0 and #removed==3)
files.flare['aw-ascii.txt']=files.flare['aw-ascii.txt']:gsub('32725','32726')
reject('range','reload','flare')
assert(live[handle.key]==handle and api.accepts_effect('WIND'))
assert(api.change('disable','flare') and not api.accepts_effect('WIND') and not live[handle.key])
print('PASS simulated mixed effects, two shooters, visible target, hidden tiles and effect pack rollback')

-- Simultaneous weather and four tracks use two independent channels. A
-- malformed change cannot silently stop the live spell or the weather.
local storm=[[format=10
layer=32725
weather[kind:rain,wind:-2,track:2]=1
effect[spell:STORM,track:1,style:glow,radius:4,life:16]=0
effect[spell:STORM,track:2,style:burst,reach:1,life:4]=1
effect[spell:STORM,track:3,style:ring,reach:2,life:6,delay:4]=1
effect[spell:STORM,track:4,style:rise,reach:3,life:6,delay:10]=1
]]
files.storm={['tiles.png']=png,['aw-ascii.txt']=storm}
assert(api.change('enable','storm'))
local summary=row('storm')
assert(summary.active and summary.weather==1 and summary.glows==1 and summary.fx_tracks==4
    and summary.travelling==3 and summary.particles==3 and summary.spells==4)
local rain=assert(live['storm.weather.0'])
local cast=assert(live['storm.effects.0'])
for _,pair in ipairs{
    {'duplicate_condition',storm..'effect[spell:STORM,style:still]=0\n'},
    {'duplicate_condition',storm..'weather[kind:rain,track:2]=0\n'},
    {'range',storm:gsub('32725','32726')},
    {'invalid_condition',storm:gsub('delay:10','delay:11')},
    {'invalid_condition',storm:gsub('track:4','track:5')},
    {'invalid_condition',storm:gsub('wind:%-2','wind:3')},
} do
    files.storm['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','storm')
    assert(live[rain.key]==rain and live[cast.key]==cast and api.accepts_effect('STORM'))
end
assert(api.change('disable','storm') and not api.accepts_effect('STORM'))
assert(not live[rain.key] and not live[cast.key])
print('PASS simulated mixed weather and four tracks, group policy, validation and rollback')

-- The new channels, terrain, weather and a spell can be supplied by a
-- single independent data pack. No game tables needed to parse its rules.
deps['ascii-v1/smoke'].df.flow_type={[5]='Smoke',Smoke=5}
local environment=[[format=10
tile=16x16
layer=32725
floor=0
smoke[kind:Smoke,count:4]=1
surface[kind:water]=0,1@3
surface[kind:snow]=1
sky[kind:dusk,alpha:37]=0
sky[kind:night]=1
weather[kind:rain]=0
effect[spell:SUN,style:glow]=0
]]
files.river={['tiles.png']=png,['aw-ascii.txt']=environment}
assert(api.change('enable','river'))
local pack=row('river')
assert(pack.active and pack.smoke==1 and pack.surface==2 and pack.sky==2 and pack.weather==1)
assert(pack.budget_skipped==0 and pack.animations==1 and api.accepts_effect('SUN'))
local river=live['river.surface.0']
assert(river and live['river.smoke.0'] and live['river.sky.0'] and live['river.weather.0'])
for _,pair in ipairs{
    {'duplicate_condition',environment..'surface[kind:water,alpha:2]=1\n'},
    {'duplicate_condition',environment..'sky[kind:night,alpha:2]=1\n'},
    {'duplicate_condition',environment..'smoke[kind:Smoke]=0\n'},
    {'invalid_condition',environment:gsub('kind:water','kind:dust')},
    {'invalid_condition',environment:gsub('count:4','count:9')},
    {'format_required',environment:gsub('format=10','format=9')},
    {'range',environment:gsub('layer=32725','layer=32726')},
} do
    files.river['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','river')
    assert(live[river.key]==river and api.accepts_effect('SUN'))
end
assert(api.change('disable','river') and not api.accepts_effect('SUN'))
assert(not live[river.key] and not live['river.smoke.0'] and not live['river.sky.0'])
print('PASS simulated mixed environment, six channels, animated water, format gate and rollback')

-- Brooklight: new and legacy channels must load and roll back together.
local brook=environment:gsub('Smoke,count:4','Smoke,count:4,wind:auto'):gsub('kind:rain','kind:rain,wind:auto'):gsub('style:glow','style:glow,occlude:walls')..[[river[kind:current,dir:ne]=1
river[kind:bank,mask:7]=1
river[kind:drop,height:2]=1
contact[kind:firewater]=1
contact[kind:steam]=0
contact[kind:shade]=1
]]
files.brook={['tiles.png']=png,['aw-ascii.txt']=brook}
assert(api.change('enable','brook'))
local b=row('brook')
assert(b.active and b.river==3 and b.contact==3 and b.auto_wind==2 and b.wall_glows==1)
assert(b.budget_skipped==0 and b.surface==2 and b.weather==1 and b.smoke==1)
local water,shore=assert(live['brook.river.0']),assert(live['brook.contact.0'])
for _,pair in ipairs{
    {'duplicate_condition',brook..'river[kind:bank,mask:7,alpha:4]=0\n'},
    {'duplicate_condition',brook..'contact[kind:steam,alpha:99]=1\n'},
    {'invalid_condition',brook:gsub('mask:7','mask:16')},
    {'invalid_condition',brook:gsub('kind:shade','kind:rain')},
    {'invalid_condition',brook:gsub('wind:auto','wind:random')},
    {'invalid_condition',brook:gsub('occlude:walls','occlude:everything')},
    {'format_required',brook:gsub('format=10','format=9')},
} do
    files.brook['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','brook')
    assert(live[water.key]==water and live[shore.key]==shore and api.accepts_effect('SUN'))
end
assert(api.change('disable','brook') and not api.accepts_effect('SUN'))
assert(not live[water.key] and not live[shore.key])
print('PASS simulated river, contact, wall glow and wind pack activation and rollback')

-- Eco pack. Keep the last valid set of channels on a bad reload.
local eco=[[format=10
tile=16x16
surface[kind:water]=0
optics[kind:reflection]=1,0@3
optics[kind:refraction]=0
wake[kind:splash]=1
wake[kind:ripple]=0
wake[kind:wade]=1
climate[kind:thaw]=0
climate[kind:autumn]=1
]]
files.eco={['tiles.png']=png,['aw-ascii.txt']=eco}
assert(api.change('enable','eco'))
local p=row('eco')
assert(p.active and p.optics==2 and p.wake==3 and p.climate==2 and p.surface==1 and p.animations==1)
local handles={}
for _,name in ipairs{'surface','optics','wake','climate'} do
    local key='eco.'..name..'.0'
    handles[key]=assert(live[key])
end
for _,pair in ipairs{
    {'duplicate_condition',eco..'climate[kind:thaw,alpha:21]=1\n'},
    {'duplicate_condition',eco..'optics[kind:reflection,alpha:124]=1\n'},
    {'duplicate_condition',eco..'wake[kind:splash,alpha:255]=1\n'},
    {'invalid_condition',eco:gsub('kind:reflection','kind:cloud')},
    {'invalid_condition',eco:gsub('kind:wade','kind:swim')},
    {'invalid_condition',eco:gsub('kind:thaw','kind:summer,alpha:0')},
    {'format_required',eco:gsub('format=10','format=9')},
} do
    files.eco['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','eco')
    for k,h in pairs(handles) do assert(live[k]==h) end
end
assert(api.change('disable','eco'))
for k in pairs(handles) do assert(not live[k]) end
print('PASS optics, wake and climate groups, validation and transactional reload')

local woodland=[[format=10
tile=16x16
grove[kind:n]=1
grove[kind:leaf]=1,0@3
meadow[kind:grass]=0
meadow[kind:step]=1,0@2
]]
files.woodland={['tiles.png']=png,['aw-ascii.txt']=woodland}
assert(api.change('enable','woodland'))
local woods=row('woodland')
assert(woods.active and woods.grove==2 and woods.meadow==2 and woods.animations==2)
local canopy,turf=assert(live['woodland.grove.0']),assert(live['woodland.meadow.0'])
for _,pair in ipairs{
    {'duplicate_condition',woodland..'grove[kind:leaf,alpha:1]=0\n'},
    {'duplicate_condition',woodland..'meadow[kind:step,alpha:64]=0\n'},
    {'invalid_condition',woodland:gsub('kind:grass','kind:frost')},
    {'invalid_condition',woodland:gsub('kind:leaf','kind:star')},
    {'format_required',woodland:gsub('format=10','format=9')},
} do
    files.woodland['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','woodland')
    assert(live['woodland.grove.0']==canopy and live['woodland.meadow.0']==turf)
end
assert(api.change('disable','woodland'))
assert(not live['woodland.grove.0'] and not live['woodland.meadow.0'])
print('PASS grove and meadow groups, animation, invalid manifest and transactional reload')

local orchard=[[format=10
tile=8x4
orchard[kind:tree]=0
orchard[kind:tree,species:APPLE,season:winter]=5
orchard[kind:fruit,species:APPLE]=12
orchard[kind:young]=13
orchard[kind:sapling]=14
orchard[kind:bloom]=15
]]
files.orchard={['tiles.png']=png,['aw-ascii.txt']=orchard}
assert(api.change('enable','orchard'))
assert(row('orchard').orchard==6)
local active_tree=assert(live['orchard.orchard.0'])
for _,pair in ipairs{
    {'invalid_index',orchard:gsub('tree%]=0','tree]=0,1@2')},
    {'invalid_condition',orchard:gsub('APPLE','lower')},
    {'invalid_condition',orchard:gsub('kind:bloom','kind:bloom,stage:mature')},
    {'invalid_condition',orchard:gsub('kind:tree','kind:tree,season:hot')},
    {'duplicate_condition',orchard..'orchard[season:winter,kind:tree,species:APPLE,alpha:77]=1\n'},
    {'rectangle_bounds',orchard:gsub('tree%]=0','tree]=2')},
    {'rectangle_bounds',orchard:gsub('winter%]=5','winter]=8')},
    {'format_required',orchard:gsub('format=10','format=9')},
} do
    files.orchard['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','orchard')
    assert(live['orchard.orchard.0']==active_tree)
end
assert(api.change('disable','orchard') and not live['orchard.orchard.0'])
print('PASS orchard catalog, implicit 3x3 geometry, conditions and reload rollback')

local canopy=[[format=10
tile=4x2
canopy[kind:tree]=0
canopy[kind:crown,level:2]=40
canopy[kind:vine,species:PEAS]=41
canopy[kind:harvest]=42,43,44,45@2
canopy[kind:fell]=46,47,48,49@2
]]
files.canopy={['tiles.png']=png,['aw-ascii.txt']=canopy}
assert(api.change('enable','canopy'))
assert(row('canopy').canopy==5 and row('canopy').animations==2)
local active_canopy=assert(live['canopy.canopy.0'])
for _,pair in ipairs{
    {'invalid_index',canopy:gsub('tree%]=0','tree]=0,1@2')},
    {'invalid_index',canopy:gsub('tree%]=0','tree]=0|1')},
    {'invalid_condition',canopy:gsub('level:2','level:0')},
    {'invalid_condition',canopy:gsub('kind:tree','kind:tree,level:1')},
    {'invalid_condition',canopy:gsub('PEAS','lower')},
    {'duplicate_condition',canopy..'canopy[level:2,kind:crown,alpha:200]=1\n'},
    {'rectangle_bounds',canopy:gsub('tree%]=0','tree]=4')},
    {'rectangle_bounds',canopy:gsub('tree%]=0','tree]=32')},
    {'format_required',canopy:gsub('format=10','format=9')},
} do
    files.canopy['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','canopy')
    assert(live['canopy.canopy.0']==active_canopy)
end
assert(api.change('disable','canopy') and not live['canopy.canopy.0'])
print('PASS canopy implicit 5x5 atlas, work timelines, bounds, duplicate conditions and rollback')

local arbor=[[format=10
tile=2x2
arbor[kind:tree]=0
arbor[kind:join,mask:0]=40
arbor[kind:fall,phase:1,side:left]=38
arbor[kind:pick]=42,43,44,45@2
]]
files.arbor={['tiles.png']=png,['aw-ascii.txt']=arbor}
assert(api.change('enable','arbor'))
assert(row('arbor').arbor==4 and row('arbor').animations==1)
local active_arbor=assert(live['arbor.arbor.0'])
for _,pair in ipairs{
    {'invalid_index',arbor:gsub('tree%]=0','tree]=0,1@2')},
    {'invalid_index',arbor:gsub('tree%]=0','tree]=0|1')},
    {'invalid_condition',arbor:gsub('mask:0','mask:16')},
    {'invalid_condition',arbor:gsub('phase:1','phase:6')},
    {'invalid_condition',arbor:gsub(',side:left','')},
    {'duplicate_condition',arbor..'arbor[mask:0,kind:join,alpha:200]=1\n'},
    {'rectangle_bounds',arbor:gsub('left%]=38','left]=39')},
    {'rectangle_bounds',arbor:gsub('left%]=38','left]=48')},
    {'format_required',arbor:gsub('format=10','format=9')},
} do
    files.arbor['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','arbor')
    assert(live['arbor.arbor.0']==active_arbor)
end
assert(api.change('disable','arbor') and not live['arbor.arbor.0'])
print('PASS arbor 10x6 bounds, work animation and failed reload rollback')

local forest=[[format=10
tile=2x2
forest[kind:tree]=0
forest[kind:burning]=5
forest[kind:dead]=10
forest[kind:flame]=42,43,44,45@2
forest[kind:drop]=46,47,48,49@2
]]
files.forest={['tiles.png']=png,['aw-ascii.txt']=forest}
assert(api.change('enable','forest'))
assert(row('forest').forest==5 and row('forest').animations==2)
local active_forest=assert(live['forest.forest.0'])
for _,pair in ipairs{
    {'invalid_index',forest:gsub('tree%]=0','tree]=0,1@2')},
    {'invalid_index',forest:gsub('flame%]=42,43,44,45@2','flame]=42|43')},
    {'invalid_condition',forest:gsub('dead','scorch')},
    {'duplicate_condition',forest..'forest[alpha:200,kind:dead]=1\n'},
    {'rectangle_bounds',forest:gsub('dead%]=10','dead]=12')},
    {'format_required',forest:gsub('format=10','format=9')},
} do
    files.forest['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','forest')
    assert(live['forest.forest.0']==active_forest)
end
assert(api.change('disable','forest') and not live['forest.forest.0'])
print('PASS forest tree rectangles, local and global animation and failed reload rollback')

local wild=[[format=10
tile=2x2
wild[kind:front,mask:5]=0
wild[kind:blaze]=4,5,6,7@2
wild[kind:sprout]=11,13,14,12@2
wild[kind:stack,group:wood,tier:2]=15
]]
files.wild={['tiles.png']=png,['aw-ascii.txt']=wild}
assert(api.change('enable','wild'))
assert(row('wild').wild==4 and row('wild').animations==2)
local active_wild=assert(live['wild.wild.0'])
for _,pair in ipairs{
    {'invalid_index',wild:gsub('5%]=0','5]=0,1@2')},
    {'invalid_condition',wild:gsub('mask:5','mask:16')},
    {'invalid_condition',wild:gsub(',tier:2','')},
    {'invalid_condition',wild:gsub('group:wood','group:trees')},
    {'duplicate_condition',wild..'wild[alpha:55,mask:5,kind:front]=0\n'},
    {'format_required',wild:gsub('format=10','format=9')},
} do
    files.wild['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','wild')
    assert(live['wild.wild.0']==active_wild)
end
assert(api.change('disable','wild') and not live['wild.wild.0'])
print('PASS wild single-tile sprout clocks without rectangles, conditions, animation and reload')

local habitat=[[format=10
tile=2x2
habitat[kind:stage,stage:soil]=0
habitat[kind:zone,mask:15]=1
habitat[kind:load,tier:0]=2
habitat[kind:stain,fluid:mud,tier:3]=3
habitat[kind:item,group:gear,material:wood,quality:6,tier:3]=4
]]
files.habitat={['tiles.png']=png,['aw-ascii.txt']=habitat}
assert(api.change('enable','habitat'))
assert(row('habitat').habitat==5 and row('habitat').animations==0)
local original=assert(live['habitat.habitat.0'])
for _,pair in ipairs{
    {'invalid_index',habitat:gsub('soil%]=0','soil]=1,2@2')},
    {'invalid_condition',habitat:gsub('mask:15','mask:16')},
    {'invalid_condition',habitat:gsub('soil','bare')},
    {'invalid_condition',habitat:gsub('group:gear','group:tools')},
    {'invalid_condition',habitat:gsub('quality:6','quality:7')},
    {'invalid_condition',habitat:gsub('quality:6','quality:06')},
    {'invalid_condition',habitat:gsub('material:wood','material:wood,key:1')},
    {'invalid_condition',habitat:gsub('fluid:mud','fluid:rain')},
    {'invalid_condition',habitat:gsub('zone,mask','zone,tier:1,mask')},
    {'duplicate_condition',habitat..'habitat[alpha:10,tier:0,kind:load]=2\n'},
    {'format_required',habitat:gsub('format=10','format=9')},
} do
    files.habitat['aw-ascii.txt']=pair[2]
    reject(pair[1],'reload','habitat')
    assert(live['habitat.habitat.0']==original)
end
assert(api.change('disable','habitat'))
print('PASS habitat format, selectors and failed reload rollback')

-- Goods format coverage
do
    local config=[[format=10
tile=2x2
goods[kind:item,type:WEAPON,subtype:ITEM_WEAPON_AXE_BATTLE]=0
goods[kind:item,type:ROUGH,mineral:RUBY]=1
goods[kind:inside,content:nested]=2
goods[kind:zone,class:bars_blocks]=3
goods[kind:wear,level:2]=4
goods[kind:rot]=5
]]
    files.goods={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','goods'))
    assert(row('goods').goods==6 and row('goods').animations==0)
    local installed=assert(live['goods.goods.0'])
    for _,pair in ipairs{
        {'invalid_index',config:gsub('rot%]=5','rot]=0,1@2')},
        {'invalid_condition',config:gsub('nested','none')},
        {'invalid_condition',config:gsub('bars_blocks','building')},
        {'invalid_condition',config:gsub('level:2','level:0')},
        {'invalid_condition',config:gsub('mineral:RUBY','mineral:Ruby')},
        {'invalid_condition',config:gsub('mineral:RUBY','mineral:RUBY,subtype:A')},
        {'invalid_condition',config:gsub('mineral:RUBY','mineral:RUBY,mineral:RUBY')},
        {'invalid_condition',config:gsub('kind:rot','kind:rot,alpha:256')},
        {'invalid_condition',config:gsub('kind:rot','kind:rot,tier:2')},
        {'duplicate_condition',config..'goods[alpha:12,kind:rot]=2\n'},
        {'duplicate_condition',config..'goods[mineral:RUBY,type:ROUGH,kind:item]=2\n'},
        {'format_required',config:gsub('format=10','format=9')},
    } do
        files.goods['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','goods')
        assert(live['goods.goods.0']==installed)
    end
    assert(api.change('disable','goods') and not live['goods.goods.0'])
    print('PASS goods RAW selectors, malformed subtypes, opacity and failed reload rollback')
end
-- Interiors format coverage
do
    local config=[[format=10
tile=2x2
interior[kind:fixture,type:Bed]=0
interior[kind:station,type:Kitchen]=1
interior[kind:production,state:working]=2
interior[kind:exhibit,group:gem]=3
interior[kind:food,type:FOOD,subtype:ITEM_FOOD_STEW]=4
interior[kind:pantry,type:DRINK,source:BARLEY]=5
]]
    files.indoor={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','indoor'))
    assert(row('indoor').interior==6 and row('indoor').animations==0)
    local current=assert(live['indoor.interior.0'])
    for _,pair in ipairs{
        {'invalid_index',config:gsub('BARLEY%]=5','BARLEY]=1,2@2')},
        {'invalid_condition',config:gsub('type:Bed','type:Chairman')},
        {'invalid_condition',config:gsub('type:Kitchen','type:kitchen')},
        {'invalid_condition',config:gsub('state:working','state:fetching')},
        {'invalid_condition',config:gsub('group:gem','group:bar')},
        {'invalid_condition',config:gsub('source:BARLEY','source:BARLEY,subtype:A')},
        {'invalid_condition',config:gsub('DRINK','MIXED')},
        {'invalid_condition',config:gsub('type:FOOD','type:WEAPON')},
        {'invalid_condition',config:gsub('kind:production','kind:production,alpha:0')},
        {'invalid_condition',config:gsub('kind:fixture','kind:fixture,foo:1')},
        {'duplicate_condition',config..'interior[state:working,kind:production,alpha:88]=4\n'},
        {'duplicate_condition',config..'interior[source:BARLEY,kind:pantry,type:DRINK]=4\n'},
        {'format_required',config:gsub('format=10','format=9')},
    } do
        files.indoor['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','indoor')
        assert(live['indoor.interior.0']==current)
    end
    assert(api.change('disable','indoor') and not live['indoor.interior.0'])
    print('PASS interior selectors, invalid condition and failed reload rollback')
end

-- Combined ordering, rollback and the only clock in the room channel.
do
    local config=[[format=10
tile=2x2
rooms[kind:zone,type:Office]=0
rooms[kind:base,type:Table]=1
rooms[kind:join,type:Table,mask:15]=2
rooms[kind:finish,material:metal]=3
rooms[kind:work,state:working]=4,5@4
rooms[kind:lamp,type:Statue]=6
rooms[kind:glow,tier:1]=7
rooms[kind:gate,type:Hatch,state:open]=8
interior[kind:exhibit,group:book]=9
]]
    files.loft={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','loft'))
    assert(row('loft').rooms==8 and row('loft').animations==1 and row('loft').interior==1)
    local current=assert(live['loft.rooms.0'])
    for _,pair in ipairs{
        {'invalid_condition',config:gsub('type:Office','type:Generic')},
        {'invalid_condition',config:gsub('mask:15','mask:16')},
        {'invalid_condition',config:gsub('type:Hatch','type:WindowGlass')},
        {'invalid_index',config:gsub('state:working','state:idle')},
        {'invalid_index',config:gsub('tier:1%]=7','tier:1]=6,7@5')},
        {'duplicate_condition',config..'rooms[type:Office,kind:zone,alpha:45]=1\n'},
    } do
        files.loft['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','loft')
        assert(live['loft.rooms.0']==current and live['loft.interior.0'])
    end
    assert(api.change('disable','loft') and not live['loft.rooms.0'] and not live['loft.interior.0'])
    print('PASS rooms animation, invalid bindings, side-by-side exhibits and atomic reload')
end

-- Two channels in one atlas. Test rectangle bounds on later frames too.
do
    local config=[[format=10
tile=2x2
decor[kind:wall,material:stone]=0
decor[kind:floor,material:wood]=1
decor[kind:seam,mask:5]=2
decor[kind:threshold,mask:15]=3
decor[kind:border,mask:4]=4
rooms[kind:base,type:Table]=5
decor[kind:trim,tier:1]=6
decor[kind:meal,action:eat]=7
decor[kind:serving,group:both]=8
decor[kind:shop,type:Kitchen,state:working]=16,19@4
]]
    files.parlor={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','parlor'))
    assert(row('parlor').decor==9 and row('parlor').animations==1 and row('parlor').rooms==1)
    local current=assert(live['parlor.decor.0'])
    for _,pair in ipairs{
        {'invalid_condition',config:gsub('mask:15','mask:16')},
        {'invalid_condition',config:gsub('mask:5','mask:0')},
        {'invalid_condition',config:gsub('material:wood','material:copper')},
        {'invalid_condition',config:gsub('tier:1','tier:4')},
        {'invalid_condition',config:gsub('action:eat','action:sit')},
        {'invalid_condition',config:gsub('group:both','group:empty')},
        {'invalid_index',config:gsub('state:working','state:rest')},
        {'duplicate_condition',config..'decor[type:Kitchen,kind:shop,state:working,alpha:45]=4\n'},
        {'rectangle_bounds',config:gsub('16,19','16,30')},
        {'rectangle_bounds',config:gsub('16,19','16,96')},
        {'format_required',config:gsub('format=10','format=9')},
    } do
        files.parlor['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','parlor')
        assert(live['parlor.decor.0']==current and live['parlor.rooms.0'])
    end
    assert(api.change('disable','parlor') and not live['parlor.decor.0'] and not live['parlor.rooms.0'])
    print('PASS decor cross-channel reload, animated rectangles and invalid selectors')
end

do
    local config=[[format=10
tile=2x2
decor[kind:facade,type:TradeDepot,size:5x5]=0
decor[kind:facade,type:Workshop,size:3x4]=6
decor[kind:use,action:sleep]=14,15@4
decor[kind:footprint,type:FarmPlot,mask:0]=16
decor[kind:value,tier:1]=17
decor[kind:style,type:Bedroom]=18
]]
    files.estate={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','estate'))
    local current=assert(live['estate.decor.0'])
    assert(row('estate').decor==6 and row('estate').animations==1)
    for _,pair in ipairs{
        {'rectangle_bounds',config:gsub('5x5%]=0','5x5]=12')},
        {'rectangle_bounds',config:gsub('3x4%]=6','3x4]=86')},
        {'invalid_index',config:gsub('5x5%]=0','5x5]=0,6@4')},
        {'invalid_condition',config:gsub('3x4','3x0')},
        {'invalid_condition',config:gsub('mask:0','mask:16')},
        {'duplicate_condition',config..'decor[size:5x5,type:TradeDepot,kind:facade,alpha:140]=1\n'},
    } do
        files.estate['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','estate')
        assert(live['estate.decor.0']==current)
    end
    assert(api.change('disable','estate') and not live['estate.decor.0'])
    print('PASS Estate arbitrary footprint, timed use, bounds and reload rollback')
end

do
    local config=[[format=10
tile=2x2
citadel[kind:facade,type:TradeDepot,size:5x5]=0
citadel[kind:lift,direction:R,state:raising]=6,7@3
citadel[kind:shade,area:outdoor,mask:2]=12
decor[kind:style,type:Bedroom]=14
]]
    files.keep={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','keep'))
    local current=assert(live['keep.citadel.0'])
    assert(row('keep').citadel==3 and row('keep').animations==1 and row('keep').decor==1)
    for _,pair in ipairs{
        {'rectangle_bounds',config:gsub('5x5%]=0','5x5]=12')},
        {'rectangle_bounds',config:gsub('5x5%]=0','5x5]=80')},
        {'invalid_index',config:gsub('5x5%]=0','5x5]=0,6@4')},
        {'invalid_condition',config:gsub('5x5','33x1')},
        {'invalid_condition',config:gsub('raising','raised')},
        {'invalid_condition',config:gsub('mask:2','mask:0')},
        {'duplicate_condition',config..'citadel[area:outdoor,alpha:80,mask:2,kind:shade]=13\n'},
    } do
        files.keep['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','keep')
        assert(live['keep.citadel.0']==current and live['keep.decor.0'])
    end
    assert(api.change('disable','keep') and not live['keep.citadel.0'])
    print('PASS Citadel cross-channel reload, selector bounds and animation scope')
end

do
    local config=[[format=10
tile=2x2
keep[kind:floor,size:7x5,level:1]=0
keep[kind:cap,size:7x5]=7
keep[kind:condition,state:breaking]=100,101@3
citadel[kind:link,state:linked]=90
]]
    files.castle={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','castle'))
    local current=assert(live['castle.keep.0'])
    assert(row('castle').keep==3 and row('castle').animations==1 and row('castle').citadel==1)
    assert(api.roofs()=='auto' and api.roofs('hide')=='hide' and not api.roofs('yes') and api.roofs()=='hide')
    for _,pair in ipairs{
        {'rectangle_bounds',config:gsub('level:1%]=0','level:1]=13')},
        {'rectangle_bounds',config:gsub('7x5%]=7','7x5]=80')},
        {'invalid_index',config:gsub('7x5%]=7','7x5]=0,6@4')},
        {'invalid_condition',config:gsub('7x5','17x1')},
        {'invalid_condition',config:gsub('level:1','level:9')},
        {'invalid_index',config:gsub('breaking','damaged')},
        {'duplicate_condition',config..'keep[size:7x5,kind:cap,alpha:20]=0\n'},
    } do
        files.castle['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','castle')
        assert(live['castle.keep.0']==current and live['castle.citadel.0'])
    end
    assert(api.change('disable','castle'))
    api.reset()
    assert(api.roofs()=='auto')
    print('PASS Keep cross-channel reload, roof modes, level bounds and animation scope')
end

do
    local config=[[format=10
tile=2x2
keep[kind:layout,size:3x3,shape:ff8]=0
keep[kind:pitch,size:3x3,shape:ff8]=3
keep[kind:banner,size:3x3,shape:ff8,at:0x0]=126,127@3
]]
    files.bastion={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','bastion'))
    local current=assert(live['bastion.keep.0'])
    assert(row('bastion').keep==3 and row('bastion').animations==1)
    for _,pair in ipairs{
        {'rectangle_bounds',config:gsub('ff8%]=0','ff8]=15')},
        {'rectangle_bounds',config:gsub('ff8%]=3','ff8]=96')},
        {'invalid_index',config:gsub('ff8%]=3','ff8]=2,3@3')},
        {'invalid_condition',config:gsub('ff8','ff9')},
        {'invalid_condition',config:gsub('at:0x0','at:1x1')},
        {'duplicate_condition',config..'keep[shape:ff8,size:3x3,kind:banner,at:0x0,alpha:40]=64\n'},
    } do
        files.bastion['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','bastion')
        assert(live['bastion.keep.0']==current)
    end
    assert(api.change('disable','bastion'))
    api.reset()
    print('PASS Bastion reload, banner atlas bounds, plan shape and opacity checks')
end


do
    local config=[[format=10
tile=2x2
keep[kind:sector,group:0,level:1,at:0x0,size:3x3,shape:55954]=0
keep[kind:ridge,group:0,size:3x3]=3
keep[kind:vane,group:0,level:1,at:0x0,wind:east]=126,127@3
keep[kind:vane,group:0,level:1,at:0x0,wind:west]=124,125@3
keep[kind:vane,group:0,level:1,at:0x0,wind:still]=123
]]
    files.district={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','district'))
    local current=assert(live['district.keep.0'])
    assert(row('district').keep==5 and row('district').animations==2)
    for _,pair in ipairs{
        {'rectangle_bounds',config:gsub('55954%]=0','55954]=15')},
        {'invalid_condition',config:gsub('55954','55955')},
        {'invalid_condition',config:gsub('55954','55d54')},
        {'invalid_condition',config:gsub('group:0','group:8')},
        {'invalid_district',config:gsub('at:0x0,wind:still','at:1x0,wind:still')},
        {'invalid_district',config:gsub('ridge,group:0,size:3x3','ridge,group:0,size:4x3')},
        {'invalid_index',config:gsub('still%]=123','still]=122,123@3')},
    } do
        files.district['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','district')
        assert(live['district.keep.0']==current)
    end
    assert(api.change('disable','district'))
    api.reset()
    print('PASS District invalid cells, incomplete wind sets, atlas and reload')
end

do
    local text={'format=10','tile=2x2','keep[kind:ward,part:floor]=32'}
    for n=0,15 do
        for _,part in ipairs{'wall','roof'} do
            text[#text+1]=('keep[kind:ward,part:%s,mask:%d]=%d'):format(part,n,n)
        end
    end
    text[#text+1]='keep[kind:ward,part:flag,wind:east]=33,34,35,36@3'
    text[#text+1]='keep[kind:ward,part:flag,wind:west]=37,38,39,40@3'
    text[#text+1]='keep[kind:ward,part:flag,wind:still]=41'
    local config=table.concat(text,'\n')..'\n'
    files.wards={['tiles.png']=png,['aw-ascii.txt']=config}
    assert(api.change('enable','wards'))
    local current=assert(live['wards.keep.0'])
    assert(row('wards').keep==36 and row('wards').animations==2)
    for _,pair in ipairs{
        {'invalid_condition',config:gsub('mask:1%]','mask:16]')},
        {'invalid_index',config:gsub('still%]=41','still]=41,42@3')},
        {'invalid_ward',config:gsub('keep%[kind:ward,part:flag,wind:still%]=41','')},
        {'invalid_ward',config:gsub('keep%[kind:ward,part:wall,mask:5%]=5','')},
    } do
        files.wards['aw-ascii.txt']=pair[2]
        reject(pair[1],'reload','wards')
        assert(live['wards.keep.0']==current)
    end
    assert(api.change('disable','wards'))
    api.reset()
    print('PASS Ward hot reload retains active theme on malformed joins, animations and partial flags')
end

-- Generated artwork must pass the normal compiler. Losing a staged handle
-- must not evict a good preview or touch persistent preferences.
do
    local brush=deps['ascii-v1/brush']
    local raw=('\0\128\255\255'):rep(96)
    local encoded=brush.encode(raw)
    assert(#encoded==512 and brush.pixels(encoded)==raw and not brush.pixels(encoded:sub(2)))
    local b={pins={'0123456789abcdef'}}
    local doc={layout={buildings={b}},zones={{'0:0','frost'}},
        tiles={{'0:0:3x0:wall',encoded},{'0:0:1x1:floor',encoded}}}
    local text,bytes=brush.compile(doc)
    assert(text:match('face:wall%] = 96') and text:match('face:floor%] = 96'))
    local prepare=deps['ascii-v1/catalog'].studio_row
    assert(not prepare('id=foreign\nfloor=0',bytes))
    assert(not prepare(text,'broken'))
    assert(prepare(text,bytes))
    local previous,reject_next,calls=0,false,0
    local saved=writes
    local preview=deps['ascii-v1/art'].new(function(p,image)
        assert(p.id=='.studio' and p.kind=='keep' and image==bytes)
        calls=calls+1
        local this=calls
        return {atlas=function()return true end,composition=function()return true end,
            onDelta=function(_,fn)assert(type(fn)=='function');return not reject_next,'failure' end,
            stop=function()previous=previous|(1<<this) end}
    end)
    assert(preview.preview(text,bytes))
    reject_next=true
    assert(not preview.preview(text,bytes) and previous==4)
    assert(not preview.preview(text,'bad') and previous==4)
    reject_next=false
    assert(preview.preview(text,bytes) and previous==6)
    assert(preview.preview() and previous==14 and writes==saved)
    assert(preview.preview(text,bytes))
    preview.reset()
    assert(previous==30 and writes==saved)
    doc.tiles={}
    for i=1,480 do
        doc.tiles[i]={'0:0:'..(i%16)..'x'..(i//16)..':wall',brush.encode(string.pack('>I4',i)..raw:sub(5))}
    end
    local big,image=brush.compile(doc)
    assert(#image>2*65535 and prepare(big,image))
    for i=481,1050 do doc.tiles[i]=doc.tiles[1] end
    local allowed,err=brush.compile(doc)
    assert(not allowed and err=='rule_limit')
    print('PASS studio RGBA roundtrip, atlas deduplication, multi-block PNG, bounded compiler, staged preview and preference isolation')
end
