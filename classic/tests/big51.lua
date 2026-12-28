-- Sparse maximum-size survey, two full page banks and a one-cell edit.
-- The main file is a read-only fixture. Only private journal slots are writable.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local site='0123456789abcdef'
local path='test/aw-studio-'..site..'.json'
local disk,modules,used={},{},{}
local baseline,reads
local handles,checks,writes,slots=0,0,0,0
local function bytes(name)
    if name==path then return baseline end
    return disk[name]
end
local function exists(name) return bytes(name)~=nil end
local function open(name,mode)
    assert(name:sub(1,#path)==path)
    local ext=name:sub(#path+1)
    local slot=tonumber(ext:match('^%.awp(%d+)$'))
    assert(ext=='' and mode=='rb' or ext:match('^%.awj[12]$') or slot and slot>=1 and slot<=1028)
    if mode=='rb' and not exists(name) then return end
    if mode=='wb' then
        assert(name~=path)
        writes=writes+1
        if slot and not used[slot] then used[slot]=true;slots=slots+1 end
    elseif reads and slot then
        local k=assert(disk[name]:match('^AWP1 %x+ ([%w%-]+)\n'))
        reads[#reads+1]=k
    end
    handles=handles+1
    local closed=false
    return {
        read=function(_,n) assert(mode=='rb' and not closed);return bytes(name):sub(1,n) end,
        write=function(_,s) assert(mode=='wb' and not closed);disk[name]=s;return true end,
        close=function() assert(not closed);closed=true;handles=handles-1;return true end,
    }
end
local function module(p)
    local name=p:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module,io={open=open},dfhack={filesystem={exists=exists}}},
        {__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local vault,folio,layers,brush=module('vault'),module('folio'),module('layers'),module('brush')
local function check()
    assert(handles==0)
    checks=checks+1
end
local layout={format='aw-fort-1',width=1024,height=1024,depth=1024,buildings={},
    anchor={site=site,x=4095,y=4095,z=4095}}
local zones,keys={},{}
local level={'########'}
for i=2,15 do level[i]='#oooooo#' end
level[16]=level[1]
for i=0,511 do
    local b={x=i%32*32,y=i//32*64,z=1020,width=8,height=16,levels={},pins={},uses={}}
    for z=0,3 do
        b.levels[z+1],b.uses[z+1]=level,'Bedroom'
        b.pins[z+1]=('%016x'):format(i*4+z)
        zones[#zones+1]={i..':'..z,'frost'}
    end
    layout.buildings[i+1]=b
    keys[i+1]=i..':'..(i%4)..':1x1:floor'
end
-- Two regions for the final room must both precede the first 510.
keys[511]='511:3:1x9:floor'
local focus='511:3'
local function project()
    return {format='aw-fort-project-1',layout=layout,zones=zones,tiles={},
        base={id='aw_studio',theme='frost',color='#abcdef',trim=true,flags=false}}
end
local function ink(generation,plane,n)
    return brush.encode(string.char(generation,plane,n//256,n%256):rep(96))
end
local function build(generation)
    local editor={layers={}}
    for i=1,8 do
        local p={tiles={},mask={},visible=i==8,opacity=100}
        for n,k in ipairs(keys) do
            p.tiles[k]=ink(generation,i,n)
            p.mask[k]=string.char(i==8 and 255 or (i+n)%256):rep(96)
        end
        editor.layers[i]=p
    end
    local d=project()
    d.stamp=ink(generation,0,0)
    return editor,assert(layers.write(editor,d,check))
end
local function restore(expected,seq)
    local before=writes
    reads={}
    local s=assert(vault.open(path,baseline,layout,focus,check))
    assert(s.seq==seq and not s.broken and s.draft and writes==before)
    -- The priority pass is followed by a read-only byte check of each
    -- page before accepting the snapshot. Neither may omit a region.
    assert(#reads==2*514 and reads[1]=='base' and reads[2]=='meta' and reads[3]==s.first)
    for i=3,514 do assert(folio.priority(reads[i],focus)==(i<=4)) end
    for _,offset in ipairs{0,514} do
        local seen={}
        for n=1,514 do
            local k=reads[offset+n]
            assert(s.latest.index[k] and not seen[k])
            seen[k]=true
        end
    end
    reads=nil
    local d=s.draft
    assert(#d.tiles==512 and #d.stack==8 and #d.zones==2048)
    local opened=layers.open(d,true)
    for i,p in ipairs(expected.layers) do
        assert(#d.stack[i].tiles==512 and #d.stack[i].mask==512)
        for _,k in ipairs(keys) do
            assert(opened[i].tiles[k]==p.tiles[k] and opened[i].mask[k]==p.mask[k])
        end
    end
    for _,v in ipairs(d.tiles) do assert(v[2]==expected.layers[8].tiles[v[1]]) end
    return s
end
local state=assert(vault.open(path,nil,layout))
local editor,doc,main
for gen=1,3 do
    if gen==2 then
        -- Simulate a separately supplied main save between editor sessions
        -- so that both baseline slots are exercised, too.
        main=assert(assert(folio.split(project())).meta:match('"project":(%b{})'))..'\n'
        baseline=main
        state=assert(vault.open(path,baseline,layout,focus,check))
        assert(not state.draft and state.seq==1)
    end
    editor,doc=build(gen)
    local stats=assert(vault.store(state,doc,check))
    assert(stats.seq==gen and stats.count==514 and stats.written==(gen==3 and 513 or 514))
    state=restore(editor,gen)
end
assert(slots==1028)
for i=1,1028 do assert(used[i] and disk[path..'.awp'..i]) end
local before=writes
editor.layers[8].tiles[keys[511]]=ink(4,8,511)
local stats=assert(vault.store(state,assert(layers.write(editor,doc,check)),check))
assert(stats.written==1 and stats.reused==513 and stats.changed['r511-3-0-1'])
assert(writes==before+2)
state=restore(editor,4)
assert(handles==0 and baseline==main and not disk[path])
print(('PASS 512 buildings / 2048 levels / 262144 cells, 512 regions x 8 layers, %d slots, '..
    '4 generations, 2 priority regions, %d pages reused, %d bytes changed, %d checks, no main writes')
    :format(slots,stats.reused,stats.bytes,checks))
