-- Exercise the real quick-open path against an in-memory main file and
-- both private indices. A valid region alone cannot authorize a lossy load.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local path='memory/aw-studio-1234567890abcdef.json'
local files,writes={},0
local function exists(name) return files[name]~=nil end
local function open(name,mode)
    if mode=='rb' then
        if not exists(name) then return end
        return {read=function(_,n)return files[name]:sub(1,n) end,close=function()return true end}
    end
    assert(mode=='wb' and name:sub(1,#path)==path and name:sub(#path+1):match('^%.aws?[pj]%d+$'))
    writes=writes+1
    return {write=function(_,bytes)files[name]=bytes;return true end,close=function()return true end}
end
local Editor={ATTRS=function()end}
local mods={['anvilweave-ascii']={},follow={},collection={},shelf={},pigment={},onsite={}}
local function module(p)
    local name=p:match('[^/]+$')
    if not mods[name] then
        local m=setmetatable({reqscript=module,io={open=open},defclass=function()return Editor end,
            require=function()return {} end,dfhack={filesystem={exists=exists},getTickCount=function()return 0 end}},
            {__index=_G})
        mods[name]=m
        assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    end
    return mods[name]
end
module('studio')
local vault,region,stream=module('vault'),module('regional'),module('stream')
local function check() end
local a,b=('aQ+A'):rep(128),('bQ+A'):rep(128)
local first,second='0:0:1x1:floor','1:0:1x1:floor'
local bytes=([=[{"format":"aw-fort-project-1","layout":{"format":"aw-fort-1",
    "width":10,"height":3,"depth":1,"anchor":{"site":"1234567890abcdef","x":0,"y":0,"z":0},
    "buildings":[{"x":0,"y":0,"z":0,"width":3,"height":3,"levels":[["###","#o#","###"]]},
                 {"x":6,"y":0,"z":0,"width":3,"height":3,"levels":[["###","#o#","###"]]}]},
    "base":{"id":"my_venue","theme":"frost","trim":false,"flags":false,"color":"#cc5533"},
    "zones":[],"tiles":[["%s","%s"],["%s","%s"]]}]=]):format(first,a,second,b)
files[path]=bytes
local draft=assert(stream.decode(bytes))
draft.tiles[1][2]=b
local state=assert(vault.open(path,bytes,draft.layout,nil,check))
assert(vault.store(state,draft,check))
assert(vault.index_saved(path,bytes,draft,check))
local initial=writes
local function choose(layout,src)
    local e=setmetatable({path=path,prev=bytes,capacity=4096,sliced=true,page='paint'},{__index=Editor})
    region.browse(e,layout,true,src,check)
    assert(e.region.page and e.region.page.id=='r0-0-0-0')
    assert(e.region.page.tiles[1][2]==(src and a or b))
    e:action('regionUse')
    assert(e.region.confirm)
    e:action('regionUse')
    while e.pending do e:advanceJob() end
    return e
end
local current=assert(stream.decode(bytes)).layout
current.buildings[2]=nil
local ordinary,_,stats=module('rebind').load_bytes(bytes,current,check)
assert(ordinary and stats.skipped==1 and #ordinary.tiles==1)
for _,source in ipairs{false,'saved'} do
    local blocked=choose(current,source or nil)
    assert(blocked.region and blocked.region.reason=='backup_mismatch','lossy baseline accepted')
    blocked:action('apply')
    assert(not blocked.doc and not blocked.vault and not blocked.changedAt and not blocked.pending)
    local good=choose(draft.layout,source or nil)
    assert(not good.region and good.tiles[first]==(source and a or b) and good.tiles[second]==b)
    for field,value in pairs(draft.base) do
        assert(good.doc.base[field]==value,'project base changed on open: '..field)
    end
    if not source then
        good:restore(false)
        assert(good.tiles[first]==a and good.tiles[second]==b)
    end
end
assert(files[path]==bytes and writes==initial)
print('PASS quick draft and saved region require a lossless baseline, matched rooms and undo keep other artwork')
