-- Snapshot journal with an in-memory disk. The optional heavy.json is
-- read once as a fixture, never opened for writing by the journal.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local files,mods,fault={},{},{}
local opens,closes,writes,unsafe=0,0,0,0
local function exists(name) return files[name]~=nil end
local function open(name,mode)
    local suffix=name:match('^test/aw%-studio%-%x+%.json(.*)$')
    if not suffix or not (suffix:match('^%.awj[12]$') or suffix:match('^%.awp%d+$')
        or suffix=='' and mode=='rb') then unsafe=unsafe+1;error(name) end
    if fault[mode]==name or mode=='rb' and not exists(name) then return end
    opens=opens+1
    local closed=false
    if mode=='wb' then files[name]='';writes=writes+1 else assert(mode=='rb') end
    return {
        read=function(_,n)
            assert(not closed and mode=='rb' and n>0 and n<=33554616)
            return files[name]:sub(1,n)
        end,
        write=function(_,s)
            assert(not closed and mode=='wb')
            files[name]=fault.truncate==name and s:sub(1,-2) or s
            return fault.write~=name
        end,
        close=function()
            assert(not closed)
            closed=true
            closes=closes+1
            return true
        end,
    }
end
local function module(path)
    local name=path:match('[^/]+$')
    if mods[name] then return mods[name] end
    local m=setmetatable({reqscript=module,io={open=open},dfhack={filesystem={exists=exists}},
        require=function()error('unexpected codec')end},{__index=_G})
    mods[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local vault,folio,stream,layers=module('vault'),module('folio'),module('stream'),module('layers')
local function clone(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end
local function exact(a,b)
    for k,v in pairs(a) do assert(v==b[k],k) end
    for k in pairs(b) do assert(a[k]~=nil,k) end
end
local function check()
    assert(unsafe==0 and opens==closes,'file survived a checkpoint')
end
local function pathFor(id) return 'test/aw-studio-'..id..'.json' end
local site='0123456789abcdef'
local path=pathFor(site)
local function idx(n) return path..'.awj'..n end
local function page(n) return path..'.awp'..n end
local function atlas(n) return module('brush').encode(string.char(n,63,109,255):rep(96)) end
local function project(n)
    local row='#'..('o'):rep(16)..'#'
    local wall=('#'):rep(18)
    local level={wall,row,row,row,row,row,row,row,row,wall}
    local function room(x) return {x=x,y=0,z=0,width=18,height=10,levels={level}} end
    return {format='aw-fort-project-1',layout={format='aw-fort-1',width=40,height=10,depth=1,
        anchor={site=site,x=0,y=1,z=2},buildings={room(0),room(20)}},
        base={id='aw_studio',theme='frost',color='#abcdef',trim=true,flags=false},
        zones={},tiles={{'0:0:1x1:floor',atlas(n)},{'0:0:9x1:floor',atlas(7)},{'1:0:2x1:roof',atlas(8)}}}
end
local first,second=project(1),project(2)
local layout=first.layout
local function reopen(room)
    local before=writes
    local s=assert(vault.open(path,files[path],layout,room,check))
    assert(writes==before)
    check()
    return s
end
local function restored(s,d)
    if d then
        local expected=assert(folio.split(d))
        exact(expected,assert(folio.split(assert(s.draft))))
        -- Check every selected payload independently of the reconstructed
        -- tables, including the distinction between nil and empty files.
        expected.base=files[path] and 'Y'..files[path] or 'N'
        for key,bytes in pairs(expected) do
            local entry=assert(s.latest.index[key])
            assert(files[page(entry.id)]=='AWP1 '..site..' '..key..'\n'..bytes)
        end
    else assert(not s.draft) end
end
local function failure(reason,v,why)
    assert(not v and why==reason,tostring(why))
    check()
end
local rounds,cuts=0,0
for _,baseline in ipairs{false,'{"old":"baseline"}\r\n',''} do
    files={[path]=baseline or nil}
    local state=reopen()
    assert(state.seq==0 and not state.latest and not state.draft)
    local initial=assert(vault.store(state,first,function()
        check()
        local cold=reopen()
        assert(cold.seq==0 and not cold.latest and not cold.draft)
        cuts=cuts+1
    end))
    assert(initial.seq==1 and initial.reused==0 and initial.count==initial.written)
    local old=reopen('1:0')
    restored(old,first)
    assert(folio.priority(old.first,'1:0'))
    local unchanged=assert(vault.store(old,first,check))
    assert(unchanged.written==0 and unchanged.reused==initial.count)
    -- Abandon all Lua state at each possible cut and open only disk bytes.
    -- The previous generation must remain complete until the new head.
    local before=old.seq
    local job=coroutine.create(function()
        return vault.store(old,second,function()check();coroutine.yield()end)
    end)
    while true do
        local ok,result,err=coroutine.resume(job)
        assert(ok,result)
        if coroutine.status(job)=='dead' then
            assert(result,err)
            assert(result.written==1 and result.reused==initial.count-1 and result.changed['r0-0-0-0'])
            break
        end
        local restart=reopen()
        assert(restart.seq==before)
        restored(restart,first)
        cuts=cuts+1
    end
    local newest=reopen()
    assert(newest.seq==before+1)
    restored(newest,second)
    failure('project_changed',vault.store(state,first,check))
    for i=3,14 do
        local nextDoc=project(i)
        local stats=assert(vault.store(newest,nextDoc,check))
        assert(stats.written==1 and stats.seq==before+i-1)
        newest=reopen()
        restored(newest,nextDoc)
        rounds=rounds+1
    end
    assert(files[path]==(baseline or nil))
end
print(('PASS absent, existing and empty bases, %d interruption points, %d alternating generations'):format(cuts,rounds))

files={[path]='original'}
local state=reopen()
assert(vault.store(state,first,check))
local one=clone(files)
assert(vault.store(state,second,check))
local two=clone(files)
local latest=idx(state.latest.slot)
local changed=page(state.latest.index['r0-0-0-0'].id)
local function fallback(name,bytes)
    files=clone(two)
    files[name]=bytes
    local degraded=reopen()
    assert(degraded.broken)
    restored(degraded,first)
end
fallback(changed,nil)
fallback(changed,two[changed]:sub(1,-2)..'!')
fallback(changed,two[changed]..'!')
fallback(latest,'AWJ1 '..site..' 22 deadbeef\n../evil 1 1 deadbeef\n')
fallback(latest,two[latest]:sub(1,-2))
fallback(latest,two[latest]:gsub(site,'1111111111111111'))
-- Exercise the row parser even when the checksum matches the bad table.
local function indexBytes(rows)
    local title=site..' 2'
    local a,b=1,0
    for byte in (title..'\n'..rows):gmatch('.') do
        a=(a+byte:byte())%65521
        b=(b+a)%65521
    end
    return ('AWJ1 %s %08x\n%s'):format(title,(b<<16)|a,rows)
end
local rows=assert(two[latest]:match('^[^\n]+\n(.*)$'))
assert(indexBytes(rows)==two[latest])
for _,extra in ipairs{'../outside 101 1 deadbeef\n','base 2 1 deadbeef\n','r1-0-1-1 5 1 deadbeef\n',
    'r1-0-1-1 4101 1 deadbeef\n','r1-0-1-1 101 1048577 deadbeef\n','r1-0-1-1 101 1 a\n'} do
    fallback(latest,indexBytes(rows..extra))
end
fallback(latest,indexBytes('base 1 1 deadbeef\n'))
fallback(latest,two[latest]:gsub('AWJ1','BAD!'))
local degraded=reopen()
local priorWrites=writes
failure('invalid_backup',vault.store(degraded,second,check))
assert(writes==priorWrites)
failure('write_failed',vault.saved(degraded,files[path]))
failure('invalid_backup',vault.store(degraded,second,check))
assert(files[latest]:sub(1,4)=='BAD!')
restored(reopen(),first)
fallback(changed,nil)
degraded=reopen()
priorWrites=writes
failure('invalid_backup',vault.store(degraded,project(3),check))
assert(writes==priorWrites and not files[changed])
assert(vault.saved(degraded,files[path]))
assert(not degraded.broken and degraded.seq==3)
local healed=assert(vault.store(degraded,project(3),check))
assert(healed.seq==4)
restored(reopen(),project(3))
-- Failure before publication, including a torn inactive index.
for _,case in ipairs{{'wb',changed},{'write',changed},{'truncate',changed},{'wb',latest},{'truncate',latest}} do
    files=clone(one)
    fault[case[1]]=case[2]
    failure('write_failed',vault.store(reopen(),second,check))
    fault={}
    restored(reopen(),first)
end
files=clone(one)
files[changed]='external file'
failure('write_failed',vault.store(reopen(),second,check))
assert(files[changed]=='external file')
restored(reopen(),first)
fault.rb=idx(1)
failure('read_failed',vault.open(path,files[path],layout))
fault={}
print('PASS degraded fallback, torn header and page, healing, protected foreign files and IO errors')

-- A same-length external edit can match the exact content of the next
-- brush stroke. Do not carry the stale header digest into both banks.
do
    files=clone(two)
    local old=reopen()
    local key='r0-0-0-0'
    local incoming=project(3)
    local replacement=assert(folio.split(incoming))[key]
    local previous=old.latest.index[key]
    assert(previous.len==#replacement and page(previous.id)==changed)
    files[changed]='AWP1 '..site..' '..key..'\n'..replacement
    assert(files[changed]~=two[changed] and #files[changed]==#two[changed])
    local before=clone(files)
    failure('project_changed',vault.store(old,incoming,check))
    exact(files,before)
    assert(old.seq==2)
    local fallbackState=reopen()
    assert(fallbackState.broken)
    restored(fallbackState,first)
    files[changed]=two[changed]
    assert(vault.store(old,incoming,check).written==1)
    restored(reopen(),incoming)
    print('PASS same-length page replacement cannot publish a stale digest, previous bank preserved')
end
do
    files=clone(two)
    local replaced=false
    failure('project_changed',vault.open(path,files[path],layout,nil,function(stage,n,total)
        check()
        if not replaced and stage=='partition' and n==total then
            files[changed]=two[changed]:sub(1,-2)..'!'
            replaced=true
        end
    end))
    assert(replaced)
    restored(reopen(),first)
    print('PASS page modified after the last read cannot activate a stale full draft')
end

files=clone(two)
state=reopen()
local foreign=project(4)
foreign.layout.anchor.site='1111111111111111'
failure('invalid_project',vault.open(path,files[path],foreign.layout))
failure('project_changed',vault.store(state,foreign,check))
exact(files,two)
files[path]='external'
failure('project_changed',vault.store(state,first,check))
failure('project_changed',vault.open(path,'original',layout,nil,check))
restored(reopen(),nil)
-- A newer durable draft from a different baseline prevents an older
-- same-baseline record from resurfacing when the main file is reverted.
assert(vault.store(reopen(),project(9),check))
restored(reopen(),project(9))
files[path]='original'
restored(reopen(),nil)
for _,target in ipairs{path,idx(1),changed} do
    files=clone(one)
    local old=reopen()
    local interrupted=false
    failure('project_changed',vault.store(old,second,function()
        check()
        if files[changed] and not interrupted then
            interrupted=true
            files[target]='edited'
        end
    end))
    assert(interrupted and files[target]=='edited' and not files[latest])
end
files=clone(two)
local rotated=false
failure('project_changed',vault.open(path,files[path],layout,nil,function()
    check()
    if not rotated then files[latest]='replaced';rotated=true end
end))
assert(rotated)
for _,main in ipairs{'original','newly saved'} do
    files=clone(two)
    local old=reopen()
    files[path]=main
    assert(vault.saved(old,main))
    local clean=reopen()
    assert(clean.seq==3 and #clean.latest.list==0)
    restored(clean,nil)
    assert(vault.store(clean,first,check))
    restored(reopen(),first)
end
print('PASS changed main, stale and wrong-site writers, replaced page/head, tombstone and next edit')

-- All eight channels, both faces, and full masks in the same 8x8 block.
-- This legitimate single page exceeds the previous 512 KiB ceiling.
files={}
local e={layers={}}
for i=1,8 do
    local p={tiles={},mask={},visible=i==1,opacity=100}
    for x=1,7 do for y=1,7 do for _,face in ipairs{'floor','roof'} do
        local key=('0:0:%dx%d:%s'):format(x,y,face)
        p.tiles[key],p.mask[key]=atlas(i),('\255'):rep(96)
    end end end
    e.layers[i]=p
end
local dense=assert(layers.write(e,project(1)))
local size=#assert(folio.split(dense))['r0-0-0-0']
assert(size>524288 and size<1048576)
assert(vault.store(reopen(),dense,check))
restored(reopen(),dense)
print(('PASS %d bytes in one region with two faces'):format(size))

if arg[1] then
    local f=assert(io.open(arg[1],'rb'))
    local raw=f:read('*a')
    f:close()
    local heavy=assert(stream.decode(raw))
    layout=heavy.layout
    site=layout.anchor.site
    path=pathFor(site)
    files={[path]=raw}
    local old=reopen()
    local stats=assert(vault.store(old,heavy,check))
    restored(reopen(),heavy)
    heavy.stamp=atlas(233)
    local delta=assert(vault.store(old,heavy,check))
    assert(delta.written==1 and delta.changed.meta and delta.reused==stats.count-1)
    restored(reopen(),heavy)
    assert(files[path]==raw)
    print(('PASS %d real project bytes, %d pages, one metadata edit reused %d'):format(#raw,stats.count,delta.reused))
end
check()
