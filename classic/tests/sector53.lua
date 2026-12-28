-- Exercise both journal banks and a warm single-page read at the 4096
-- position ceiling. Everything stays on an in-memory seekable disk.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local site='0011223344556677'
local path='test/aw-studio-'..site..'.json'
local disk,mods={},{}
local handles,writes,checks=0,0,0
local watch,reads,biggest=nil,{},0
local function exists(name)return disk[name]~=nil end
local function open(name,mode)
    local suffix=name:sub(#path+1)
    local id=tonumber(suffix:match('^%.awp(%d+)$'))
    assert(name:sub(1,#path)==path and (suffix=='' and mode=='rb'
        or suffix:match('^%.awj[12]$') or id and id>=1 and id<=8196))
    if mode=='wb' then
        assert(not watch and name~=path)
        writes=writes+1
    elseif not disk[name] then return end
    if watch and id then reads[id]=(reads[id] or 0)+1 end
    handles=handles+1
    local at,closed=0,false
    return {
        seek=function(_,op,n)
            assert(not closed)
            if op=='end' then at=#disk[name] else assert(op=='set' and n==0);at=0 end
            return at
        end,
        read=function(_,n)
            assert(not closed and mode=='rb' and n>0)
            if watch and (name==path or id and id<3) then biggest=math.max(biggest,n) end
            if at==#disk[name] then return nil end
            local b=disk[name]:sub(at+1,at+n)
            at=at+#b
            return b
        end,
        write=function(_,s)
            assert(not closed and mode=='wb')
            disk[name]=s
            return true
        end,
        close=function()
            assert(not closed)
            closed=true;handles=handles-1
            return true
        end,
    }
end
local function module(p)
    local name=p:match('[^/]+$')
    if mods[name] then return mods[name] end
    local m=setmetatable({reqscript=module,io={open=open},dfhack={filesystem={exists=exists}}},{__index=_G})
    mods[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local vault,folio,geo,brush=module('vault'),module('folio'),module('rebind'),module('brush')
local function check() assert(handles==0);checks=checks+1 end
local function stamp(i)
    return brush.encode(string.char(i%256,(i//256)%256,99,255):rep(96))
end
local level={'###########','#ooooooooo#','###########'}
local layout={format='aw-fort-1',width=512,height=64,depth=4,buildings={},
    anchor={site=site,x=77,y=17,z=3}}
local doc={layout=layout,format='aw-fort-project-1',base={id='aw_studio',theme='vault',
    color='#abcdef',trim=true,flags=false},tiles={},zones={},stack={}}
for i=1,8 do
    doc.stack[i]={tiles={},mask={},visible=i==8,locked=false,opacity=100}
end
local mask=('ff'):rep(96)
for i=0,511 do
    layout.buildings[i+1]={width=11,height=3,x=i%32*16,y=i//32*4,z=0,levels={level,level,level,level}}
    for z=0,3 do
        local room=i..':'..z
        doc.zones[#doc.zones+1]={room,'vault'}
        for _,x in ipairs{1,9} do
            local id=room..':'..x..'x1:floor'
            local art=stamp(#doc.tiles+1)
            doc.tiles[#doc.tiles+1]={id,art}
            for _,plane in ipairs(doc.stack) do
                plane.tiles[#plane.tiles+1]={id,art}
                plane.mask[#plane.mask+1]={id,mask}
            end
        end
    end
end
assert(#doc.tiles==4096 and #doc.zones==2048)
assert(not geo.migrate(doc,layout,nil,check,2048))
assert(not geo.migrate(doc,layout,33554433,check,4096))
assert(geo.migrate(doc,layout,33554432,check,4096))
assert(not geo.migrate(doc,layout,16777217,check,2048))
doc.stack[1].mask[1][1]='0:0:1x1:roof'
assert(not folio.split(doc))
assert(not geo.migrate(doc,layout,nil,check,4096))
doc.stack[1].mask[1][1]=doc.tiles[1][1]
-- Optional independent host-encoder compatibility and reload.
if arg[1] then
    local host=assert(loadfile(arg[1]))()
    local raw=host:encode(doc)
    local encode=module('stream').encode_project
    local function enc(obj) return host:encode(obj,nil,{pretty=false,indent='\t'}) end
    local yieldCount=0
    local function mark() yieldCount=yieldCount+1 end
    assert(encode(doc,enc,mark)==raw and yieldCount>4096)
    local exceptional={layout={title='朱砂「屋顶」'},layers={{tiles={{'1:0:4x6:wall','AAa+/=='}}}},
        tiles={{'line\nbreak','\\path"quoted"'},{'4:5:1x4:floor','ab\000c'}},zones={}}
    assert(encode(exceptional,enc,mark)==enc(exceptional))
    local cancelled=pcall(encode,doc,enc,function()error('cancelled') end)
    assert(not cancelled and host:encode(doc)==raw)
    print('PASS sliced encode bytes equal, Unicode and escape fallback, cancellation',yieldCount)
    assert(#raw>16777216 and #raw<=33554432)
    assert(not module('stream').decode(raw,check,16777216))
    local parsed=assert(module('stream').decode(raw,check,33554432))
    assert(host:encode(parsed)==raw)
    assert(geo.load_bytes(raw,layout,check))
    geo.forget_cache()
    print(('PASS API 1 large project %d bytes, host encode and sliced decode'):format(#raw))
end
collectgarbage('collect')
local main='{}'..(' '):rep(262144)
disk[path]=main
local state=assert(vault.open(path,main,layout,nil,check))
local first=assert(vault.store(state,doc,check))
assert(first.written==4098 and first.bytes>16777216 and first.bytes<=33554432)
local loaded=assert(vault.open(path,main,layout,'511:3',check))
assert(loaded.draft and not loaded.broken and #loaded.draft.tiles==4096)
for _,plane in ipairs(loaded.draft.stack) do
    assert(#plane.tiles==4096 and #plane.mask==4096)
end
loaded=nil
collectgarbage('collect')
for n,pair in ipairs(doc.tiles) do
    local s=stamp(4100+n)
    pair[2],doc.stack[8].tiles[n][2]=s,s
end
doc.stamp=stamp(9000)
main=main..' '
disk[path]=main
state=assert(vault.open(path,main,layout,nil,check))
assert(not state.draft)
assert(vault.store(state,doc,check).written==4098)
for i=1,8196 do assert(disk[path..'.awp'..i]) end
local area='r511-3-1-0'
local key='511:3:9x1:floor'
local index=assert(vault.regions(path,main,layout,'511:3',check))
assert(#index==4096 and index[2].id==area)
local function preview()
    return vault.open_region(path,main,layout,area,true,check,index.seq,nil,index.token)
end
local count=writes
watch=true
local start=checks
local page=assert(preview())
assert(page.pages==1 and page.total==4096 and #page.tiles==1)
assert(page.tiles[1][1]==key and page.tiles[1][2]==stamp(8196))
local cold=checks-start
start=checks
assert(preview().pages==1)
local warm=checks-start
assert(warm<cold and biggest<=65536)
for id in pairs(reads) do assert(id<5 or id==state.latest.index[area].id) end
-- Same table identity cannot hide a changed live survey or guard failure.
local prior=level[2]
level[2]='#oooooooo##'
assert(not preview())
level[2]=prior
assert(preview())
local function damage(name)
    local saved=disk[name]
    disk[name]=saved:sub(1,-2)..'!'
    local ok,why=preview()
    assert(not ok and why=='project_changed',why)
    disk[name]=saved
end
damage(path)
damage(path..'.awp'..state.latest.index.base.id)
local other=path..'.awp'..state.latest.index['r0-0-0-0'].id
local raw=disk[other]
disk[other]='broken'
assert(preview())
assert(not vault.open_region(path,main,layout,'r0-0-0-0',true,check,index.seq))
disk[other]=raw
assert(writes==count and handles==0)
watch=false
doc.tiles[4096][2]=stamp(8999)
doc.stack[8].tiles[4096][2]=stamp(8999)
local change=assert(vault.store(state,doc,check))
assert(change.written==1 and change.reused==4097 and change.changed[area])
assert(not preview())
index=assert(vault.regions(path,main,layout,'511:3',check))
assert(preview().tiles[1][2]==stamp(8999))
vault.forget_regions()
assert(handles==0)
print(('PASS 4096 sparse regions, 8 layers and masks, 2048 zones, %d checkpoint bytes, 8196 slots, 4097 reused, %d -> %d checkpoints, max warm base read %d')
    :format(first.bytes,cold,warm,biggest))
