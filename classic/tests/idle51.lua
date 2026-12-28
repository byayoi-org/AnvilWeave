-- Check the actual studio scheduling and cancellation contract. Stand-in
-- storage pauses before publication; vault51 covers real page encoding.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick=0xffffff00
local modules={['anvilweave-ascii']={},follow={},collection={},shelf={},pigment={},onsite={}}
local Editor={ATTRS=function()end}
local function module(path)
    local name=path:match('[^/]+$')
    if not modules[name] then
        local m=setmetatable({reqscript=module,dfhack={getTickCount=function()return tick end},defclass=function()return Editor end,
            require=function(n) assert(n=='gui' or n=='json'); return {} end},{__index=_G})
        modules[name]=m
        assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    end
    return modules[name]
end
local canvas=module('canvas')
local writes,saved=0,nil
local cleared=false
modules.vault={forget_regions=function()cleared=true end,store=function(_,d,check)
    for n=1,400 do check('partition',n,400) end
    writes,saved=writes+1,d
    return {seq=writes}
end}
modules.follow={pause=function(x)assert(not x) end}
modules['anvilweave-ascii'].closeStudio=function()end
module('studio')
local raw=('\0\33\44\255'):rep(96)
local k='0:0:2x2:floor'
local e=setmetatable({sliced=true,doc={format='aw-fort-project-1',layout={},base={}},
    zones={},history={},future={},vault={},stamp=raw,layer=1,page='paint'}, {__index=Editor})
e.layers=module('layers').open({tiles={}})
e:activate(1)
canvas.prime(e,{tiles={}})
local function finishPainting()
    for _=1,20 do
        if not e.paintJob then assert(e.complete);return end
        canvas.advance(e,1)
    end
    error('incomplete')
end
local brush=module('brush')
local first=brush.encode(raw)
local second=brush.encode(('\255\0\55\255'):rep(96))
local function stroke(art)
    e:change({{e.tiles,k,art}},'painted')
    finishPainting()
end
local function due()
    tick=(tick+1199)&0xffffffff
    e:writeBehind();assert(not e.scribe)
    tick=tick+1
    e.drag={};e:writeBehind();assert(not e.scribe)
    e.drag=nil
    e:writeBehind()
    assert(e.scribe and e.scribe.co and not e.pending)
    return e.scribe
end
stroke(first)
local j=due()
stroke(second)
assert(not e.scribe and j.reason=='cancelled' and writes==0)
j=due()
e:restore(false)
assert(not e.scribe and j.reason=='cancelled' and writes==0)
finishPainting()
due()
for i=1,5 do e:writeBehind() end
assert(writes==1 and e.lastSave.seq==1 and saved.tiles[1][2]==first and not e.scribe)
stroke(second)
j=due()
e:onDismiss()
assert(cleared)
assert(writes==1 and not e.scribe and j.reason=='cancelled' and not e.lastSave)
print('PASS studio clock wrap, 1200 ms idle, drag, nonblocking writer, new stroke, undo and dismissal')

