-- Offline. Optional arg[1]: DFHack hack/lua/json/internal.lua.
-- Optional arg[2]: --zip-stdout emits one test ZIP in hex for external readers.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local prefix='internal/anvilweave/ascii-v1/'
local base='T:/test/dfhack-config/'
local folder=base..'aw-brushes'
local fs,files,modules,entries={},{},{},{}
local screen={}
local opened,decoded,handles=0,0,0
local function copy(t,null)
    if t==null then return nil end
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v,null) end
    return out
end
local json={}
if arg[1] then
    local impl=assert(loadfile(arg[1]))()
    function json.encode(v,opts) return impl:encode(v,nil,opts) end
    function json.decode(s) return impl:decode(s) end
else
    local data={}
    function json.encode(v,opts)
        data[#data+1]=copy(v,opts.null)
        return '{}'..#data
    end
    function json.decode(s) return copy(data[tonumber(s:sub(3))]) end
end
function fs.exists(p) return files[p]~=nil end
function fs.mkdir_recursive(p)
    assert(p==folder and not files[p])
    files[p]=true
    return true
end
function fs.listdir_recursive(path,depth,prefixed)
    assert(path==folder and depth==0 and prefixed==false)
    return entries
end
local fail
local env={dfhack={getDFPath=function() return 'T:/test' end,filesystem=fs},
    require=function(k) assert(k=='json');return json end,
    reqscript=function(k) return assert(modules[k],k) end,
    io={open=function(p,m)
        assert(p:sub(1,#base)==base)
        if m=='wb' then
            assert(p:match('/aw%-share%-%d%d%.zip%.awtmp$') and not files[p])
            return {write=function(_,s) files[p]=s;return true end,close=function()return not fail end}
        end
        assert(m=='rb')
        if p:sub(1,#folder)==folder then opened=opened+1 end
        if not files[p] then return end
        handles=handles+1
        return {read=function(_,n) assert(n==8388609);return files[p]:sub(1,n) end,
            close=function() handles=handles-1;return true end}
    end},os={
        remove=function(p) assert(files[p] and p:match('%.awtmp$'));files[p]=nil;return true end,
        rename=function(a,b) assert(files[a] and not files[b]);files[b],files[a]=files[a],nil;return true end}}
setmetatable(env,{__index=_G})
modules['anvilweave-ascii']={importStudioPNG=function(u,bytes)
    assert(u==screen and handles==0)
    decoded=decoded+1
    if bytes=='corrupt' then return nil,'invalid_png' end
    if bytes=='throw' then error('isolated decoder error') end
    return bytes:rep(384)
end}
for _,name in ipairs{'brush-atlas','brush','rebind','shelf','collection'} do
    local mod=setmetatable({},{__index=env})
    modules[prefix..name]=mod
    assert(loadfile(dir..'/../'..name..'.lua','t',mod))()
end
local shelf,collection=modules[prefix..'shelf'],modules[prefix..'collection']
local result,err=shelf.page(screen)
assert(not err and result.page==1 and result.pages==1 and result.total==0 and files[folder])
local function add(name,bytes,isdir)
    entries[#entries+1]={path=name,isdir=isdir}
    files[folder..'/'..name]=bytes
end
for _,name in ipairs{'../other.png','dir/x.png','a\\x.png','a.png:stream.png','COM1.png','NUL.thumb.png',
        'private.txt','bad\0.png','bad\255.png','file\226\128\174.png','.hidden.png','quote".png'} do
    add(name,'x')
end
add('nested.png','x',true)
for i=12,1,-1 do add(('item-%02d.PNG'):format(i),string.char(i)) end
add('x1.png','corrupt')
add('x2.png','throw')
add('x3.png',('X'):rep(8388609))
add('x4.png',nil)
add('水晶 花纹.png','r')
result,err=shelf.page(screen,-10)
assert(not err and result.page==1 and result.pages==2 and result.total==17 and #result.items==12)
assert(opened==12 and decoded==12 and handles==0)
for i,v in ipairs(result.items) do
    assert(v.name==('item-%02d.PNG'):format(i) and v.raw==string.char(i):rep(384) and not v.error)
end
local page=shelf.page(screen,4)
assert(page.page==2 and #page.items==5 and opened==17 and decoded==15 and handles==0)
assert(page.items[1].error=='invalid_png' and page.items[2].error=='read_failed')
assert(page.items[3].error=='png_limit' and page.items[4].error=='read_failed')
assert(page.items[5].name=='水晶 花纹.png' and page.items[5].raw==('r'):rep(384))
files[folder..'/水晶 花纹.png']='s'
assert(shelf.page(screen,2).items[5].raw==('s'):rep(384))
entries=nil
result,err=shelf.page(screen,1)
assert(result.total==0 and err=='read_failed')
local function project(site)
    return {format='aw-fort-project-1',base={theme='vault',id='private_draft',color='#d34443',trim=true,flags=true},
        layout={format='aw-fort-1',width=32,height=18,depth=4,anchor={site=site,x=6,y=3,z=1},
            buildings={{x=5,y=4,z=0,width=5,height=3,pins={'eeeee01234567890'},uses={'Bedroom'},
                levels={{'#####','#ooo#','##+##'}}}}},
        zones={},tiles={},stamp=('s'):rep(512)}
end
local src=project('f001100220033004')
local function expect(why,path,code)assert(not path and code==why,tostring(code)..'/'..why) end
expect('empty_template',collection.share(src))
expect('invalid_project',collection.share({}))
src.zones={{'0:0','grove'}}
files[base..'aw-share-01.zip']='other'
files[base..'aw-share-02.zip.awbak']='unrelated'
files[base..'aw-share-03.zip.awtmp']='partial'
local path=assert(collection.share(src))
assert(path=='dfhack-config/aw-share-04.zip')
local rgba=('\13\82\230\128'):rep(96)
local art=modules[prefix..'brush'].encode(rgba)
src.tiles={{'0:0:1x1:floor',art},{'0:0:2x1:floor',art}}
local zip=assert(collection.share(src))
assert(zip=='dfhack-config/aw-share-05.zip')
local blob=files['T:/test/'..zip]
for _,secret in ipairs{'T:/test',src.base.id,src.stamp,src.layout.anchor.site,src.layout.buildings[1].pins[1],
        '"layout"','"anchor"','"pins"','"group"','"layers"','"stamp"'} do assert(not blob:find(secret,1,true)) end
local parts,off={},1
for i=1,3 do
    assert(blob:sub(off,off+3)=='PK\3\4')
    local n=string.unpack('<I4',blob,off+18)
    local l=string.unpack('<I2',blob,off+26)
    local name=blob:sub(off+30,off+29+l)
    off=off+30+l
    parts[name]=blob:sub(off,off+n-1)
    off=off+n
end
assert(blob:sub(off,off+3)=='PK\1\2' and string.unpack('<I2',blob,#blob-11)==3)
assert(parts['preview.png']:sub(1,8)=='\137PNG\r\n\26\n')
local w,h=string.unpack('>I4I4',parts['preview.png'],17)
assert(w==96 and h==48)
assert(parts['README.txt']:find('aw%-art edit zh'))
assert(not files[base..'aw-template-01.json'])
files[base..'aw-template-08.json']=assert(parts['aw-template-01.json'])
local dest=project('f011100220033004')
local out,reason,stats=collection.apply(dest,8)
assert(out,reason)
assert(stats.zones==1 and stats.tiles==2 and out.tiles[1][2]==art and out.zones[1][2]=='grove')
assert(files[base..'aw-share-01.zip']=='other' and files[base..'aw-share-02.zip.awbak']=='unrelated'
    and files[base..'aw-share-03.zip.awtmp']=='partial' and handles==0)
fail=true
expect('write_failed',collection.share(src))
assert(not files[base..'aw-share-06.zip.awtmp'])
for i=6,99 do files[base..('aw-share-%02d.zip'):format(i)]='mine' end
expect('share_full',collection.share(src))
if arg[2]=='--zip-stdout' then
    io.write((blob:gsub('.',function(v)return ('%02x'):format(v:byte())end)))
else
    print('PASS shelf43 page isolation, Unicode, bounds, fault isolation, share ZIP privacy, collisions, slot replay')
end
