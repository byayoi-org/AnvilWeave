-- Real pinned ward parser, compiler, atlas, map projector and archive path.
-- No game required. Optional arg[1] is DFHack json/internal.lua. Optional
-- arg[2] is a fresh output directory containing an empty mods/aw_hero/.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
-- pack53.lua invokes the same archive path with twice as many stamps.
local wide=(...)=='wide'
local emit=select(2,...)
local N,cols=wide and 4096 or 2048,wide and 32 or 16
local rows,ruleCount=N//64,N+2048+180
local sheetHeight=(240+N+cols-1)//cols*12
local atlasSize=sheetHeight//12*cols
local df,world,host,_,reset=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
reset()
local base=arg[2] and arg[2]:gsub('\\','/') or 'T:/pack52'
local installed=base..'/mods/aw_hero/'
local files,inventory={},{}
local function save(name,data)
    if type(emit)=='function' then emit(name,data);return end
    if not arg[2] then return end
    local path=base..'/'..name
    assert(not io.open(path,'rb'),'use a fresh output directory')
    local f=assert(io.open(path,'wb'))
    assert(f:write(data));assert(f:close())
end
local function open(path,mode)
    if arg[2] and path:sub(1,#installed)==installed then
        assert(mode=='rb')
        return io.open(path,mode)
    end
    if mode=='rb' then
        if not files[path] then return end
        return {read=function(_,n)return files[path]:sub(1,n) end,seek=function()return #files[path] end,
            close=function() return true end}
    end
    assert(mode=='wb' and path:match('%.awtmp$') and not files[path])
    return {write=function(_,b)files[path]=b;return true end,close=function()return true end}
end
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do if v~='\0' then out[k]=copy(v) end end
    return out
end
local json={}
if arg[1] then
    local codec=assert(loadfile(arg[1]))()
    function json.encode(t,o) return codec:encode(t,nil,o) end
    function json.decode(bytes) return codec:decode(bytes) end
else
    local docs={}
    function json.encode(t) docs[#docs+1]=copy(t);return '{}'..#docs end
    function json.decode(bytes) return copy(docs[tonumber(bytes:sub(3))]) end
end
local site={world_origin=function()return 'test' end,id=function()return 43 end,loaded=function()return true end}
local media={}
local retries=0
local function readFile(origin,name,max)
    local f=open(assert(origin:sub(2):match('^.*/'))..name,'rb')
    if not f then return nil,'missing' end
    local data=f:read(max+1);f:close()
    if #data>max then return nil,'too_large' end
    return data
end
if arg[2] then
    local m=setmetatable({},{__index=_G})
    assert(loadfile(dir..'/../../mod/anvilweave/scripts_modinstalled/internal/anvilweave/media-files.lua','t',m))()
    readFile=m.read_file
end
function media.read_file(origin,name,max,why)
    if name=='aw-ascii.txt' and max>65536 then
        assert(max==589824)
        retries=retries+1
    end
    return readFile(origin,name,max,why)
end
local mods={hosts=host.reqscript('hosts'),['host-buildings']=host.reqscript('host-buildings'),
    ['host-items']=host.reqscript('host-items'),['host-site']=site,['media-files']=media,
    ['host-time']={tick=function()return 0 end},wind={flag_reader=function()return function()return 'still' end end},data={}}
local fs={exists=function(path)return files[path]~=nil end,
    listdir_recursive=function(path)assert(path==base..'/mods');return inventory end}
local function module(path)
    local name=path:match('[^/]+$')
    if mods[name] then return mods[name] end
    local m=setmetatable({reqscript=module,io={open=open},dfhack={filesystem=fs,getDFPath=function()return base end},
        os={remove=function(p) files[p]=nil;return true end,
            rename=function(a,b)assert(files[a] and not files[b]);files[b],files[a]=files[a],nil;return true end},
        require=function(k)
            if k=='json' then return json end
            assert(k=='script-manager')
            return {get_mod_paths=function()return {}end}
        end},{__index=host})
    mods[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local brush,ward,manifest=module('brush'),module('ward'),module('manifest')
local catalog,collection,geo=module('catalog'),module('collection'),module('rebind')
local salt=assert(ward.tag_source())
local function room(x,y,w,h)
    local rows={('#'):rep(w)}
    for j=2,h-1 do rows[j]='#'..('o'):rep(w-2)..'#' end
    rows[h]=rows[1]
    local b={x=x,y=y,z=0,width=w,height=h,pins={},levels={}}
    for j=1,4 do b.pins[j]=ward.pin(x,y,j-1,salt);b.levels[j]=rows end
    return b
end
local layout={format='aw-fort-1',width=224,height=80,depth=4,
    anchor={site=ward.pin(0,0,0,salt),x=20,y=16,z=4},buildings={room(0,0,66,rows+2)}}
-- Keep the painted storey unambiguous even when all four floor outlines match.
layout.buildings[1].uses={'DiningHall','Bedroom','Office','Workshop'}
local doc={format='aw-fort-project-1',layout=layout,tiles={},zones={},
    base={theme='vault',color='#d34443',flags=true,trim=true,id='aw_studio'}}
for i=0,511 do
    if i>0 then layout.buildings[i+1]=room(80+(i%32)*4,(i//32)*4,3,3) end
    for j=0,3 do doc.zones[#doc.zones+1]={i..':'..j,brush.themes[j+1]} end
end
local function add(i)
    return {('0:0:%dx%d:floor'):format((i-1)%64+1,(i-1)//64+1),
        brush.encode(string.pack('>I4',i*256+255):rep(96))}
end
for i=1,N do doc.tiles[i]=add(i) end
local text,png=brush.compile(doc)
assert(#text>65536 and #text<=589824 and #png<2097152)
local spec=assert(manifest.parse(text))
assert(spec.ward_tiles==N and spec.rule_count==ruleCount and manifest.check_image(spec,png)==atlasSize)
local function dimensions(data,w,h)
    local x,y=string.unpack('>I4I4',data,17)
    assert(x==w and y==h and x<=2048 and y<=2048)
end
dimensions(png,cols*8,sheetHeight)
-- Read every stored DEFLATE block, including the partial final block.
local function unpackImage(data)
    local parts,pos={},assert(data:find('IDAT',1,true))+6
    repeat
        local last,n,inv,p=string.unpack('<BI2I2',data,pos)
        assert(n+inv==65535)
        parts[#parts+1]=data:sub(p,p+n-1)
        pos=p+n
    until last==1
    return table.concat(parts)
end
local pixels=unpackImage(png)
local stride=cols*32+1
assert(#pixels==stride*sheetHeight)
for i=1,N do
    local at=239+i
    local raw=brush.pixels(doc.tiles[i][2])
    for y=0,11 do
        local pos=(at//cols*12+y)*stride+at%cols*32+2
        assert(pixels:sub(pos,pos+31)==raw:sub(y*32+1,y*32+32))
    end
end
print(('PASS %d distinct stamps + 2048 zones, %d rules, %d manifest bytes, %d PNG bytes, all %d RGBA pixels'):format(N,spec.rule_count,#text,#png,N*96))

-- The expanded envelope is never granted to general, mixed or unpinned packs.
local function reject(s) assert(not manifest.parse(s,'aw_hero')) end
reject(text..'floor = 1\n')
reject((text:gsub('format = 10','format = 9')))
local nextTile=text..'keep[kind:ward,part:tile,pin:ffffffffffffffff,at:4x0,face:wall] = 1\n'
if wide then reject(nextTile) else assert(manifest.parse(nextTile)) end
reject(text..'keep[kind:ward,part:zone,pin:ffffffffffffffff,style:1] = 0\n')
local function pad(s,n)
    local len=n-#s
    return s..('#'..('a'):rep(254)..'\n'):rep(len//256)..('#'):rep(len%256)
end
reject(pad('format=10\n# keep[kind:ward,pin:]\nfloor=0\n',65537))
local full=pad(text,589824)
assert(manifest.parse(full));reject(full..' ')
doc.tiles[N+1]=add(N+1)
if wide then assert(select(2,brush.compile(doc))=='rule_limit')
else
    local more,img=brush.compile(doc)
    assert(manifest.parse(more).ward_tiles==2049)
    dimensions(img,256,864)
    doc.tiles[N+1][2]=doc.tiles[1][2]
    local repeatText,repeatImg=brush.compile(doc)
    assert(manifest.parse(repeatText).ward_tiles==2049 and repeatImg==png)
end
doc.tiles[N+1]=nil
assert(not manifest.check_image(spec,png:sub(1,20)..string.pack('>I4',2052)..png:sub(25)))
assert(not manifest.check_image(spec,png..('x'):rep(8388609-#png)))
print('PASS exact 576 KiB limit, 2049th zone and position boundary, mixed selectors, legacy formats, oversized PNG rejected')

-- Synthetic 64x32 or 64x64 interior, pin from ward.lua. The keep compiler
-- uses a compact animation palette. Resolve that palette before comparing.
local blocks={}
function mods.hosts.dimensions() return 96,80,4 end
mods['host-buildings'].all=function()return {} end
function mods.hosts.tile_block(x,y,z)
    if z~=0 then return end
    local k=x//16*32+y//16
    if blocks[k] then return blocks[k] end
    local b={tiletype={},designation={},occupancy={}}
    for i=0,15 do
        b.tiletype[i],b.designation[i],b.occupancy[i]={},{},{}
        for j=0,15 do
            local u,v=x+i,y+j
            local wall=u<=65 and v<=rows+1 and (u==0 or u==65 or v==0 or v==rows+1)
            b.tiletype[i][j]=wall and 14 or 1
            b.occupancy[i][j]={building=0,item=false}
            b.designation[i][j]={hidden=false,flow_size=0,outside=false}
        end
    end
    blocks[k]=b
    return b
end
local function verifyChannel(fn,timeline)
    local full={x1=1,x2=64,y1=1,y2=rows,z=0}
    local part={x1=31,x2=42,y1=7,y2=16,z=0}
    local seen={}
    local function frame(v,n)
        local edits,removals=fn(v)
        for _,id in ipairs(removals or {}) do seen[id]=nil end
        for _,row in ipairs(edits or {}) do seen[row.id]=row end
        local packed={}
        for _,row in pairs(seen) do
            assert(row.x>=v.x1 and row.x<=v.x2 and row.y>=v.y1 and row.y<=v.y2 and row.z==0)
            assert(row.opacity==100 and row.keep_pass==0)
            packed[#packed+1]=string.pack('<I2I2I2I2I2BB',row.x,row.y,8,12,row.index,0,100)
        end
        assert(#packed==n,'expected '..n..', got '..#packed)
        local raw=assert(timeline.apply({layers={table.concat(packed)}}))[1]
        for pos=1,#raw,12 do
            local x,y,_,_,index=string.unpack('<I2I2I2I2I2',raw,pos)
            assert(index==240+(y-1)*64+x-1)
        end
        assert(not fn(v))
    end
    frame(full,N);frame(part,120);frame(full,N)
end
local count=0
local api=module('art').new(function(opts,data)
    assert(opts.id=='.studio' and opts.kind=='keep' and data==png)
    return {atlas=function(_,_,_,w,h)assert(w==8 and h==12);return atlasSize end,
        composition=function()return true end,
        onDelta=function(_,fn)verifyChannel(fn,opts.timeline);count=count+1;return true end,
        stop=function()end}
end)
assert(api.preview(text,png))
assert(api.preview() and count==1)
print('PASS Studio temporary channel, animated palette and pinned map projection',N,120,N)

local checked=assert(geo.validated_project(doc))
assert(#checked.tiles==N and #checked.zones==2048)
local function unzip(bytes)
    local p,entries=1,{}
    while bytes:sub(p,p+3)=='PK\3\4' do
        local size,raw,len=string.unpack('<I4I4I2',bytes,p+18)
        local key=bytes:sub(p+30,p+29+len)
        assert(size==raw and not entries[key])
        entries[key]=bytes:sub(p+30+len,p+29+len+raw)
        p=p+30+len+raw
    end
    assert(bytes:sub(p,p+3)=='PK\1\2')
    return entries
end
local function generated(path)return assert(files[base..'/'..path])end
local zip=generated(assert(collection.export(doc,1)))
local files2=unzip(zip)
assert(files2['aw_decor_01/tiles.png']==png and manifest.parse(files2['aw_decor_01/aw-ascii.txt']).rule_count==ruleCount)
save('aw_decor_01.zip',zip)
local share=generated(assert(collection.share(doc)))
local samples=unzip(share)
assert(samples['README.txt']:find(wide and '0.53' or '0.43',1,true))
local swCols,scale=25,wide and 1 or 2
local swWidth,swHeight=swCols*8*scale,((N+8+swCols-1)//swCols)*12*scale
dimensions(samples['preview.png'],swWidth,swHeight)
assert(#share<=8388608)
local sheet=unpackImage(samples['preview.png'])
for i=0,N-1 do
    local p=(i//swCols*12*scale)*(swWidth*4+1)+i%swCols*32*scale+2
    assert(string.unpack('>I4',sheet,p)==(i+1)*256+255)
end
local template=generated(assert(collection.save(doc,1)))
if arg[1] then assert(samples['aw-template-01.json']==template) end
assert(#json.decode(samples['aw-template-01.json']).rooms[1].tiles==N)
local target=copy(doc)
target.zones,target.tiles={},{}
local restored,reason,stats=collection.apply(target,1,N)
assert(restored,reason)
assert(stats.tiles==N and #restored.tiles==N)
for i,row in ipairs(restored.tiles) do assert(row[1]==doc.tiles[i][1] and row[2]==doc.tiles[i][2]) end
assert(select(2,collection.apply(target,1))=='too_many_tiles')
if wide then assert(select(2,collection.apply(target,1,2048))=='too_many_tiles') end
if arg[1] then save('aw-share-01.zip',share) end
print(('PASS portable template, %d samples on %dx%d sheet, %d ZIP bytes, %d share bytes'):format(N,swWidth,swHeight,#zip,#share))
-- Keep pre-0.52 draft signatures readable. A version can cross either
-- independent limit, and a later rollback can cross back again.
local old={format=doc.format,base=doc.base,layout=layout,zones={{'0:0','vault'}},tiles={}}
local legacy=assert(collection.publish_zip(old,{id='aw_old',title='Legacy',managed=true}))
local function signature(path,minimum)
    local entries=unzip(generated(path))
    local info=entries['aw_old/info.txt']
    local desc='Adaptive walls, floors and roofs. Custom finishes target the original fortress. Requires DFHack and AW Classic ASCII '..minimum..'+ (AnvilWeave). Enable in aw-art.'
    assert(info:find('[DESCRIPTION:'..desc..']',1,true))
    assert(info:find('[STEAM_DESCRIPTION:'..desc..']',1,true))
    return entries['aw_old/aw-ascii.txt']
end
signature(legacy,'0.40')
for i=2,953 do old.zones[i]={doc.zones[i][1],'vault'} end
local next_version=assert(collection.upgrade('aw_old','patch'))
local upgraded=assert(collection.publish_zip(old,next_version))
local threshold=signature(upgraded,'0.52')
assert(#threshold<=65536 and manifest.parse(threshold).rule_count==1025)
local report=assert(collection.compare('aw_old',1,2))
signature(assert(collection.rollback(report)),'0.40')
assert(#assert(collection.history('aw_old'))==3)
print('PASS legacy 0.40 metadata, 1025-rule sub-64 KiB upgrade to 0.52 and rollback')
if wide then
    old.zones={}
    for i=1,2048 do old.tiles[i]=doc.tiles[i] end
    signature(assert(collection.publish_zip(old,assert(collection.upgrade('aw_old','patch')))),'0.52')
    old.tiles[2049]={doc.tiles[2049][1],doc.tiles[1][2]}
    local crossed=signature(assert(collection.publish_zip(old,assert(collection.upgrade('aw_old','patch')))),'0.53')
    local parsed=assert(manifest.parse(crossed))
    assert(#crossed<393216 and parsed.rule_count<4608 and parsed.ward_tiles==2049)
    local tilereport=assert(collection.compare('aw_old',4,5))
    signature(assert(collection.rollback(tilereport)),'0.52')
    print('PASS 0.52 -> 0.53 by painted positions alone, same atlas, rollback to 0.52')
end
local filename,r=collection.publish_zip(doc,{id='aw_hero',title='AW Hero',managed=true})
assert(filename,r.issue)
local bytes=generated(filename)
assert(#bytes>(wide and 2097152 or 1048576) and #bytes<=3145728 and #bytes==r.bytes and r.rules==ruleCount)
assert(#assert(collection.history('aw_hero'))==1)
local entries=unzip(bytes)
assert(entries['aw_hero/info.txt']:find(wide and 'AW Classic ASCII 0.53+' or 'AW Classic ASCII 0.52+',1,true))
for _,name in ipairs{'aw-ascii.txt','tiles.png','info.txt','preview.png'} do
    local content=assert(entries['aw_hero/'..name])
    files[installed..name]=content
    save('mods/aw_hero/'..name,content)
end
save('aw-pack-aw_hero-01.zip',bytes)
inventory[1]={path='aw_hero',isdir=true}
local row=assert(catalog.scan().index.aw_hero)
assert(not row.error,row.error)
assert(retries==1 and row.spec.rule_count==ruleCount and #row.channels==1 and row.count==atlasSize)
assert(catalog.image(row)==png and module('workshop').inspect(row.origin,row.spec,row.dir).ready)
verifyChannel(row.channels[1].fn,row.channels[1].timeline)
assert(collection.upgrade('aw_hero','patch'))
print(('PASS %d-byte four-file ZIP, history, metadata, %s catalog, full re-import, upgrade'):format(
    #bytes,arg[2] and 'on-disk' or 'memory'))

