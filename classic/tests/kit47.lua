-- Local author, external client, stale drafts and interrupted writes.
-- Pass the core sha256.lua path as arg[1] in a standalone source bundle.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local core=arg[1] or dir..'/../../mod/anvilweave/scripts_modinstalled/internal/anvilweave/sha256.lua'
local mods={['media-files']={},hosts={},['host-time']={tick=function()return 0 end},
    ['host-items']={},['host-buildings']={},sha256={}}
local env=setmetatable(mods.sha256,{__index=_G})
local src=loadfile(core,'t',env)
if not src and not arg[1] then src=loadfile(dir..'/../qa/sha256.lua','t',env) end
assert(src,'pass the path to AnvilWeave sha256.lua as arg[1]')()
local files,inventory,fail={},{},nil
local root='T:/local/'
local config=root..'dfhack-config/'
local fs={}
function fs.exists(p) return files[p]~=nil end
function fs.listdir_recursive(p,level,recursive)
    assert(level==0 and not recursive)
    if p==root..'mods' then return inventory end
    assert(p==config:sub(1,-2))
    if fail=='list' then error('disk') end
    local list={}
    for k in pairs(files) do
        if k:sub(1,#config)==config then list[#list+1]={path=k:sub(#config+1)} end
    end
    return list
end
local env=setmetatable({
    dfhack={getDFPath=function()return root:sub(1,-2) end,filesystem=fs},
    io={open=function(p,mode)
        if mode=='rb' then
            if not files[p] then return end
            return {read=function(_,n)return files[p]:sub(1,n) end,close=function()return true end}
        end
        assert(mode=='wb' and not files[p] and p:sub(1,#config)==config)
        assert(p:sub(#config+1):match('^aw%-%a+%-[a-z_0-9%-]+%.%a+%.awtmp$'))
        return {write=function(_,s)files[p]=s;return true end,close=function()return fail~='write' end}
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
local c=mods['ascii-v1/collection']
local doc={format='aw-fort-project-1',layout={format='aw-fort-1',width=19,height=19,depth=2,
    anchor={site='abc1234567890def',x=99,y=9,z=10},buildings={{x=0,y=0,z=0,width=5,height=4,
    levels={{'#####','#ooo#','#ooo#','#####'}},uses={'Bedroom'},pins={'0000000000000001'}}}},
    base={theme='vault',id='aw_studio',color='#d34443',trim=true,flags=true},
    zones={{'0:0','frost'}},tiles={{'0:0:1x1:floor',('aQ+A'):rep(128)}}}
local function issue(fn,expected,...)
    local out,code=fn(...)
    assert(not out and code==expected,tostring(code)..' / '..expected)
end
local function unpack_zip(bytes)
    local pos=1
    local out={}
    while bytes:sub(pos,pos+3)=='PK\3\4' do
        local size,_,name=string.unpack('<I4I4I2',bytes,pos+18)
        local off=pos+30+name
        out[#out+1]=bytes:sub(off,off+size-1)
        pos=off+size
    end
    assert(#out==4)
    return out
end
local function crc32(s)
    local n=0xffffffff
    for i=1,#s do
        n=n~s:byte(i)
        for _=1,8 do n=(n>>1)~((n&1)==1 and 0xedb88320 or 0) end
    end
    return string.pack('<I4',n~0xffffffff)
end
local id='moon-x_4'
local first={id=id,title='蓝色',version='1.0.0',numeric='1',managed=true}
local old=assert(c.publish_zip(doc,first))
local oldzip=assert(files[root..old])
local next=assert(c.upgrade(id,'minor'))
next.title='Azure'
doc.tiles[2]={'0:0:2x1:floor',('bQ+A'):rep(128)}
local new=assert(c.publish_zip(doc,next))
local newzip=assert(files[root..new])
-- Hand the in-memory history to the separate UI interaction test.
if ...=='ui-fixture' then
    return env,mods,doc,next,files,root,old,oldzip,new,newzip
end
local report=assert(c.compare(id,1,2))
assert(report.from.title==first.title and report.to.version=='1.1.0' and report.latest)
assert(report.files[1].name=='aw-ascii.txt' and report.files[2].changed and report.files[3].changed)
assert(report.added==1 and report.modified==0 and report.removed==0)
assert(report.total==#newzip and report.bytes<#newzip)
issue(c.compare,'invalid_compare',id,2,1)
issue(c.compare,'invalid_compare',id,1,1)
issue(c.compare,'invalid_compare',id,1,3)
issue(c.compare,'invalid_id','..',1,2)
issue(c.rollback,'stale_update',{})
issue(c.export_delta,'stale_update',{})
assert(#c.delta_list(id)==0)
fail='write'
issue(c.export_delta,'write_failed',report)
fail=nil
issue(c.apply_delta,'missing_delta',id,report.delta)
local delta=c.export_delta(report)
assert(delta=='dfhack-config/aw-delta-moon-x_4-1-2.awdelta' and report.delta=='aw-delta-moon-x_4-1-2.awdelta')
local patch=assert(files[root..delta])
assert(#patch==report.bytes and patch:sub(-4)==crc32(patch:sub(1,-5)))
local tag,name,a,b=string.unpack('<c5s1I4I4',patch)
assert(tag=='AWDP\1' and name==id and a==1 and b==2)
assert(c.export_delta(report)==delta)
assert(c.delta_list(id)[1]==report.delta)
local copy='dfhack-config/aw-rebuilt-moon-x_4-1-2.zip'
assert(c.apply_delta(id,report.delta)==copy and files[root..copy]==newzip)
assert(c.apply_delta(id,report.delta)==copy)
files[root..copy]='private'
issue(c.apply_delta,'exists',id,report.delta)
assert(files[root..copy]=='private')
assert(#c.history(id)==2)
local author=files
-- The recipient starts with a single exact source ZIP.
files={[root..old]=oldzip,[root..delta]=patch,[config..'aw-delta-else-1-2.awdelta']='unrelated'}
assert(#c.delta_list(id)==1)
fail='list';issue(c.delta_list,'read_failed',id);fail=nil
issue(c.apply_delta,'invalid_id','../mods',report.delta)
issue(c.apply_delta,'invalid_delta',id,'../'..report.delta)
issue(c.apply_delta,'invalid_delta',id,'aw-delta-moon-x_4-01-2.awdelta')
issue(c.apply_delta,'invalid_delta',id,'aw-delta-moon-x_4-2-1.awdelta')
for _,bad in ipairs{patch:sub(1,-2),'',patch..'x',patch:sub(1,30)..'x'..patch:sub(32)} do
    files[root..delta]=bad
    issue(c.apply_delta,'invalid_delta',id,report.delta)
    assert(not files[root..new])
end
-- Repair just the outer transport CRC. Internal hashes and bounds still apply.
local function edit(pos,repl,expected)
    local body=patch:sub(1,pos-1)..repl..patch:sub(pos+#repl,-5)
    files[root..delta]=body..crc32(body)
    issue(c.apply_delta,expected or 'invalid_delta',id,report.delta)
    assert(not files[root..new])
end
local firstbyte=15+#id
edit(firstbyte,'!','delta_base')
edit(firstbyte+64,'!')
edit(firstbyte+128,string.pack('<I4',0xffffffff))
edit(firstbyte+132,string.pack('<I4',4097))
edit(firstbyte+136,string.pack('<I4',0xffffffff))
edit(firstbyte+140,string.pack('<I4',0))
files[root..delta]=patch
files[root..old]=nil
issue(c.apply_delta,'delta_base',id,report.delta)
local other=assert(c.publish_zip(doc,first))
issue(c.apply_delta,'delta_base',id,report.delta)
files[root..old]=oldzip
local fork=assert(c.upgrade(id,'minor'))
fork.title='Other'
assert(c.publish_zip(doc,fork)==new)
issue(c.apply_delta,'delta_conflict',id,report.delta)
files[root..new]=nil
assert(c.publish_zip(doc,{id=id,numeric=3,version='1.2.0'})==new)
issue(c.apply_delta,'stale_update',id,report.delta)
files[root..new]=nil
fail='write'
issue(c.apply_delta,'write_failed',id,report.delta)
assert(not files[root..new])
fail=nil
assert(c.apply_delta(id,report.delta)==new and files[root..new]==newzip)
files=author
fail='write'
issue(c.rollback,'write_failed',report)
fail=nil
local back=assert(c.rollback(report))
local latest=assert(c.history(id))[1]
assert(latest.filename==back and latest.numeric==3 and latest.version=='1.1.1' and latest.title=='蓝色')
assert(files[root..old]==oldzip and files[root..new]==newzip)
local orig,restored=unpack_zip(oldzip),unpack_zip(files[root..back])
assert(orig[2]==restored[2] and orig[4]==restored[4])
assert(orig[1]:gsub('\nversion = 1%.0%.0\n','\nversion = 1.1.1\n')==restored[1])
issue(c.rollback,'stale_update',report)
issue(c.export_delta,'stale_update',report)
local past=assert(c.compare(id,1,2))
assert(not past.latest)
issue(c.rollback,'stale_update',past)
local current=assert(c.compare(id,1,3))
assert(current.latest and not current.files[2].changed and not current.files[4].changed)
assert(current.files[1].changed and current.files[3].changed and current.bytes<1024)
local small=assert(c.export_delta(current))
assert(c.apply_delta(id,current.delta) and files[root..small])
assert(#c.delta_list(id)==2 and c.delta_list(id)[1]==current.delta)
assert(c.compare(id,2,3).removed==1)
print('PASS 47 diff, offline patch reconstruction, restore without overwrite, errors, changed / full bytes',
    report.bytes,report.total,current.bytes,'core SHA-256')

