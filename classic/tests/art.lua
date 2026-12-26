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
    ['hosts']={},['host-items']={},
}
for _,file in ipairs{'manifest','mapping','markers','catalog','art'} do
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
    local actor=p.kind=='actors'
    if actor and fault=='open' then return nil,'capacity' end
    local key=p.id..'.'..p.kind..'.'..p.slot
    assert(not live[key],'tried to replace the live channel')
    opened=opened+1
    local h={key=key}
    live[key]=h
    function h:atlas(alias,path,tw,th)
        assert(alias=='art' and path=='tiles.png' and tw==16 and th==16)
        if actor and fault=='atlas' then return nil,'decode' end
        return 2
    end
    function h:composition(policy)
        assert(policy.group==(actor and 'actors.terrain' or 'terrain'))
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
        assert(actor and type(fn)=='function')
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
assert(#result==4 and result[1].id=='ordinary' and result[4].id=='ascii/reload')
assert(loads==1 and scans==before+1)
print('PASS graphics and unknown modes skip optional pack scans, Classic lists packs')
print('PASS ASCII catalog, duplicate IDs, isolated preferences, staged rollback, partial reload and closed handles')
