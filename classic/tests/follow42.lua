-- Isolated, deterministic frame queue. Real rebind and PNG compiler, no
-- filesystem writes, save, GUI, renderer, or native address retention.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local root='internal/anvilweave/ascii-v1/'
local site,other='0123456789abcdef','abcdef0123456789'
local tick,queue=0,{}
local function later(n,clock,cb)
    assert(n>0 and clock=='frames')
    local i=tick+n
    queue[i]=queue[i] or {}
    table.insert(queue[i],cb)
end
local function advance(n)
    for _=1,n do
        tick=tick+1
        local calls=queue[tick] or {}
        queue[tick]=nil
        for _,fn in ipairs(calls) do fn() end
    end
end
local function vector(size)
    return setmetatable({count=size},{__len=function(v)return v.count end})
end
local weak=setmetatable({},{__mode='v'})
local pieces=vector(300)
getmetatable(pieces).__index=function(v,i)
    assert(i>=0 and i<#v)
    local row={pos={x=i,y=2,z=1}}
    weak[i]=row.pos
    return row
end
local doors,gates=vector(1),vector(0)
doors[0]={id=42,centerx=43,centery=61,z=3,built=false,
    getBuildStage=function(self) return self.built and 1 or 0 end,
    getMaxBuildStage=function() return 1 end}
local df={global={world={buildings={other={DOOR=doors,FLOODGATE=gates}}}},
    construction={get_vector=function()return pieces end}}
local loaded,graphics,tag=true,false,site
local dfhack={timeout=later,isMapLoaded=function()return loaded end,
    screen={inGraphicsMode=function()return graphics end}}
local files={}
local function load(name)
    local env=setmetatable({dfhack=dfhack,df=df,reqscript=function(id)return assert(files[id],id) end},
        {__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    files[root..name]=env
    return env
end
local rebind=load('rebind')
load('brush-atlas')
local brush=load('brush')
local function room(width,x,pin)
    local rows={}
    for i=1,7 do rows[i]=(i==1 or i==7) and ('#'):rep(width) or '#'..('o'):rep(width-2)..'#' end
    return {x=x,y=0,z=0,width=width,height=7,levels={rows},pins={pin}}
end
local oldpin,newpin,sidepin='a0a0a0a0a0a0a0a0','b1b1b1b1b1b1b1b1','c2c2c2c2c2c2c2c2'
local function survey(w,extra)
    local rooms={room(w,10-w,w==7 and oldpin or newpin),room(7,10,sidepin)}
    if extra then table.insert(rooms,room(7,18,'f6f6f6f6f6f6f6f6')) end
    return {format='aw-fort-1',width=32,height=7,depth=1,buildings=rooms,
        anchor={site=site,x=55,y=43,z=2}}
end
local function doc()
    local art=brush.encode(('\0\128\255\255'):rep(96))
    return {format='aw-fort-project-1',layout=survey(7),
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true},
        zones={{'0:0','frost'}},tiles={{'0:0:2x0:wall',art},{'0:0:1x1:floor',art}},stamp=art}
end
local layout=survey(10)
local scans,steps,cancels,uploads,clears=0,0,0,0,0
local fail,upload_error,manifest,image
local manager={preview=function(text,png)
    if upload_error then return nil,upload_error end
    manifest,image=text,png
    if text then uploads=uploads+1 else clears=clears+1 end
    return true
end}
local map={packs=function()return manager end}
function map.scanFortJob(opts)
    assert(opts.blocks_per_step==32)
    scans=scans+1
    local job={step_count=0}
    function job:cancel()
        assert(not self.cancelled)
        self.cancelled=true
        cancels=cancels+1
    end
    function job:step()
        assert(not self.cancelled and self.previous~=tick)
        self.previous=tick
        steps=steps+1
        self.step_count=self.step_count+1
        if self.step_count<4 then return nil,'pending' end
        if fail then return nil,fail end
        return layout
    end
    return job
end
files['anvilweave-ascii']=map
files[root..'ward']={tag_source=function()return tag end,pin=function(x,y,z,salt)
    assert(x==0 and y==0 and z==0)
    return salt
end}
local api=load('follow')
local function status(phase)
    local s=api.status()
    assert(s.phase==phase,s.phase..' vs '..phase..' / '..tostring(s.reason))
    return s
end
local function verify(new)
    local expected=assert(rebind.migrate(doc(),new))
    local text,png=brush.compile(expected)
    assert(manifest==text and image==png)
    assert(not manifest:find(sidepin,1,true))
end
local source=doc()
assert(api.start(source))
-- Mutate the caller's document while the previous preview stays up.
source.zones[1][2]='grove'
source.layout.buildings[1].pins[1]=sidepin
source.tiles[1][2]='broken'
advance(120)
assert(scans==0 and uploads==0 and status('watch').checks==20)
collectgarbage('collect')
assert(not next(weak))
pieces.count=301
advance(6)
assert(status('scan').steps==1 and uploads==0)
advance(3)
assert(status('watch').moved==3 and status('watch').skipped==0)
assert(scans==1 and steps==4 and uploads==1)
verify(layout)
-- New unrelated room. No duplicate preview upload.
layout=survey(10,true)
pieces.count=302
advance(16)
assert(scans==2 and uploads==1 and status('watch').updates==1)
-- Door completion and a later equal-count replacement in chunk two.
doors[0].built=true
layout=survey(7)
advance(24)
assert(uploads==2 and scans==3)
verify(layout)
pieces[299]={pos={x=987,y=1,z=0}}
layout=survey(10)
advance(24)
assert(uploads==3 and scans==4)
verify(layout)
-- Temporary opening with other rooms still intact. Never transfer
-- removed hand-painted surfaces to the old neighbor.
layout=survey(10)
table.remove(layout.buildings,1)
pieces.count=300
advance(18)
assert(status('watch').skipped==3 and not manifest:find('part:tile',1,true))
verify(layout)
layout=survey(7)
pieces.count=303
advance(18)
assert(status('watch').moved==3)
verify(layout)
-- Opening the only room retires the preview. A rebuild uses the original.
fail='no_enclosed_floor'
pieces.count=304
advance(18)
assert(status('watch').reason==fail and clears==1 and manifest==nil)
fail=nil
pieces.count=305
advance(18)
verify(layout)
-- Editor pause and cancel, then a second expansion during the next job.
while status('watch').pending do advance(1) end
pieces.count=306
layout=survey(10)
for _=1,6 do if api.status().phase=='scan' then break end;advance(1) end
assert(status('scan').steps==1)
api.pause(true)
local n=steps
advance(40)
assert(status('paused').paused and steps==n and cancels==1)
api.pause(false)
advance(1)
assert(status('scan').steps==1)
pieces.count=307
advance(1)
assert(status('scan').steps==1 and cancels==2)
advance(9)
assert(status('watch').moved==3)
verify(layout)
-- Busy retry must leave the last good preview intact, then replace once.
upload_error='busy'
pieces.count=308
layout=survey(7)
advance(10)
verify(survey(10))
upload_error=nil
advance(14)
verify(layout)
-- A stale result is never published; a subsequent scan may finish.
layout=survey(10)
fail='stale_scan'
pieces.count=309
advance(12)
verify(survey(7))
fail=nil
advance(17)
verify(layout)
-- A forged anchor cannot transfer across sites.
layout=survey(7)
layout.anchor.site=other
pieces.count=310
advance(16)
assert(status('watch').reason=='different_site')
verify(survey(10))
-- Supersession, explicit stop and cleared queues.
pieces.count=311
for _=1,6 do if api.status().phase=='scan' then break end;advance(1) end
status('scan')
assert(api.start(doc()))
advance(24)
assert(status('watch').scans==0 and cancels==3)
api.stop()
status('idle')
advance(24)
assert(not next(queue))
-- Switched, unloaded and non-Classic sites.
for i=1,3 do
    assert(api.start(doc()))
    if i==1 then tag=other elseif i==2 then loaded=false else graphics=true end
    advance(12)
    assert(not status('idle').active and clears==i+1 and not next(queue))
    assert(not api.start(doc()))
    loaded,graphics,tag=true,false,site
end
local empty=doc();empty.tiles={};empty.zones={}
assert(api.start(empty) and not status('idle').active and not next(queue))
assert(not api.start({}))
print('PASS follow42 synthetic west growth, adjacent room, equal counts, door, open/reclose, pause, stale, busy, switch, idle and stop')
