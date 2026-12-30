-- Offline observer contract. A real AW client with a synthetic host and two
-- in-memory fixture files. No real files, save writes or host timers.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local units={}
for i=1,70 do
    units[i]={id=i,profession=i,pos={x=1,y=1,z=1},unsafe='0xdeadbeef',hidden=true}
end
local h=boot('mod/anvilweave',{simulation={
    state=function() return {tick=10,paused=true} end,
    page=function(_,section,offset,budget)
        assert(section=='citizens' and budget==32)
        local n=math.min(#units,offset+budget)
        local rows={}
        for i=offset+1,n do rows[#rows+1]=units[i] end
        return {rows=rows,next_offset=n,scanned=n-offset,done=n==#units}
    end,
}})
local g=getmetatable(h.aw).__index
local now=0
g.dfhack.getTickCount=function() return now end
local root='D:/offline'
local input=root..'/dfhack-config/aw-observer-v1.request'
local output=root..'/dfhack-config/aw-observer-v1.reply'
local files,opens={},0
local function base()return root end
g.dfhack.getDFPath=base
g.dfhack.filesystem={getBaseDir=base,isdir=function(path) return path==root..'/dfhack-config' end,
    isfile=function(path) return files[path]~=nil end,exists=function(path)return files[path]~=nil end}
local wire,read_failure,write_failure
local env=setmetatable({require=function(name)
    assert(name=='json')
    return {encode=function(reply) wire=reply;return '{}' end}
end,io={open=function(path,mode)
    opens=opens+1
    if path==input and mode=='rb' then
        return {read=function(_,limit)
            assert(limit==257)
            if read_failure then return nil,'fixture read failure' end
            return files[path]:sub(1,limit)
        end,
            close=function()return true end}
    end
    assert(path==output and mode=='ab' and not files[path])
    if write_failure then return nil end
    files[path]=''
    return {seek=function(_,where)assert(where=='end');return #files[path] end,
        write=function(_,body) files[path]=files[path]..body;return true end,
        close=function() return true end}
end}},{__index=g})
local sdk=assert(loadfile('sdk/local-observer.lua','t',env))()
h.enter({})
local m=h.aw.mod('observer_test',1)
assert(not sdk.open(m))
assert(not sdk.open(m,{files=true}))
assert(not sdk.open(m,{enabled=true,path='injected'}))
local o=assert(sdk.open(m,{enabled=true}))
assert(select(2,o:pump())=='files_disabled' and opens==0)
assert(o:handle('AWOBS/2 1 - hello').error=='unsupported_version')
assert(o:handle('AWOBS/1 1 - hello\nanother').error=='invalid_request')
assert(o:handle(string.rep('x',257)).error=='invalid_request')
local sid='-'
local seq=0
local function request(cmd,err,peer)
    seq=seq+1
    now=now+100
    local r=o:handle('AWOBS/1 '..seq..' '..(peer or sid)..' '..cmd)
    assert(r.error==err,cmd..' '..tostring(r.error))
    if not err then
        assert(r.id==seq and r.version==1)
        if cmd=='hello' then sid=assert(r.session) end
        return r.data
    end
end
request('caps','session_required')
assert(request('hello').read_only)
assert(o:handle('AWOBS/1 5 - hello').error=='rate_limited')
assert(request('caps').max_page==32)
now=now+100
assert(o:handle('AWOBS/1 '..seq..' '..sid..' caps').error=='replay')
request('snapshot map','unsupported_section')
request('snapshot ../save','invalid_request')
request('eval print','invalid_request')
request('run action','invalid_request')
request('caps','session_required','previous')
local r=request('watch citizens')
local key=r.revision
assert(not r.done and r.count==32)
request('snapshot time','cancel_first')
request('page '..key..' 0 1','snapshot_pending')
assert(not request('step '..key).done)
assert(request('step '..key).done)
request('page '..key..' 0 33','invalid_page')
request('page '..key..' 71 1','invalid_page')
request('page unrelated 0 1','wrong_cursor')
local rows=request('page '..key..' 0 32')
assert(#rows.rows==32 and rows.next_offset==32 and not rows.done)
assert(rows.rows[1].id==1 and not rows.rows[1].pos and not rows.rows[1].unsafe and not rows.rows[1].hidden)
assert(request('page '..key..' 64 32').done)
request('delta '..key,'wrong_mode')
units[2]={id=2,profession=123}
assert(not request('poll '..key).done)
assert(not request('poll '..key).done)
g.df.global.world.frame_counter=10
local delta=request('poll '..key)
assert(delta.stale==true and delta.age_ticks==10 and delta.complete and not delta.resync)
assert(delta.done and delta.previous==key and delta.revision~=key and #delta.changes==1)
assert(delta.changes[1].id==2 and delta.changes[1].kind=='changed' and delta.may_have_missed)
request('poll '..key,'wrong_cursor')
assert(not request('poll '..delta.revision).done)
assert(m:cacheMetrics().revisions==2)
assert(request('cancel').cancelled and m:cacheMetrics().revisions==0)
local baseline=request('snapshot citizens')
assert(not baseline.done and not request('step '..baseline.revision).done)
baseline=request('step '..baseline.revision)
assert(baseline.done and baseline.age_ticks==0 and not baseline.stale)
g.df.global.world.frame_counter=20
assert(not request('delta '..baseline.revision).done)
g.df.global.world.frame_counter=23
assert(not request('delta '..baseline.revision).done)
local final=request('delta '..baseline.revision)
assert(final.done and final.age_ticks==3 and final.stale and final.complete and not final.resync)
assert(request('cancel').cancelled)
local scalar=request('snapshot time')
local fresh=request('delta '..scalar.revision)
assert(fresh.done and fresh.stale==false and fresh.age_ticks==0)
local old=sid
assert(request('hello',nil,'-').protocol==1 and sid~=old and m:cacheMetrics().revisions==0)
request('caps','session_required',old)
request('watch citizens')
now=now+30000
o:pump()
assert(m:cacheMetrics().revisions==0 and m:scanMetrics().subscriptions==0)
request('caps','session_required')
request('hello',nil,'-')
request('watch citizens')
assert(request('bye').disconnected and m:cacheMetrics().revisions==0)
o:close()
request('hello','closed','-')
assert(opens==0)
g.dfhack.filesystem.getBaseDir=function()return root..'/elsewhere' end
assert(not sdk.open(m,{enabled=true,files=true}))
g.dfhack.filesystem.getBaseDir=base
o=assert(sdk.open(m,{enabled=true,files=true}))
assert(select(2,o:pump())=='idle')
files[input]='AWOBS/1 1 - hello'
assert(select(2,o:pump())=='incomplete')
files[input]=files[input]..'\n'
files[output]='old'
assert(select(2,o:pump())=='busy' and files[output]=='old')
files[output]=nil
read_failure=true
assert(select(2,o:pump())=='read_failed' and not files[output])
read_failure=false
assert(o:pump() and files[output]=='{}\n' and wire.data.read_only)
files[output]=nil
assert(select(2,o:pump())=='idle')
files[input]=string.rep('x',9999)
assert(o:pump() and wire.error=='invalid_request' and #files[input]==9999)
files[output],files[input],write_failure=nil,'AWOBS/1 2 - hello\n',true
assert(select(2,o:pump())=='write_failed' and not files[output])
o:close()
assert(select(2,o:pump())=='closed')
o=assert(sdk.open(m,{enabled=true,files=true}))
h.leave()
h.enter({})
request('hello','session_changed','-')
assert(select(2,o:pump())=='closed')
h.leave()
assert(h.writes==0)
print('PASS local observer opt-in, allowlist, cursor, delta, poll, cancel, expiry, files, unload')
