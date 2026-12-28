-- Simulated editor and timer, real compositor, queue, placement, fill
-- and row-streaming code. No native host, game UI or filesystem writes.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local Class={ATTRS=function() end}
local ticks,increment=0,0
local clock=function() ticks=(ticks+increment)&0xffffffff;return ticks end
local modules={['anvilweave-ascii']={},follow={},pigment={},onsite={},shelf={},collection={}}
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local documents={}
local codec={decode=function(k)return copy(assert(documents[k])) end}
local function module(path)
    local name=path:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module,dfhack={getTickCount=clock},
        defclass=function()return Class end,
        require=function(k) if k=='json' then return codec end;assert(k=='gui');return {} end
    },{__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local canvas,layers,brush=module('canvas'),module('layers'),module('brush')
local rebind,easel=module('rebind'),module('easel')
module('studio')
local function run(job,ms)
    for i=1,30000 do
        local done,result,reason=job:step(ms or 6)
        if done then return result,reason,i end
    end
    error('job failed to terminate')
end
-- Frozen and wrapping millisecond clocks, cancel/commit and errors.
local called=0
local j=canvas.job(function(check)
    for i=1,1024 do called=called+1;check('validate',i,1024) end
    return true
end,'open')
assert(not j:step(16) and called>0 and called<1024 and j.index==called)
assert(j:cancel())
local done,value,why=j:step()
assert(done and not value and why=='cancelled' and called==j.index)
ticks,increment=0xfffffffd,1
j=canvas.job(function(check)
    for i=1,24 do check('fill',i,24) end
    check('commit')
    return 'ok'
end)
assert(run(j,3)=='ok' and j.steps>=6 and j.peak<=5 and j.committed and not j:cancel())
local failed,err=run(canvas.job(function()error('fixture')end))
assert(not failed and err=='job_failed')
increment=0

local function key(x,y) return ('0:0:%dx%d:floor'):format(x,y) end
local function tile(i) return brush.encode(string.char(i%256,(i//256)%256,39,255):rep(96)) end
local function layout(w,h)
    local wall=('#'):rep(w)
    local rows={wall}
    for y=2,h-1 do rows[y]='#'..('o'):rep(w-2)..'#' end
    rows[h]=wall
    return {format='aw-fort-1',width=w,height=h,depth=1,
        buildings={{x=0,y=0,z=0,width=w,height=h,levels={rows}}},
        anchor={site='1234567890abcdef',x=37,y=7,z=0}}
end
local doc={layout=layout(34,18),format='aw-fort-project-1',tiles={},zones={},
    base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
local b=doc.layout.buildings[1]
local room={id='0:0',x=0,y=0,z=0,u=0,v=0,w=b.width,h=b.height,rows=b.levels[1]}
local e=setmetatable({doc=doc,layers=layers.open(doc),history={},future={},layer=1,sliced=true,
    s=room,zones={},shared={},stamp=brush.pixels(tile(3456)),tool='Fill',color=1}, {__index=Class})
e:activate(1)
canvas.prime(e,doc)
local function drain()
    for i=1,20000 do
        if e.pending then e:advanceJob()
        elseif e.paintJob then canvas.advance(e,5)
        else assert(e.complete);return i end
    end
    error('stuck editor')
end
local function exact()
    local expected=assert(layers.write(e,{}))
    local got=e:project()
    assert(#expected.tiles==#got.tiles)
    for i,v in ipairs(expected.tiles) do
        assert(v[1]==got.tiles[i][1] and v[2]==got.tiles[i][2] and v[2]==e:previewArt(v[1]))
    end
    return copy(got)
end
e.motif={w=2,h=2,tile(1),tile(2),tile(3),tile(4)}
e:press('tile',1,1,false)
assert(e.pending and not next(e.tiles) and #e.history==0)
e:action('cancelJob')
assert(not e.pending and not next(e.tiles) and #e.history==0)
e:press('tile',1,1,false)
assert(drain()>3 and e.count==512 and #e.history==1 and e.lastPaint.tiles==512)
local saved=exact()
assert(rebind.validated_project(saved))
e.motif=nil
e:action('undo');drain()
assert(e.count==0 and not next(e.artCache))
e:action('redo');drain()
assert(e.count==512)
-- Layer switch, an edit halfway through redraw, mask, undo and redo.
e:stackEdit('seam',2)
canvas.advance(e,1)
assert(e.paintJob)
local first=e.paintJob
e:change({{e.tiles,key(2,2),tile(512)}})
assert(first.reason=='cancelled' and e.paintJob~=first)
drain();exact()
e:change({{e.layers[1].mask,key(2,2),layers.mask_value(120)}})
drain()
assert(e.lastPaint.tiles==9)
exact()
e:action('undo');drain();exact()
e:action('redo');drain();exact()
e:stackEdit('transition','grain')
canvas.advance(e,3)
local partial=e.paintJob
e.drag={old={}}
canvas.advance(e,3)
assert(e.paintJob==partial and e.paintJob.steps==1)
e.drag=nil
-- A queued pack operation must wait for the current composite and may
-- be cancelled without committing old pixels to preflight.
local checks=0
function modules.collection.begin_job(kind,project)
    assert(kind=='preflight' and e.complete and not e.paintJob)
    assert(#project.tiles==512 and rebind.validated_project(project))
    checks=checks+1
    return canvas.job(function() return {ready=true} end)
end
e.meta={}
e:action('preflight')
assert(e.pending and checks==0)
e:action('cancelJob')
assert(not e.pending and checks==0)
e:action('preflight')
drain()
assert(checks==1 and e.report.ready)
local before=exact()
-- Remove the only painted plane while a partial redraw has been queued.
e:stackEdit('seam',1)
canvas.advance(e,1)
local stale=assert(e.paintJob)
e:stackEdit('delete')
drain()
assert(stale.reason=='cancelled' and not next(e.artCache) and #e:project().tiles==0)
e:action('undo');drain();exact()
print('PASS sliced fill, cancellation, incremental mask halo, pending replacement, redraw before pack preflight and empty layer removal')

-- Validate from exact file bytes, then repeat with the same and changed
-- footprints. A hit must still check site and recalculate exposed edges.
documents.same=copy(before)
documents.broken=copy(before)
documents.broken.tiles[1][2]=tile(5555)
local function open(id,shape)
    local n=0
    local function check(label) if label=='validate' then n=n+1 end end
    local new,reason,stats=rebind.load_bytes(id,shape,check)
    return new,reason,stats,n
end
local loaded,_,stats,n=open('same',doc.layout)
assert(loaded and not stats.verified_hit and n==512)
loaded.tiles[1][2]=tile(303)
local hit,_,reuse,again=open('same',doc.layout)
assert(hit and reuse.verified_hit and again==0 and hit.tiles[1][2]==before.tiles[1][2])
local foreign=copy(doc.layout)
foreign.anchor.site='0000000000000000'
local bad,reason=open('same',foreign)
assert(not bad and reason=='different_site')
assert(not open('broken',doc.layout))
local cut,_,remap=open('same',layout(33,18))
assert(cut and remap.verified_hit and #cut.tiles==496 and rebind.validated_project(cut))
local oldEdges={}
for _,pair in ipairs(before.tiles) do oldEdges[pair[1]]=pair[2] end
local changed=0
for _,pair in ipairs(cut.tiles) do if pair[2]~=oldEdges[pair[1]] then changed=changed+1 end end
assert(changed>0 and changed<=16)
print('PASS exact-byte validation fast path, stale composite and foreign anchor rejected, recalculated boundary',changed)

-- While the pen is down, revealing the lower layer must never show the
-- unmasked top stamp or a blank tile. Finish any stroke before preflight.
e:activate(2)
e.tool,e.stamp='Paint',brush.pixels(tile(6589))
local k=key(3,2)
local under=assert(e:previewArt(k))
e:press('tile',3,2,false);e:finish();drain()
local over=assert(e:previewArt(k))
assert(over~=under)
e.tool,e.maskInk='Mask',0
e:press('tile',3,2,false)
-- At the deadline retain the last complete tile. Re-evaluate next frame.
modules['anvilweave-ascii'].studioClockUs=function() return 5000 end
e.liveUntil=5000
assert(e.drag and e:previewArt(k)==over)
e.liveUntil=10000
assert(e:previewArt(k)==under)
modules['anvilweave-ascii'].studioClockUs,e.liveUntil=nil,nil
e:finish();drain()
e:action('undo');drain()
assert(e:previewArt(k)==over)
e.tool='Paint'
e:press('tile',3,2,true)
assert(e.drag and e:previewArt(k)==under)
e:action('preflight')
assert(not e.drag and checks==1)
drain()
assert(checks==2 and e.report.ready and e:previewArt(k)==under)
print('PASS live mask and erase reveal lower layer, pack preflight flushes active stroke')

-- Capture the actual RGBA ranges issued by the editor. This is a fake
-- driver only. Atlas uploads must preserve every earlier cell in a row.
local stream,png={},{}
local d={submit=function(data,w,h)
    assert(#data%12==0 and w==1200 and h==800)
end}
local function rows(slot,data,offset,w)
    local stride=(w==8 and 128 or 512)*4
    assert(#data%stride==0 and offset+#data//stride<=(w==8 and 768 or 1536))
    stream[#stream+1]={slot=slot,data=data,offset=offset,w=w}
end
d.editor_rows=rows
d.atlas=function(slot,data,w,h)
    assert(data:sub(1,8)=='\137PNG\r\n\26\n')
    png[#png+1]={slot=slot,data=data,w=w,h=h}
end
local viewport={screen_pixel_x=1200,screen_pixel_y=800}
local session={slots={15,16,17},screen={}}
local function frame(a,b,c)
    easel.frame(session,d,viewport,function(surface)
        surface:box(4,4,4,4,c or 0xffffff)
        for i=a,b do surface:feature(0,0,8,12,'vault',0,tile(i)) end
    end)
end
frame(1,10)
assert(#stream==2 and #png==0)
assert(stream[1].slot==15 and stream[1].offset==0 and #stream[1].data==512*16*4)
assert(stream[2].slot==16 and stream[2].offset==0 and #stream[2].data==128*(144+12)*4)
frame(1,10)
assert(#stream==2 and #png==0)
frame(11,18)
local r=stream[3]
assert(#stream==3 and r.slot==16 and r.offset==144 and #r.data==128*24*4)
for i=1,18 do
    local art=brush.pixels(tile(i))
    for row=0,11 do
        local pos=(((i-1)//16*12+row)*128+(i-1)%16*8)*4
        assert(r.data:sub(pos+1,pos+32)==art:sub(row*32+1,row*32+32))
    end
end
frame(19,20,0x003399)
assert(stream[4].slot==15 and stream[4].offset==0)
assert(stream[5].slot==16 and stream[5].offset==156 and #stream[5].data==128*12*4)
-- Replacing a large painting can require more than 832 entries for one
-- frame. Fall back for that frame only, then repopulate on the next.
frame(21,500);frame(501,940)
assert(#png==1 and png[1].slot==16)
local count=#stream
frame(501,940)
assert(#stream==count+1 and stream[#stream].offset==0 and #png==1)
frame(501,940)
assert(#stream==count+1)
d.editor_rows=function() return 'capacity' end
frame(941,941)
assert(#png==2 and png[2].slot==16)
d.editor_rows=nil
frame(942,942)
assert(#png==3 and png[3].slot==16)
print('PASS atlas exact row deltas, unchanged skip, streaming recovery after overflow and PNG fallback')

-- Sparse hand-painted spots touch disjoint 3x3 halos. Successive edits
-- can exceed the queue capacity even when each change has fewer rows.
local sparse={s={id='0:0'},layers={{seam=2,tiles={},mask={},visible=true,opacity=100}}}
local spots=sparse.layers[1].tiles
canvas.prime(sparse,{tiles={}})
for turn=0,7 do
    local edits={}
    for k,v in pairs(spots) do
        edits[#edits+1]={spots,k,v}
        spots[k]=nil
    end
    local raw=tile(4000+turn)
    sparse.s.id=turn..':0'
    for i=0,255 do
        local k=sparse.s.id..':'..(i%32*3+1)..'x'..(i//32*3+1)..':floor'
        spots[k]=raw
        edits[#edits+1]={spots,k,nil}
    end
    local prior=sparse.paintJob
    canvas.refresh(sparse,edits)
    if prior then assert(prior.reason=='cancelled') end
    assert(#edits<=512 and sparse.paintJob.total==256)
    canvas.advance(sparse,1)
    assert(sparse.paintJob)
    for k,v in pairs(sparse.artCache) do assert(spots[k]==v) end
end
for i=1,100 do
    canvas.advance(sparse,4)
    if not sparse.paintJob then break end
end
assert(sparse.complete and not sparse.todo)
for k,v in pairs(spots) do assert(sparse.artCache[k]==v) end
print('PASS repeated sparse edits collapse excess halos to the current document, stale keys evicted')
