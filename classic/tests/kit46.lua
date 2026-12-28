-- Pure Lua. Simulate an isolated catalog, corrupted drafts and disk errors.
-- The real renderer, Workshop and real files are not needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local mods={['media-files']={},hosts={},['host-time']={tick=function()return 0 end},
    ['host-items']={},['host-buildings']={}}
local files,fail,inventory={},nil,{}
local base='T:/private'
local fs={}
function fs.mkdir(path)
    assert(path==base..'/dfhack-config/aw-brushes' and not files[path])
    if fail~='mkdir' then files[path]=true end
end
function fs.exists(path) return files[path]~=nil end
function fs.listdir_recursive(path,level,recursive)
    assert(path==base..'/mods' and level==0 and not recursive)
    if fail=='inventory' then error('missing mount') end
    return inventory
end
local function read(origin,name)
    local path=origin:match('^@(.+)/aw%-ascii%.txt$')
    assert(path)
    local raw=files[path..'/'..name]
    if not raw then return nil,'missing' end
    return raw
end
mods['media-files'].read_file=read
local env=setmetatable({
    dfhack={getDFPath=function()return base end,filesystem=fs},
    io={open=function(path,mode)
        if mode=='rb' then
            if not files[path] then return end
            return {read=function(_,n)return files[path]:sub(1,n) end,
                seek=function()return #files[path] end,close=function()return true end}
        end
        assert(mode=='wb' and (path:match('^T:/private/dfhack%-config/aw%-pack%-[a-z%d_%-]+%.zip%.awtmp$')
            or path:match('^T:/private/dfhack%-config/aw%-brushes/aw_tile_%d%d_%dx%d%.png%.awtmp$')))
        assert(not files[path])
        return {write=function(_,s)files[path]=s;return true end,
            close=function()return fail~='write' end}
    end},
    os={remove=function(p)assert(files[p]);files[p]=nil;return true end,
        rename=function(a,b)
            assert(files[a] and not files[b])
            files[b],files[a]=files[a],nil
            return true
        end},
    require=function(k)
        if k=='json' then return {} end
        assert(k=='script-manager')
        return {get_mod_paths=function()return {} end}
    end,
    reqscript=function(k)return assert(mods[k:match('^internal/anvilweave/(.*)')],k) end
},{__index=_G})
for _,f in ipairs{'brush-atlas','brush','ward','keep','manifest','mapping','markers','patterns',
        'catalog','rebind','workshop','collection'} do
    local m=setmetatable({},{__index=env})
    assert(loadfile(dir..'/../'..f..'.lua','t',m))()
    mods['ascii-v1/'..f]=m
end
local collection=mods['ascii-v1/collection']
local doc={format='aw-fort-project-1',layout={format='aw-fort-1',width=19,height=19,depth=2,
    anchor={site='abc1234567890def',x=99,y=9,z=10},buildings={{x=0,y=0,z=0,width=5,height=4,
    levels={{'#####','#ooo#','#ooo#','#####'}},uses={'Bedroom'},pins={'0000000000000001'}}}},
    base={theme='vault',id='aw_studio',color='#d34443',trim=true,flags=true},
    zones={{'0:0','frost'}},tiles={{'0:0:1x1:floor',('aQ+A'):rep(128)}}}
local function reject(opts,err)
    local report=collection.preflight(doc,opts)
    assert(not report.ready and report.issue==err,tostring(report.issue)..' / '..err)
end
local brush=mods['ascii-v1/brush']
local function unpack_zip(filename)
    local bytes=assert(files[base..'/'..filename])
    local offset,data=1,{}
    while bytes:sub(offset,offset+3)=='PK\3\4' do
        local n,raw,len=string.unpack('<I4I4I2',bytes,offset+18)
        local key=bytes:sub(offset+30,offset+29+len):match('^moon/(.+)$')
        assert(n==raw and key and not data[key])
        local start=offset+30+len
        data[key]=bytes:sub(start,start+n-1)
        offset=start+n
    end
    return data
end
-- Independent readback of the stored deflate blocks in a studio PNG.
local function verify_png(png,pixels)
    local i=assert(png:find('IDAT',1,true))+6
    local raw={}
    while true do
        local done,n,complement=string.unpack('<BI2I2',png,i)
        assert(done<=1 and n+complement==65535)
        raw[#raw+1]=png:sub(i+5,i+4+n)
        i=i+5+n
        if done==1 then break end
    end
    local actual=table.concat(raw)
    assert(#actual==288*(288*4+1))
    for y=0,287 do
        local row=y*(288*4+1)+1
        assert(actual:byte(row)==0)
        for x=0,287 do
            local a,b=row+1+x*4,((y//3)*96+x//3)*4+1
            assert(actual:sub(a,a+3)==pixels:sub(b,b+3))
        end
    end
end
local function issue(fn,code,...)
    local result,reason=fn(...)
    assert(not result and reason==code,tostring(reason)..' expected '..code)
end
for _,bad in ipairs{{zoom=7},{zoom=0},{zoom=1.5},{stamp=4},{stamp='abc'},{theme='bad'},{frame=1},{center=1},false} do
    issue(collection.cover_preview,'invalid_cover',doc,{cover=bad})
    reject({cover=bad},'invalid_cover')
end
local first=assert(collection.cover_preview(doc))
assert(#first==96*96*4 and first==collection.cover_preview(doc,{cover={theme='frost',frame=true,zoom=1}}))
local stamp=('\253\0\32\255'):rep(95)..'\11\222\23\255'
local opts={managed=true,title='月之神社 · Jade',id='moon',version='9.9.9',numeric='21',
    cover={theme='grove',zoom=3,frame=false,stamp=stamp},file_id='12345'}
local raw=assert(collection.cover_preview(doc,opts))
local emblem=assert(collection.cover_preview(doc,{cover={stamp=stamp,center=true,zoom=5}}))
local function pixel(x,y) return emblem:sub((y*96+x)*4+1,(y*96+x)*4+4) end
assert(pixel(28,18)==stamp:sub(1,4) and pixel(67,77)==stamp:sub(-4))
assert(pixel(27,18)~=stamp:sub(1,4) and pixel(68,77)~=stamp:sub(-4))
assert(raw:sub(1,4)==stamp:sub(1,4) and raw:sub((96*33+21)*4+1,(96*33+21)*4+4)==stamp:sub(-4))
assert(raw~=first)
assert(#collection.history('moon')==0)
issue(collection.upgrade,'no_history','moon')
issue(collection.history,'invalid_id','../../mods')
local first_name,report=collection.publish_zip(doc,opts)
assert(first_name and report.ready and not report.file_id)
local file=base..'/'..first_name
local bytes=files[file]
local root=unpack_zip(first_name)
verify_png(root['preview.png'],raw)
assert(not root['info.txt']:find('STEAM_FILE_ID'))
reject(opts,'update_required')
local h=assert(collection.history('moon'))
assert(#h==1 and h[1].title==opts.title and h[1].numeric==21 and h[1].filename==first_name)
local patch=assert(collection.upgrade('moon'))
assert(patch.title==opts.title and patch.id==opts.id and patch.numeric=='22' and patch.version=='9.9.10')
assert(collection.upgrade('moon','major').version=='10.0.0')
assert(collection.upgrade('moon','minor').version=='9.10.0')
issue(collection.upgrade,'invalid_version','moon','variant')
patch.numeric='21';reject(patch,'version_not_newer')
patch.numeric='22';patch.version='9.9.9';reject(patch,'version_not_newer')
patch.version='9.9.10'
patch.id='other';reject(patch,'stale_update');patch.id='moon'
reject({id='moon',update={id='moon',version='9.9.9'}},'stale_update')
for _,corrupt in ipairs{bytes..'extra',bytes:sub(1,-5),bytes:sub(1,33)..'X'..bytes:sub(35),
                       bytes:sub(1,1234)..'\1'..bytes:sub(1236)} do
    files[file]=corrupt
    issue(collection.history,'invalid_history','moon')
    reject(patch,'invalid_history')
end
files[file]=bytes
local second=assert(collection.publish_zip(doc,patch))
assert(first_name~=second and files[file]==bytes)
local rows=assert(collection.history('moon'))
assert(#rows==2 and rows[1].version=='9.9.10' and rows[2].version=='9.9.9')
reject(patch,'stale_update')
local major=assert(collection.upgrade('moon','major'))
local selected=base..'/mods/moon/'
for name,data in pairs(root) do files[selected..name]=data end
inventory[1]={isdir=true,path='moon'}
reject(major,'stale_update')
local link='18446744073709551615'
files[selected..'info.txt']=root['info.txt']..'[STEAM_FILE_ID:'..link..']\n'
local linked=assert(collection.upgrade('moon','major'))
assert(linked.update.file_id==link)
assert(collection.preflight(doc,linked).file_id==link)
files[selected..'info.txt']=root['info.txt']..'[STEAM_FILE_ID:23]\n'
reject(linked,'stale_update')
files[selected..'info.txt']=root['info.txt']..'[STEAM_FILE_ID:'..link..']\n'
files[selected..'preview.png']=unpack_zip(second)['preview.png']
reject(linked,'duplicate_id')
files[selected..'preview.png']=root['preview.png']
local third=assert(collection.publish_zip(doc,linked))
assert(unpack_zip(third)['info.txt']:find('[STEAM_FILE_ID:'..link..']',1,true))
assert(collection.history('moon')[1].file_id==link)
inventory[1]=nil
issue(collection.upgrade,'stale_update','moon')
-- Legacy exports stay byte-reproducible. Conflicting forks cannot be updated.
assert(collection.publish_zip(doc,{id='copy'}))
assert(collection.publish_zip(doc,{id='copy'}))
assert(#collection.history('copy')==2)
assert(collection.publish_zip(doc,{id='copy',title='Fork'}))
issue(collection.history,'history_conflict','copy')
assert(collection.publish_zip(doc,{id='last',numeric=2147483647}))
issue(collection.upgrade,'version_limit','last')
assert(collection.publish_zip(doc,{id='big',version='1.999999999999999999999999999.2'}))
assert(collection.upgrade('big','minor').version=='1.1000000000000000000000000000.0')
local function sheet(w,h)
    local rows={}
    for i=1,h*12 do rows[i]='\0'..('\1\2\3\255'):rep(w*8) end
    return brush.png(rows,w*8)
end
local art=sheet(1,1)
issue(collection.save_brush,'invalid_png',art,'..')
issue(collection.save_brush,'invalid_png',art,'2x2')
issue(collection.save_brush,'invalid_png',art:sub(1,-2),'1x1')
fail='mkdir'
issue(collection.save_brush,'write_failed',art,'1x1')
fail=nil
fs.mkdir_recursive,fs.mkdir=fs.mkdir,nil
issue(collection.save_brush,'write_failed',art,'1x1')
files[base..'/dfhack-config']=true
for _,dim in ipairs{'1x1','2x2','3x3','4x4','8x6'} do
    local data=sheet(tonumber(dim:sub(1,1)),tonumber(dim:sub(3)))
    local path=assert(collection.save_brush(data,dim))
    assert(path=='dfhack-config/aw-brushes/aw_tile_01_'..dim..'.png' and files[base..'/'..path]==data)
    assert(collection.save_brush(data,dim)==path:gsub('01','02'))
end
print('PASS cover editor, 82,944 exact RGBA blocks, 5 shelf grids, local updates, conflicts, stale selections, verified bindings')
