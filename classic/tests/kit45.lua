-- Pure Lua. Simulate an isolated catalog, corrupted drafts and disk errors.
-- The real renderer, Workshop and real files are not needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local mods={['media-files']={},hosts={},['host-time']={tick=function()return 0 end},
    ['host-items']={},['host-buildings']={}}
local root='internal/anvilweave/ascii-v1/'
local files,fail,inventory={},nil,{}
local base='T:/private'
local fs={}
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
        assert(mode=='wb' and path:match('^T:/private/dfhack%-config/aw%-pack%-[a-z%d_%-]+%.zip%.awtmp$'))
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
for _,id in ipairs{'CON','con','lpt1','com1','../demo','/tmp','foo.txt','_bad',string.rep('a',49),
                  'aw_studio','anvilweave','',4,false} do reject({id=id},'invalid_id') end
for _,name in ipairs{'bad\nid = hijack','bad[ID:other]','leading ','','\255','\t',false,
                  string.rep('x',65),'a\226\128\174'} do reject({title=name},'invalid_name') end
for _,v in ipairs{'x','2','01.1.1','1.2.3\n[]'} do reject({version=v},'invalid_version') end
for _,n in ipairs{0,1.2,2147483648,'0','3e2',false} do reject({numeric=n},'invalid_numeric_version') end
local original=doc.tiles
doc.tiles,doc.zones={},{}
reject(nil,'empty_template')
doc.tiles=original
local room=doc.layout.buildings[1]
room.pins=nil
reject(nil,'missing_pin')
room.pins={'0000000000000001'}
fail='inventory'
reject(nil,'inventory_unavailable')
fail=nil
local invalid=collection.preflight({})
assert(not invalid.ready and invalid.issue=='invalid_project')
local report=collection.preflight(doc)
assert(report.ready,report.issue)
assert(report.rules==37 and report.tiles==1 and report.zones==0 and report.bytes<1048576)
assert(report.id=='my_decor' and report.title=='My Decor' and report.version=='1.0.0' and report.numeric==1)
assert(report.width==report.height and report.width>=256)
assert(not next(files))
local stub=base..'/'..report.filename
files[stub]='private'
fail='write'
local file,reason=collection.publish_zip(doc)
assert(not file and not reason.ready and reason.issue=='write_failed' and files[stub]=='private')
fail=nil
files[stub:gsub('01.zip','02.zip')..'.awtmp']='unfinished'
local path,r=collection.publish_zip(doc)
assert(path=='dfhack-config/aw-pack-my_decor-03.zip' and r.ready and r.filename==path and files[stub]=='private')
local blob=files[base..'/'..path]
assert(#blob==report.bytes and not blob:find(doc.layout.anchor.site,1,true))
assert(blob==files[base..'/'..collection.publish_zip(doc)])
local custom={title='蓝墙 100% · Ice',id='moon-keep',version='1.23.4',numeric='324'}
doc.zones={{'0:0','frost'}}
local pack,info=collection.publish_zip(doc,custom)
assert(info.ready and info.rules==74 and info.numeric==324 and info.zones==1)
local archive=files[base..'/'..pack]
local n,count=1,0
while archive:sub(n,n+3)=='PK\3\4' do
    local size,raw,len=string.unpack('<I4I4I2',archive,n+18)
    local key=archive:sub(n+30,n+29+len)
    assert(raw==size and key:match('^moon%-keep/') and not key:find('..',1,true))
    local dest=base..'/mods/'..key
    assert(not files[dest])
    files[dest]=archive:sub(n+30+len,n+29+len+size)
    n,count=n+30+len+size,count+1
end
assert(count==4 and archive:sub(n,n+3)=='PK\1\2')
local catalog=mods['ascii-v1/catalog']
inventory[1]={isdir=true,path=custom.id}
local row=catalog.scan().index[custom.id]
assert(row and not row.error and row.spec.name==custom.title and row.spec.version=='1.23.4')
local workshop=mods['ascii-v1/workshop']
local result=workshop.inspect(row.origin,row.spec,row.dir)
assert(result.ready and result.numeric==324 and result.file_id==nil)
local meta=read(row.origin,'info.txt')
assert(not meta:find('STEAM_FILE_ID') and not meta:find('T:/'))
local cover=read(row.origin,'preview.png')
assert(workshop.inspect_bytes(row.spec,meta,cover:sub(1,-4)).issue=='invalid_preview')
assert(workshop.inspect_bytes(row.spec,meta..'[ID:duplicate]',cover).issue=='duplicate_field')
reject(custom,'duplicate_id')
for i=1,99 do files[base..('/dfhack-config/aw-pack-my_decor-%02d.zip'):format(i)]='taken' end
reject(nil,'share_full')
if arg[1]=='--zip-stdout' then
    io.write((archive:gsub('.',function(v)return ('%02x'):format(v:byte())end)))
else
    print('PASS kit45 dry run, metadata, version, name safety, no overwrite, deterministic ZIP, re-import, preview and ID conflicts')
end
