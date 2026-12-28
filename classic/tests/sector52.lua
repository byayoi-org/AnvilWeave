-- Independent reads use the same in-memory journal as full recovery.
-- Optional arg[1] is a read-only copy of the real heavy.json fixture.
-- Pass DFHack json/internal.lua as arg[2] for a full large API 1 roundtrip.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local files,mods,reads={},{}
local handles,writes,steps=0,0,0
local path,main,layout
local function reset(shape,prior)
    layout,main,files=shape,prior,{}
    path='test/aw-studio-'..layout.anchor.site..'.json'
    files[path]=main
end
local function exists(name) return files[name]~=nil end
local function open(name,mode)
    assert(name:sub(1,#path)==path)
    local ext=name:sub(#path+1)
    local id=tonumber(ext:match('^%.aws?p(%d+)$'))
    assert(ext=='' and mode=='rb' or ext:match('^%.aws?j[12]$') or id and id>0 and id<=4100)
    if mode=='rb' and not exists(name) then return end
    if mode=='wb' then writes=writes+1;assert(not reads and name~=path)
    elseif reads and id then
        local key=assert(files[name]:match('^AW[PQ]1 %x+ ([%w%-]+)\n'))
        reads[key]=(reads[key] or 0)+1
    end
    handles=handles+1
    local closed=false
    return {
        read=function(_,n)assert(mode=='rb' and not closed);return files[name]:sub(1,n)end,
        write=function(_,s)assert(mode=='wb' and not closed);files[name]=s;return true end,
        close=function()assert(not closed);closed=true;handles=handles-1;return true end,
    }
end
local function module(p)
    local name=p:match('[^/]+$')
    if mods[name] then return mods[name] end
    local m=setmetatable({reqscript=module,io={open=open},dfhack={filesystem={exists=exists}}},
        {__index=_G})
    mods[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local vault,folio,layers=module('vault'),module('folio'),module('layers')
local brush,geo=module('brush'),module('rebind')
local function check()
    assert(handles==0)
    steps=steps+1
end
local function full()
    return assert(vault.open(path,main,layout,nil,check))
end
local function bad(reason,value,why)
    assert(not value and (not reason or why==reason),tostring(why))
end
local function watch(fn)
    local old=writes
    reads={}
    local task=coroutine.create(function()return fn(function()check();coroutine.yield()end)end)
    while true do
        local ok,d,why=coroutine.resume(task)
        assert(ok,d)
        if coroutine.status(task)=='dead' then
            assert(d,why)
            assert(writes==old and handles==0 and reads.base and reads.meta)
            local pages=reads
            reads=nil
            pages.base,pages.meta=nil,nil
            return d,pages
        end
    end
end
local function list(room)
    local entries,pages=watch(function(pause)return vault.regions(path,main,layout,room,pause)end)
    assert(not next(pages))
    return entries
end
local function preview(id,halo,seq)
    local area,pages=watch(function(pause)
        return vault.open_region(path,main,layout,id,halo,pause,seq)
    end)
    local count=0
    for key in pairs(pages) do assert(folio.priority(key,area.room));count=count+1 end
    assert(area.partial and count==area.pages and pages[id] and area.id==id and area.seq==seq)
    return area,pages
end
local function tile(n)
    return brush.encode(string.char(n%256,n//256,25,255):rep(96))
end
local function blank(shape)
    return {format='aw-fort-project-1',layout=shape,tiles={},zones={},stamp=tile(0),
        base={id='aw_studio',theme='vault',color='#123456',trim=true,flags=false}}
end
local function shape()
    local wall=('#'):rep(32)
    local rows={wall}
    for i=1,16 do rows[#rows+1]='#'..('o'):rep(30)..'#' end
    rows[#rows+1]=wall
    local function room(x) return {width=32,height=18,x=x,y=0,z=0,levels={rows}} end
    return {format='aw-fort-1',width=100,height=18,depth=1,buildings={room(0),room(40)},
        anchor={site='1234567890abcdef',x=777,y=22,z=4}}
end
local function key(x,y) return ('0:0:%dx%d:floor'):format(x,y) end
local function sample(n,seam)
    local p={tiles={},mask={},seam=seam,opacity=100,visible=true}
    p.tiles[key(7,7)],p.tiles[key(8,7)],p.tiles[key(9,7)]=tile(n),tile(240),tile(70)
    p.tiles[key(7,8)],p.tiles[key(8,8)]=tile(121),tile(233)
    p.tiles[key(25,8)],p.tiles['1:0:2x2:roof']=tile(20+n),tile(100)
    local q={tiles={[key(3,4)]=tile(128)},mask={[key(4,5)]=('\55'):rep(96)},
        opacity=75,visible=false,name='Hidden',locked=true}
    return assert(layers.write({layers={p,q}},blank(layout),check))
end
local function pixel(doc,k)
    for _,pair in ipairs(doc.tiles) do if pair[1]==k then return pair[2] end end
end
local function location(state,id)
    return path..'.awp'..state.latest.index[id].id
end
local function damage(name)
    local raw=files[name]
    files[name]=raw:sub(1,-2)..'!'
    return raw
end

reset(shape(),'existing')
local focus=assert(folio.region('0:0',7,7))
assert(focus=='r0-0-0-0' and not folio.region('0:0',128,7) and not folio.region('01:0',0,0))
local east,far='r0-0-1-0','r0-0-3-1'
bad('missing',vault.regions(path,main,layout))
local first,second=sample(11,3),sample(169,3)
local state=full()
assert(vault.store(state,first,check))
assert(vault.store(state,second,check))
local entries=list('1:0')
assert(#entries==6 and entries.seq==2 and entries[1].room=='1:0')
assert(entries.token==files[path..'.awj'..state.latest.slot])
entries[1].id='tampered'
assert(list('1:0')[1].id=='r1-0-0-0')
bad('project_changed',vault.open_region(path,main,layout,focus,true,check,1))
bad('invalid_project',vault.open_region(path,main,layout,'../unknown',true,check))
bad('missing',vault.open_region(path,main,layout,'r0-0-2-1',true,check))
bad('invalid_backup',vault.open_region(path,main,layout,focus,false,check))
local area,pages=preview(focus,true,2)
assert(area.token==entries.token)
assert(area.pages==4 and area.total==6 and #area.tiles==1 and not pages[far])
assert(pages[east] and pages['r0-0-0-1'] and pages['r0-0-1-1'])
assert(pixel(area,key(7,7))==pixel(second,key(7,7)) and pixel(area,key(7,7))~=tile(169))
local partial=watch(function(pause)return vault.recover_region(path,main,layout,focus,pause,2)end)
assert(#partial.tiles==1 and pixel(partial,key(7,7))==tile(169))
assert(partial.stack[2].locked and partial.stack[2].name=='Hidden' and #partial.stack[2].mask==1)
assert(#partial.stack[1].tiles==1 and #partial.stack[2].tiles==1)
assert(geo.migrate(partial,layout,nil,check,2048))
partial.stack[2].name='Changed'
assert(vault.recover_region(path,main,layout,focus,check,2).stack[2].name=='Hidden')
local moved=shape()
moved.buildings[1],moved.buildings[2]=moved.buildings[2],moved.buildings[1]
bad('invalid_backup',vault.open_region(path,main,moved,focus,true,check))
print('PASS independent directory, priority, exact seam and diagonal halo, hidden masks, isolated recovery')

local remote=location(state,far)
local saved=damage(remote)
local fallback=full()
assert(fallback.broken and fallback.latest.seq==1 and pixel(fallback.draft,key(7,7))==pixel(first,key(7,7)))
assert(list('0:0').seq==2)
assert(pixel(preview(focus,true,2),key(7,7))==pixel(second,key(7,7)))
bad('invalid_backup',vault.open_region(path,main,layout,far,true,check))
bad('invalid_backup',vault.recover_region(path,main,layout,far,check))
files[remote]=saved
local near=location(state,east)
saved=damage(near)
bad('invalid_backup',vault.open_region(path,main,layout,focus,true,check))
bad('invalid_backup',vault.recover_region(path,main,layout,focus,check))
assert(preview(far,true,2).pages==1)
files[near]=saved
for _,file in ipairs{path,location(state,'base'),location(state,'meta'),location(state,focus),
    path..'.awj'..state.latest.slot} do
    local old=files[file]
    local changed=false
    bad('project_changed',vault.open_region(path,main,layout,focus,true,function(phase)
        if not changed and phase=='validate' then damage(file);changed=true end
    end,2))
    assert(changed)
    files[file]=old
end
assert(vault.saved(state,main))
bad('missing',vault.regions(path,main,layout))
bad('project_changed',vault.recover_region(path,main,layout,focus,check,2))
reset(shape(),'new')
state=full()
assert(vault.store(state,sample(32,0),check))
damage(location(state,east))
local broken=full()
assert(broken.broken and not broken.draft and not broken.latest)
local count=writes
bad('invalid_backup',vault.store(broken,sample(19,0),check))
assert(writes==count)
assert(preview(focus,true,1).pages==1)
assert(vault.recover_region(path,main,layout,focus,check,1))
-- The same broken adjacent page is irrelevant to a seam that does not
-- reach the shared border, even when the layer has other active seams.
reset(shape(),'paint')
state=full()
local middle=layers.open(sample(41,3))
middle[1].tiles[key(4,3)],middle[1].tiles[key(7,7)]=tile(12),nil
assert(vault.store(state,assert(layers.write({layers=middle},blank(layout))),check))
damage(location(state,east))
local intact=preview(focus,true,1)
assert(intact.pages==1 and pixel(intact,key(4,3))==tile(12))
print('PASS damaged remote and adjacent pages, previous complete generation, stale guards and tombstone')

-- Replace the whole directory without changing the path, main or serial.
reset(shape(),'same')
local original=full()
assert(vault.store(original,sample(10,0),check))
local initialList=list('0:0')
local chosen=assert(vault.open_region(path,main,layout,focus,true,check,1,nil,initialList.token))
assert(vault.unchanged(original))
reset(shape(),'same')
local replacement=full()
assert(vault.store(replacement,sample(99,0),check))
assert(not vault.unchanged(original) and vault.unchanged(replacement))
bad('project_changed',vault.open_region(path,main,layout,focus,true,check,1,nil,initialList.token))
bad('project_changed',vault.recover_region(path,main,layout,focus,check,1,nil,chosen.token))
local freshList=list('0:0')
assert(freshList.seq==initialList.seq and freshList.token~=chosen.token)
bad('project_changed',vault.recover_region(path,main,layout,focus,check,1,nil,chosen.token))
assert(pixel(vault.recover_region(path,main,layout,focus,check,1,nil,freshList.token),key(7,7))==tile(99))
-- The last cancellation point precedes the entire verification sweep.
-- A changed page at that point prevents any new header from appearing.
local badPage=location(replacement,focus)
local intactPage=files[badPage]
local changed=false
bad('project_changed',vault.store(replacement,sample(99,0),function(phase,i,total)
    check()
    if phase=='partition' and i==8 and total==8 then
        assert(not changed)
        changed=true
        damage(badPage)
    end
end))
assert(changed and not files[path..'.awj2'])
files[badPage]=intactPage
assert(vault.unchanged(replacement))
local final=false
assert(vault.store(replacement,sample(99,0),function(phase,i,total)
    assert(not final,'writer yielded after the last page before publishing')
    if phase=='partition' and i==8 and total==8 then final=true end
end))
assert(final and replacement.seq==2)
print('PASS exact preview token, reused serial, interrupted last check and protected broken handles')

-- A damaged draft must not block a separate index of the main file.
local json=assert(assert(folio.split(blank(layout))).meta:match('"project":(%b{})'))
json=json:gsub('"tiles":%[%]','"tiles":[["0:0:7x7:floor","'..tile(123)..'"]]')
reset(shape(),json)
state=full()
assert(vault.store(state,sample(54,0),check))
damage(location(state,east))
local journal={}
for k,v in pairs(files) do journal[k]=v end
bad('missing',vault.regions(path,main,layout,nil,check,'saved'))
files[path..'.awsj1']='foreign header'
bad('invalid_backup',vault.index_saved(path,main,{layout=layout},check))
assert(files[path..'.awsj1']=='foreign header')
files[path..'.awsj1']=nil
files[path..'.awsp1']='foreign page'
bad('write_failed',vault.index_saved(path,main,{layout=layout},check))
assert(files[path..'.awsp1']=='foreign page')
files[path..'.awsp1']=nil
local index=assert(vault.index_saved(path,main,{layout=layout},check))
assert(index.written==3)
local savedList=assert(vault.regions(path,main,layout,'0:0',check,'saved'))
assert(#savedList==1 and savedList[1].id==focus)
local visible=watch(function(pause)
    return vault.open_region(path,main,layout,focus,true,pause,savedList.seq,'saved',savedList.token)
end)
assert(pixel(visible,key(7,7))==tile(123))
local savedDoc=assert(vault.recover_region(path,main,layout,focus,check,1,'saved',visible.token))
assert(pixel(savedDoc,key(7,7))==tile(123))
assert(pixel(vault.open_region(path,main,layout,focus,true,check,1),key(7,7))==tile(54))
for k,v in pairs(journal) do assert(files[k]==v) end
vault.forget_regions()
files[path]=json..' '
bad('project_changed',vault.index_saved(path,main,{layout=layout},check))
bad('project_changed',vault.regions(path,main,layout,nil,check,'saved'))
files[path]=main
reads={}
local held=assert(vault.track(path,main,layout,check))
assert(reads.base and not reads.meta)
for k in pairs(reads) do assert(k=='base') end
reads=nil
local priorWrites=writes
bad('project_changed',vault.store(held,savedDoc,check))
bad('project_changed',vault.saved(held,json..' '))
bad('project_changed',vault.store(held,savedDoc,check))
assert(writes==priorWrites)
assert(vault.saved(held,main))
bad('missing',vault.regions(path,main,layout,nil,check))
assert(vault.store(held,sample(64,0),check))
assert(pixel(full().draft,key(7,7))==tile(64))
assert(pixel(vault.open_region(path,main,layout,focus,true,check,1,'saved'),key(7,7))==tile(123))
-- A different main file has its own saved index. Its explicit selection
-- may track an older draft without adopting that draft or allowing writes.
main=json..'\n'
files[path]=main
assert(vault.index_saved(path,main,{layout=layout},check))
bad('project_changed',vault.track(path,main,layout,check))
local oldBase=location(held,'base')
local intactBase=damage(oldBase)
bad('invalid_backup',vault.track(path,main,layout,check,true))
files[oldBase]=intactBase
local stale=assert(vault.track(path,main,layout,check,true))
assert(not stale.draft and vault.unchanged(stale))
bad('project_changed',vault.store(stale,savedDoc,check))
files[path]=json
assert(not vault.unchanged(stale))
bad('project_changed',vault.track(path,main,layout,check,true))
bad('project_changed',vault.saved(stale,main))
files[path]=main
bad('project_changed',vault.store(stale,savedDoc,check))
assert(vault.saved(stale,main))
assert(vault.store(stale,savedDoc,check))
print('PASS separate saved index, main authority, collision protection and tracked editor write lock')

if arg[1] then
    local f=assert(io.open(arg[1],'rb'))
    local bytes=f:read('*a')
    f:close()
    local heavy=assert(module('stream').decode(bytes,check,16777216))
    reset(heavy.layout,bytes)
    assert(vault.store(full(),heavy,check))
    local regions=list('10:0')
    local view=preview(regions[1].id,true,1)
    assert(#view.tiles>0 and view.pages<#regions)
    for _,v in ipairs(view.tiles) do assert(v[2]==pixel(heavy,v[1])) end
    print(('PASS heavy fixture %d bytes, %d/%d regions read, %d exact pixels'):format(
        #bytes,view.pages,#regions,#view.tiles))
end

-- Fill every possible room/level slot. Two entirely different generations
-- exercise the top page id and keep the main file read-only throughout.
local wide=shape()
wide.width,wide.height,wide.depth,wide.buildings=1024,1024,4,{}
local level={'###','#o#','###'}
local keys={}
for i=0,511 do
    wide.buildings[i+1]={x=i%32*32,y=i//32*64,z=0,width=3,height=3,levels={level,level,level,level}}
    for z=0,3 do keys[#keys+1]=i..':'..z..':1x1:floor' end
end
reset(wide,nil)
local e={layers={},capacity=2048}
for i=1,8 do
    local p={visible=i==8,opacity=100,tiles={},mask={}}
    for n,k in ipairs(keys) do
        p.tiles[k]=tile(i*2048+n)
        p.mask[k]=string.char(i==8 and 255 or (n+i)%256):rep(96)
    end
    e.layers[i]=p
end
local function write()
    local d=assert(layers.write(e,blank(layout),check))
    assert(#d.tiles==2048)
    return d
end
local big=write()
local host=arg[2] and assert(loadfile(arg[2]))()
local encoded
if host then
    encoded=host:encode(big)
    assert(#encoded>8388608 and #encoded<=16777216)
    local parsed=assert(module('stream').decode(encoded,check,16777216))
    assert(host:encode(parsed)==encoded and host:encode(host:decode(encoded))==encoded)
    big=assert(geo.migrate(parsed,layout,#encoded,check,2048))
    assert(host:encode(big)==encoded)
end
state=full()
local initial=assert(vault.store(state,big,check))
assert(initial.written==2050 and initial.bytes>8388608 and initial.bytes<=16777217)
local result=full()
assert(result.draft and #result.draft.tiles==2048)
if host then
    assert(host:encode(result.draft)==encoded)
    print(('PASS %d identical API 1 bytes through host and sliced JSON, migration, split, disk and reload'):format(#encoded))
end
for i,p in ipairs(result.draft.stack) do
    assert(#p.tiles==2048 and #p.mask==2048)
    for _,v in ipairs(p.tiles) do assert(v[2]==e.layers[i].tiles[v[1]]) end
end
main=(encoded or '{}')..(' '):rep(16777216-#(encoded or '{}'))
files[path]=main
state=full()
assert(not state.draft)
for n,k in ipairs(keys) do e.layers[8].tiles[k]=tile(40000+n) end
big=write()
big.stamp=tile(44)
assert(vault.store(state,big,check).written==2050)
for i=1,4100 do assert(files[path..'.awp'..i]) end
local catalog=list('511:3')
assert(#catalog==2048 and catalog[1].id=='r511-3-0-0')
local region=preview(catalog[1].id,true,2)
assert(region.pages==1 and region.total==2048 and pixel(region,keys[2048])==tile(42048))
local latest=full()
assert(latest.draft and #latest.draft.tiles==2048 and not latest.broken)
local k=keys[2048]
e.layers[8].tiles[k]=tile(61000)
big=write()
big.stamp=tile(44)
local delta=assert(vault.store(latest,big,check))
assert(delta.written==1 and delta.reused==2049)
assert(pixel(preview(catalog[1].id,true,3),k)==tile(61000))
bad('project_changed',vault.open(path,main..' ',layout)) -- now below the cap, but a stale caller
bad('project_too_large',vault.open(path,main..(' '):rep(16777217),layout))
assert(files[path]==main and handles==0)
print(('PASS 2048 cells x 8 layers and masks, %d bytes, 4100 slots, 16 MiB baseline, '..
    '1/2048 regions read, %d reused, %d checks'):format(initial.bytes,delta.reused,steps))
