-- Real read-ahead, parser, migration and jobs with a manual frame queue.
-- No game, disk writes, host decoder or timer dependency.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local a,b='1234567890abcdef','fede1234567890ab'
local site,active,loaded,graphics,fort=a,false,true,false,true
local function path(id) return 'test/dfhack-config/aw-studio-'..id..'.json' end
local files,frames,listener,fault={},{}
local tick,opens,closes=0,0,0
local host={
    getDFPath=function()return 'test' end,
    getTickCount=function()tick=tick+2;return tick end,
    isMapLoaded=function()return loaded end,
    screen={inGraphicsMode=function()return graphics end},
    world={isFortressMode=function()return fort end},
    timeout=function(n,unit,fn)
        assert(n==1 and unit=='frames')
        frames[#frames+1]=fn
    end,
}
local function frame() assert(table.remove(frames,1))() end
local function drain()
    for i=1,1000 do
        if #frames==0 then return end
        frame()
    end
    error('runaway timeout')
end
local function open(name,mode)
    assert(mode=='rb' and name==path(site))
    local bytes=files[name]
    if not bytes then return end
    opens=opens+1
    local pos,closed=0,false
    return {
        seek=function(_,op,offset)
            assert(not closed)
            if fault=='throw' then error('seek failure') end
            if fault==op then return nil end
            if op=='end' then
                pos=fault=='huge' and 33554433 or #bytes
            else assert(op=='set' and offset==0);pos=0 end
            return pos
        end,
        read=function(_,n)
            assert(not closed and n>0 and n<=32768)
            if fault=='read' then return nil,'read failure' end
            if pos>=#bytes then return end
            local part=bytes:sub(pos+1,pos+n)
            pos=pos+#part
            return part
        end,
        close=function()
            assert(not closed)
            closed=true
            closes=closes+1
            return true
        end,
    }
end
local modules={
    studio={active=function()return active end},
    ward={tag_source=function()return site end,pin=function(x,y,z,id)
        assert(x==0 and y==0 and z==0 and id==site)
        return id
    end},
    ['host-events']={on_state=function(k,fn)
        assert(k=='anvilweave.ascii.prefetch' and not listener)
        listener=fn
    end},
    ['anvilweave-ascii']={},
}
local function loadmodule(p)
    local name=p:match('[^/]+$')
    if modules[name] then return modules[name] end
    local env=setmetatable({reqscript=loadmodule,dfhack=host,io={open=open},
        require=function()error('unexpected host decoder')end},{__index=_G})
    modules[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local pre,geo=loadmodule('prefetch'),loadmodule('rebind')
local function data(id,color)
    return ([=[{"format":"aw-fort-project-1","layout":{"format":"aw-fort-1",
"anchor":{"site":"%s","x":1,"y":1,"z":1},"width":3,"height":3,"depth":1,
"buildings":[{"x":0,"y":0,"z":0,"width":3,"height":3,"levels":[["###","#o#","###"]]}]},
"base":{"id":"aw_studio","theme":"vault","trim":true,"flags":false,"color":"%s"},
"zones":[],"tiles":[]}]=]):format(id,color)..(' '):rep(70000)
end
local one,two=data(a,'#123456'),data(a,'#abcdef')
local layout=assert(loadmodule('stream').decode(one)).layout
files[path(a)],files[path(b)]=one,data(b,'#123456')
local function load(s,staged,warm)
    local doc,why,stats=geo.load_bytes(s,layout,function()end)
    assert(doc,why)
    assert(stats.prefetched==staged and stats.verified_hit==warm)
    return doc
end
local function start()
    assert(pre.start())
    local j=assert(pre.current())
    assert(j.background and j.path==path(site))
    return j
end
local function finish(j,result,reason)
    for i=1,1000 do
        local done,r,why=j:step(2)
        if done then
            assert(r==result and why==reason,tostring(r)..' / '..tostring(why))
            assert(not j:cancel() and not j.file and opens==closes)
            return
        end
    end
    error('job did not terminate')
end
local function unavailable(reason)
    local ok,why=pre.start()
    assert(not ok and why==(reason or 'no_site_anchor') and not pre.current())
end
active=true;unavailable('studio_active');active=false
site=nil;unavailable();site=a
loaded=false;unavailable();loaded=true
graphics=true;unavailable();graphics=false
fort=false;unavailable();fort=true
assert(not listener and opens==0)

local j=start()
assert(start()==j and #frames==1)
frame()
assert(j.file and j.phase=='parse' and start()==j and #frames==1)
assert(pre.take()==j and not pre.current())
drain()
assert(j.steps==1 and j.file)
finish(j,'parsed')
local doc=load(one,true,false)
doc.base.color='mutated'
j=start()
drain()
assert(pre.take()==j and j.steps>1)
finish(j,'warm')
assert(load(one,false,true).base.color=='#123456')
-- Same byte length, but changed on disk. Then edit it again after parsing.
files[path(a)]=two
j=start()
drain()
finish(j,'parsed')
assert(pre.take()==j)
files[path(a)]=one
assert(load(one,false,true).base.color=='#123456')
assert(load(two,false,false).base.color=='#abcdef')
print('PASS site gates, repeated requests, in-flight handoff, warm cache and same-size edits')

for _,event in ipairs{'map_unloaded','world_unloaded'} do
    j=start()
    frame()
    assert(j.file and j.co)
    listener(event)
    drain()
    assert(not pre.current())
    finish(j,nil,'cancelled')
end
j=start()
frame()
site=b
local nextJob=start()
finish(j,nil,'cancelled')
drain()
assert(pre.take()==nextJob)
finish(nextJob,'parsed')
local invalid,why=geo.load_bytes(files[path(b)],layout,function()end)
assert(not invalid and why=='different_site')
j=start()
frame()
site=a
drain()
assert(not pre.current())
finish(j,nil,'cancelled')
j=pre.take()
assert(not j.background and not j:step(1) and j.file)
assert(j:cancel())
finish(j,nil,'cancelled')
j=start()
drain()
finish(j,'parsed')
pre.clear()
assert(load(one,false,false))
print('PASS unload hooks, stale callbacks, switching sites, editor cancellation and cleared stages')

local function failure(s,mode,expected)
    files[path(a)],fault=s,mode
    local task=pre.take()
    finish(task,nil,expected)
    fault=nil
end
failure(nil,nil,'missing')
failure(one,'huge','project_too_large')
failure(one,'set','read_failed')
failure(one,'throw','job_failed')
failure('{}','read','invalid_project')
for _,s in ipairs{'','false','42','null','[','{"x":1,"x":2}',one..'!'} do
    failure(s,nil,'invalid_project')
end
-- A syntactically valid staged table still has to pass the project whitelist.
local extra=one:gsub('^{','{"extra":true,')
files[path(a)]=extra
finish(pre.take(),'parsed')
invalid,why=geo.load_bytes(extra,layout,function()end)
assert(not invalid and why=='invalid_project')
assert(opens==closes and #frames==0)
print(('PASS malformed data, IO errors, schema rejection and all %d handles closed once'):format(opens))
