-- No DF process and no real file writes. Pass a path to DFHack's
-- hack/lua/json/internal.lua to include its wire-format JSON codec.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function copy(t,null)
    if t==null then return nil end
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v,null) end
    return out
end
local json={}
if arg[1] then
    local internal=assert(loadfile(arg[1]))()
    function json.encode(t,o) return internal:encode(t,nil,o) end
    function json.decode(raw) return internal:decode(raw) end
else
    -- Plain Lua has no JSON module. Test the decoded schema independently.
    local data={}
    function json.encode(t,o)
        data[#data+1]=copy(t,o and o.null)
        return '{}'..#data
    end
    function json.decode(raw) return copy(assert(data[tonumber(raw:sub(3))])) end
end
local prefix='internal/anvilweave/ascii-v1/'
local files,modules={},{}
local fail
local function present(p) return files[p]~=nil end
local env={dfhack={getDFPath=function()return 'T:/private'end,filesystem={exists=present}},
    io={open=function(p,m)
        assert(p:match('^T:/private/dfhack%-config/aw[%-_]'))
        if m=='rb' then
            if not files[p] then return end
            return {read=function(_,n)return files[p]:sub(1,n) end,close=function()return true end}
        end
        assert(m=='wb' and p:match('%.awtmp$') and not files[p])
        return {write=function(_,s)files[p]=s;return true end,close=function()return fail~='write' end}
    end},os={
        rename=function(from,to)
            if fail=='rename' and from:match('%.awtmp$') then return nil end
            assert(not files[to] and files[from])
            files[to],files[from]=files[from],nil
            return true
        end,
        remove=function(p)
            if fail=='remove' then return nil end
            assert(files[p]);files[p]=nil
            return true
        end},
    require=function(name)assert(name=='json');return json end,
    reqscript=function(name)return assert(modules[name],name)end}
setmetatable(env,{__index=_G})
for _,name in ipairs{'rebind','brush-atlas','brush','ward','keep','manifest','collection'} do
    local mod=setmetatable({},{__index=env})
    assert(loadfile(dir..'/../'..name..'.lua','t',mod))()
    modules[prefix..name]=mod
end
local c=modules[prefix..'collection']
local function room(x,n,use,pin)
    local wall=('#'):rep(n)
    local floor='#'..('o'):rep(n-2)..'#'
    return {x=x,y=0,z=0,width=n,height=5,levels={{wall,floor,floor,floor,wall}},
        uses={use},pins={('%016x'):format(pin)}}
end
local function project(list,site)
    return {format='aw-fort-project-1',layout={format='aw-fort-1',width=1024,height=1024,depth=4,
        buildings=list,anchor={site=site or 'a1a1a1a1a1a1a1a1',x=8,y=3,z=4}},
        base={theme='vault',id='aw_studio',color='#d34443',trim=true,flags=true},tiles={},zones={}}
end
local a,b=('aQ+A'):rep(128),('/7AV'):rep(128)
local function bad(expected,ret,err)assert(not ret and err==expected,tostring(err)..' / '..expected)end
local source=project({room(0,6,'Bedroom',1),room(8,5,'Office',2),room(16,7,'Unknown',3)})
source.zones={{'0:0','frost'},{'2:0','vault'}}
source.tiles={{'0:0:0x1:wall',a},{'0:0:1x1:floor',b},{'1:0:2x1:roof',a}}
local target=project({room(0,5,'Office',9),room(4,6,'Bedroom',12),
                      room(16,8,'Bedroom',13),room(32,5,'Unknown',14)},'b1b1b1b1b1b1b1b1')
local template='T:/private/dfhack-config/aw-template-01.json'
local zip='T:/private/dfhack-config/aw_decor_01.zip'
local slots=c.list()
assert(#slots==8 and slots[8].slot==8 and not slots[1].template and not slots[2].zip)
for _,slot in ipairs{0,9,1.3,'01',false,'../2'} do
    bad('invalid_slot',c.save(source,slot))
    bad('invalid_slot',c.apply(source,slot))
    bad('invalid_slot',c.export(source,slot))
    bad('invalid_slot',c.remove(slot))
end
bad('missing',c.apply(source,1))
bad('empty_template',c.save(target,1))
assert(c.save(source,1)=='dfhack-config/aw-template-01.json')
bad('exists',c.save(source,1))
assert(c.list()[1].template)
local payload=json.decode(files[template])
assert(payload.format=='aw-fort-template-1' and #payload.rooms==3 and not payload.layout)
for _,r in ipairs(payload.rooms) do
    for k in pairs(r) do assert(k=='use' or k=='rows' or k=='tiles' or k=='style') end
    assert(not r.pin and not r.anchor and not r.x)
end
if arg[1] then
    assert(files[template]:find('"style":null',1,true) and files[template]:find('"tiles":[]',1,true))
    assert(not files[template]:find(source.layout.anchor.site,1,true))
end
local dest,reason,stats=c.apply(target,1)
assert(dest,reason)
assert(#target.tiles==0 and #target.zones==0 and dest.layout==target.layout)
assert(stats.zones==2 and stats.tiles==2 and stats.skipped==1 and stats.unmatched==1)
assert(dest.tiles[1][1]=='0:0:2x1:roof' and dest.tiles[2][1]=='1:0:1x1:floor')
assert(dest.zones[1][2]=='frost' and dest.zones[2][2]=='frost')
dest.tiles[1][2]=b;dest.zones[1][2]='grove'
local again,_,res=c.apply(dest,1)
assert(res.zones==0 and res.tiles==0 and res.skipped==3 and again.tiles[1][2]==b and again.zones[1][2]=='grove')
local conflicting=copy(source)
conflicting.layout.buildings[4]=room(36,6,'Bedroom',8)
conflicting.zones[3]={'3:0','grove'}
assert(c.save(conflicting,2))
local conflict,_,status=c.apply(target,2)
assert(status.ambiguous==2 and status.tiles==1 and status.zones==0)
assert(conflict.tiles[1][1]=='0:0:2x1:roof')
local inset=project({room(0,7,'Bedroom',4)})
local first=inset.layout.buildings[1]
first.levels[2]={'.......','.#####.','.#ooo#.','.#####.','.......'}
first.pins[2]='0000000000000005'
first.uses[2]='Office'
inset.tiles[1]={'0:1:1x1:floor',a}
assert(c.save(inset,3))
local small=json.decode(files['T:/private/dfhack-config/aw-template-03.json']).rooms[1]
assert(#small.rows==3 and small.rows[2]=='#ooo#')
local old=files[template]
for _,damage in ipairs{
    function(t)t.rooms[1].rows[1]='##oo##'end,
    function(t)t.rooms[1].tiles[1][1]='0x1:floor'end,
    function(t)t.rooms[1].tiles[1][2]='incomplete'end,
    function(t)t.rooms[1].pin='original'end,
    function(t)t.rooms[1].style='other'end,
    function(t)t.rooms[1].use='unsure'end,
    function(t)t.rooms[1].tiles[3]=t.rooms[1].tiles[1] end,
} do
    local damaged=copy(payload)
    damage(damaged)
    files[template]=json.encode(damaged)
    bad('invalid_template',c.apply(target,1))
    bad('foreign_file',c.remove(1))
    bad('foreign_file',c.save(source,1,true))
end
files[template]=old
assert(c.save(source,1,true))
local before=files[template]
for _,op in ipairs{'rename','write'} do
    fail=op
    bad(op=='rename' and 'overwrite_failed' or 'write_failed',c.save(conflicting,1,true))
    assert(files[template]==before and not files[template..'.awbak'] and not files[template..'.awtmp'])
    fail=nil
end
assert(c.export(dest,1)=='dfhack-config/aw_decor_01.zip')
assert(c.list()[1].zip and files[zip]:sub(1,4)=='PK\3\4')
assert(files[zip]:find('aw_decor_01/aw-ascii.txt',1,true) and files[zip]:find('aw_decor_01/tiles.png',1,true))
assert(not files[zip]:find(source.layout.buildings[1].pins[1],1,true))
assert(files[zip]:find(target.layout.buildings[1].pins[1],1,true))
bad('exists',c.export(dest,1))
assert(c.export(dest,1,true))
local blob=files[zip]
files[zip]=blob..'trailing'
bad('foreign_file',c.export(dest,1,true))
assert(files[zip]==blob..'trailing')
files[zip]=blob
assert(c.remove(1) and not c.list()[1].template and c.list()[1].zip)
bad('missing',c.remove(1))
local noPin=copy(source)
noPin.layout.buildings[1].pins=nil
bad('missing_pin',c.export(noPin,3))
local badProject=copy(source)
badProject.tiles[1][1]='0:0:0x1:floor'
bad('invalid_project',c.export(badProject,3))
local tooMany=project({})
for i=1,257 do
    local b=room(((i-1)%128)*7,6,'Bedroom',i)
    b.y=((i-1)//128)*7
    tooMany.layout.buildings[i]=b
end
assert(c.save(source,1))
bad('too_many_tiles',c.apply(tooMany,1))
assert(#tooMany.tiles==0 and #tooMany.zones==0)
-- Optional replay from the extracted 0.41 evidence bundle. Match the
-- independent browser implementation on two actual, distinct site layouts.
if arg[2]=='--replay41' then
    local function load(name)
        local file=assert(io.open(arg[3]..'/'..name,'rb'))
        local raw=file:read('*a')
        file:close()
        return raw
    end
    local orig=json.decode(load('editor-before.json'))
    local realTarget=json.decode(load('reuse/aw_reuse-project.json'))
    local scan=copy(realTarget)
    scan.zones,scan.tiles={},{}
    local function compare(t,u)
        assert(#t==#u)
        local index={}
        for _,v in ipairs(t) do index[v[1]]=v[2] end
        for _,v in ipairs(u) do assert(index[v[1]]==v[2]) end
    end
    assert(c.save(orig,1,true))
    for _,raw in ipairs{files[template],load('reuse/aw_reuse-template.json')} do
        files[template]=raw
        local applied,reason,result=c.apply(scan,1)
        assert(applied,reason)
        assert(result.zones==3 and result.tiles==2)
        compare(applied.tiles,realTarget.tiles)
        compare(applied.zones,realTarget.zones)
        assert(c.export(applied,1,true))
    end
    print('PASS 0.41 two-site recorded layouts, maker and Lua template applications identical')
end
if arg[2]=='--zip-stdout' then
    io.write((blob:gsub('.',function(v)return ('%02x'):format(v:byte())end)))
else
    print('PASS collection42 '..(arg[1] and 'DFHack JSON' or 'memory')..', template matching and provenance, shared walls, staged ZIP, conflicts, limits')
end
