-- Standalone. All project, journal and temporary file writes go to tables.
-- Optional arg[1] points to DFHack's json/internal.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local json=arg[1] and assert(loadfile(arg[1]))()
local snapshots={}
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function encode(t)
    if json then return json:encode(t) end
    local token=('{"snapshot":%d}'):format(#snapshots+1)
    snapshots[#snapshots+1]=token
    snapshots[token]=copy(t)
    return token
end
local function decode(s)
    if json then return json:decode(s) end
    return copy(assert(snapshots[s]))
end
local files,fault,modules={},{},{}
local function exists(name) return files[name]~=nil end
local function open(name,mode)
    if fault.open==name then return nil end
    if mode=='rb' then
        local bytes=files[name]
        if not bytes then return nil end
        return {read=function(_,n) return bytes:sub(1,n) end,
            seek=function(_,op,n) if op=='set' then assert(n==0);return 0 end;assert(op=='end');return #bytes end,close=function()return true end}
    end
    assert(mode=='wb' and name:match('%.awtmp$') and not exists(name),name)
    return {
        write=function(_,bytes)
            if name==fault.write then files[name]='';return nil end
            files[name]=fault.truncate==name and bytes:sub(1,-2) or bytes
            return true
        end,
        close=function()
            if name==fault.race then files[name:sub(1,-7)]=fault.value end
            return name~=fault.close
        end,
    }
end
local function rename(a,b)
    assert(exists(a) and not exists(b),a..' -> '..b)
    if fault.rename==a then return nil end
    files[a],files[b]=nil,files[a]
    return true
end
local function remove(path)
    assert(exists(path) and (path:match('%.awtmp$') or path:match('%.awprev$')),path)
    files[path]=nil
    return true
end
local function module(p)
    local name=p:match('[^/]+$')
    if modules[name] then return modules[name] end
    local env=setmetatable({io={open=open},os={rename=rename,remove=remove},
        dfhack={filesystem={exists=exists}},reqscript=module,require=function(n)
            assert(n=='json');return {encode=encode,decode=decode}
        end},{__index=_G})
    modules[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local journal,geo,layers,b=module('revisions'),module('rebind'),module('layers'),module('brush')
local site,other='1234567890abcdef','fede1234567890ab'
local path='test/aw-studio-'..site..'.json'
local bak,tmp=path..'.bak',path..'.awtmp'
local function slot(i) return path..'.awb'..i end
local function layout(x,who)
    local w=36-x
    local wall=('#'):rep(w)
    local rows={wall}
    for y=2,7 do rows[y]='#'..('o'):rep(w-2)..'#' end
    rows[8]=wall
    return {format='aw-fort-1',width=w,height=8,depth=1,
        buildings={{x=0,y=0,z=0,width=w,height=8,levels={rows}}},
        anchor={site=who or site,x=x,y=32,z=4}}
end
local key='0:0:2x2:floor'
local function doc(n,who)
    local d={format='aw-fort-project-1',layout=layout(20,who),zones={{'0:0','frost'}},tiles={},
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
    local stack=layers.open(d)
    d.stamp=b.encode(string.char(n,110,33,255):rep(96))
    stack[1].tiles[key]=d.stamp
    stack[2].tiles[key]=b.encode(string.char(180,n,37,198):rep(96))
    stack[2].mask[key]=string.char(200):rep(96)
    stack[2].name,stack[2].opacity,stack[2].transition='Moss',80,'height'
    stack[3].tiles[key]=b.encode(string.char(n,n,n,255):rep(96))
    stack[3].visible,stack[3].locked=false,true
    assert(layers.write({layers=stack},d))
    assert(geo.validated_project(d))
    return d
end
local function issue(fn,expected,...)
    local ok,err=fn(...)
    assert(not ok and err==expected,tostring(err):sub(1,70)..' / '..expected)
end
local function reject(fn,...)
    local ok,err=fn(...)
    assert(not ok and (err=='invalid_project' or err=='invalid_backup' or err=='backup_changed'
        or err=='different_site' or err=='foreign_file'),tostring(err):sub(1,70))
end
local current=layout(20)
local versions={}
for i=1,12 do versions[i]=encode(doc(i)) end
local first,second,third=table.unpack(versions,1,3)
local foreign=encode(doc(14,other))
local function recovered(row,expect)
    local d,raw=journal.open(path,row,current)
    assert(d and raw==expect and geo.validated_project(d),'restored document mismatch')
    local original=decode(expect)
    assert(d.stamp==original.stamp and d.tiles[1][2]==original.tiles[1][2])
    assert(d.stack[2].name=='Moss' and d.stack[2].transition=='height')
    assert(d.stack[2].mask[1][2]==original.stack[2].mask[1][2])
    assert(d.stack[3].locked and not d.stack[3].visible)
    assert(d.stack[3].tiles[1][2]==original.stack[3].tiles[1][2])
end

-- Saving checkpoints an old project. It never saves a draft as primary.
assert(#journal.list(path)==0)
assert(journal.save(path,nil,first))
assert(journal.save(path,first,first) and #journal.list(path)==0)
assert(journal.save(path,first,second))
local rows=journal.list(path)
assert(#rows==2 and rows[1].kind=='save' and rows[2].kind=='legacy')
assert(rows[1].seq==1 and rows[1].layers==3 and rows[1].tiles==1)
recovered(rows[1],first)
recovered(rows[2],first)
assert(journal.record(path,third,'manual'))
assert(journal.record(path,third,'manual'))
assert(#journal.list(path)==3)
local target=journal.list(path)[1]
assert(target.kind=='manual' and target.seq==2)
local expanded=assert(journal.open(path,target,layout(19)))
assert(expanded.tiles[1][1]=='0:0:3x2:floor' and geo.validated_project(expanded))
issue(journal.open,'backup_mismatch',path,target,layout(22))
reject(journal.open,path,target,layout(20,other))
assert(journal.record(path,versions[4],'restore'))
assert(journal.list(path)[1].kind=='restore')
recovered(target,third)
assert(files[path]==second and files[bak]==first)
-- Six checkpoints rotate separately from the two drafts.
local stale=rows[1]
for i=2,11 do assert(journal.save(path,versions[i],versions[i+1])) end
rows=journal.list(path)
assert(#rows==7 and rows[7].kind=='legacy' and files[path]==versions[12])
for i=1,6 do
    assert(rows[i].kind=='save')
    recovered(rows[i],versions[12-i])
end
reject(journal.open,path,stale,current)
for i=1,6 do assert(journal.record(path,versions[i],'draft')) end
local all=journal.list(path)
assert(#all==9 and all[1].kind=='draft' and all[2].kind=='draft')
for i=1,2 do recovered(all[i],versions[7-i]) end
for i=1,7 do assert(rows[i].seq==all[i+2].seq) end
assert(journal.record(path,versions[6],'draft') and journal.list(path)[1].seq==all[1].seq)
assert(files[path]==versions[12] and files[bak]==versions[11])
local draft=slot(all[1].slot)
local untouched=files[draft]
files[draft]=untouched:sub(1,-2)..'!'
reject(journal.open,path,all[1],current)
assert(files[draft]~=untouched)
files[draft]=untouched:sub(1,-8)
local broken
for _,row in ipairs(journal.list(path)) do if row.slot==all[1].slot then broken=row end end
assert(broken and broken.broken)
reject(journal.open,path,broken,current)
issue(journal.record,'backup_full',path,third,'draft')
assert(files[draft]==untouched:sub(1,-8))
files[draft]=untouched
local otherpath='test/aw-studio-'..other..'.json'
files[otherpath..'.awb1']=files[slot(1)]
local bad=journal.list(otherpath)[1]
assert(bad.broken)
reject(journal.open,otherpath,bad,layout(20,other))
reject(journal.record,path,foreign,'manual')
issue(journal.record,'project_too_large',path,('x'):rep(33554433),'manual')

-- Torn writes, competing editors, and protected recovery copies.
files={[path]=first}
issue(journal.save,'project_changed',path,second,third)
assert(files[path]==first and #journal.list(path)==0)
for _,field in ipairs{'open','write','close','truncate'} do
    files={[path]=first}
    fault={[field]=slot(1)..'.awtmp'}
    issue(journal.save,'write_failed',path,first,second)
    assert(files[path]==first and #journal.list(path)==0)
end
for _,field in ipairs{'write','close','truncate','rename'} do
    files={[path]=first}
    fault={[field]=tmp}
    issue(journal.save,field=='rename' and 'save_failed' or 'write_failed',path,first,second)
    assert(files[path]==first and files[bak]==first and not files[tmp] and not files[path..'.awprev'])
    recovered(journal.list(path)[1],first)
end
files={[path]=first}
fault={rename=path}
issue(journal.save,'backup_failed',path,first,second)
assert(files[path]==first and not files[tmp])
fault={race=tmp,value=third}
issue(journal.save,'project_changed',path,first,second)
assert(files[path]==third and not files[tmp])
fault={}
files={[path]=first,[tmp]='unfinished'}
issue(journal.save,'backup_interrupted',path,first,second)
assert(files[path]==first and files[tmp]=='unfinished')
files={[path]=first,[bak]=foreign}
reject(journal.save,path,first,second)
assert(files[path]==first and files[bak]==foreign)
files={[path]='unreadable'}
assert(journal.save(path,'unreadable',first,true))
assert(files[path]==first and files[path..'.damaged']=='unreadable')
files[path]='broken again'
issue(journal.save,'backup_interrupted',path,files[path],third,true)
assert(files[path]=='broken again' and files[path..'.damaged']=='unreadable')
print('PASS backups48 hidden layers, migration, separate 6+2 rotation, stale selection, collisions, interrupted writes and recovery')

-- Invalid or foreign input must never replace the last readable revision.
files={[path]=first,[bak]=second}
local legacy=journal.list(path)[1]
files[bak]=third
reject(journal.open,path,legacy,current)
reject(journal.record,path,first,'bad')
local wrong=doc(9)
wrong.stack=42
local malformed=encode(wrong)
reject(journal.record,path,malformed,'manual')
reject(journal.save,path,first,malformed)
reject(journal.save,path,first,foreign)
reject(journal.save,path,first,'corrupt')
assert(files[path]==first and files[bak]==third)
print('PASS backups48 selected .bak and record/save project validation')

-- Flat and fixed-three-layer projects from old editors remain usable.
local flat=doc(10)
flat.stack=nil
local fixed=copy(flat)
fixed.layers={{visible=true,opacity=100,tiles=flat.tiles},
    {visible=true,opacity=80,tiles={}},
    {visible=false,opacity=100,tiles={{key,flat.stamp}}}}
local flatBytes,fixedBytes=encode(flat),encode(fixed)
files={[path]=flatBytes}
assert(journal.save(path,flatBytes,fixedBytes))
assert(journal.save(path,fixedBytes,first))
local old=journal.list(path)
local older=assert(journal.open(path,old[2],current))
local newer=assert(journal.open(path,old[1],current))
assert(not older.layers and not older.stack and older.tiles[1][2]==flat.tiles[1][2])
assert(not newer.stack and not newer.layers[3].visible and newer.layers[3].tiles[1][2]==flat.stamp)
assert(files[path]==first)
print('PASS backups48 legacy flat and three-layer recovery')

-- Envelope-valid JSON with broken geometry, layer or stale merged pixels.
for _,change in ipairs{
    function(d)d.stack[1].tiles[1][2]='BAD' end,
    function(d)d.tiles[1][2]=d.stamp end,
    function(d)d.zones[1][2]='BAD' end,
    function(d)d.layout.anchor.x='BAD' end,
    function(d)d.base=nil end,
} do
    local broken=doc(9)
    change(broken)
    local raw=encode(broken)
    assert(not geo.validated_project(broken))
    files={[path]=first}
    issue(journal.record,'invalid_project',path,raw,'manual')
    issue(journal.save,'invalid_project',path,first,raw)
    assert(files[path]==first and #journal.list(path)==0)
end
issue(journal.save,'project_too_large',path,first,('x'):rep(33554433))
print('PASS backups48 nested validation and size cap')

-- Recovery of a previously interrupted Ctrl-S is explicit. Original
-- temporary files are preserved and an occupied spare is never reused.
files={[tmp]=second,[path..'.awprev']=first,[bak]=first}
fault={}
local incoming,prior=journal.interrupted(path,current)
assert(incoming and incoming.stamp==decode(second).stamp and prior.stamp==decode(first).stamp)
assert(journal.save(path,nil,second,false,nil,true))
assert(not journal.interrupted(path,current))
assert(files[path]==second and files[tmp]==second and files[path..'.awprev']==first)
assert(journal.save(path,second,third,false,nil,true))
assert(files[path]==third and files[tmp]==second and files[path..'.awprev']==first)
files={[tmp]=foreign}
assert(not journal.interrupted(path,current))
files={[tmp]=first}
assert(journal.interrupted(path,current))
files[path..'.retry.awtmp']='busy'
issue(journal.save,'backup_interrupted',path,nil,first,false,nil,true)
files={[tmp]=third,[path..'.awprev']=second,[bak]=first}
assert(not journal.interrupted(path,current))
files={[tmp]='damaged'}
assert(not journal.interrupted(path,current))
print('PASS first save, interrupted rename, separate retry, stale backup, occupied spare and wrong site')
