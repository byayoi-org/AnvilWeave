-- Offline. Optional first argument: DFHack hack/lua/json/internal.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local prefix='internal/anvilweave/ascii-v1/'
local modules={}
for _,name in ipairs{'rebind','brush','layers'} do
    local env=setmetatable({reqscript=function(path)return assert(modules[path],path) end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    modules[prefix..name]=env
end
local rebind,brush,layers=modules[prefix..'rebind'],modules[prefix..'brush'],modules[prefix..'layers']
local function copy(t)
    if type(t)~='table' then return t end
    local r={}
    for k,v in pairs(t) do r[k]=copy(v) end
    return r
end
local function layout(w,h,x)
    local rows={}
    for i=1,h do rows[i]=(i==1 or i==h) and ('#'):rep(w) or '#'..('o'):rep(w-2)..'#' end
    return {format='aw-fort-1',width=w,height=h,depth=1,
        buildings={{x=0,y=0,z=0,width=w,height=h,levels={rows}}},
        anchor={site='0123456789abcdef',x=x,y=20,z=0}}
end
local function project(plan)
    return {format='aw-fort-project-1',layout=plan,
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true},
        zones={},tiles={}}
end
local function rgba(r,g,b,a)
    return brush.encode(string.char(r,g,b,a):rep(96))
end
local wall,floor,roof='0:0:2x0:wall','0:0:1x1:floor','0:0:2x2:roof'
local red,blue,clear=rgba(255,0,0,255),rgba(0,0,255,128),rgba(4,9,12,0)
local old=layout(7,7,1)
local doc=project(old)
doc.tiles={{wall,red},{floor,clear}}
local e={layers=layers.open(doc)}
local a,b,c=table.unpack(e.layers)
assert(a.visible and b.visible and c.visible and a.opacity==100)
assert(layers.composite(e,nil)==nil and layers.composite(e,wall)==red)
assert(layers.composite(e,floor)==clear and not layers.composite(e,roof))
assert(layers.write(e,doc)==doc and not doc.layers and doc.tiles[1][1]==floor)
b.tiles[wall]=blue
c.tiles[wall]=clear
assert(layers.composite(e,wall)==rgba(127,0,128,255))
b.opacity=50
assert(layers.composite(e,wall)==rgba(191,0,64,255))
a.visible=false
assert(layers.composite(e,wall)==rgba(0,0,255,64) and not layers.composite(e,floor))
c.tiles[wall]=red
assert(layers.composite(e,wall)==red)
c.opacity=0
assert(layers.composite(e,wall)==rgba(0,0,255,64))
a.visible=true
a.tiles[wall]=rgba(0,255,0,128)
assert(layers.composite(e,wall)==rgba(0,153,102,160))
b.visible=false
assert(layers.composite(e,wall)==a.tiles[wall])
b.visible=true
a.tiles[wall]=red
c.tiles[roof]=blue
assert(layers.count(e)==3)
assert(layers.write(e,doc) and #doc.layers==3 and #doc.tiles==2)
assert(doc.tiles[2][2]==rgba(191,0,64,255) and doc.layers[3].tiles[1][1]==wall)
local clean=assert(rebind.validated_project(doc))
assert(not clean.layers and #clean.tiles==2)
clean.tiles[1][2]=blue
assert(doc.tiles[1][2]==clear)
if arg[1] then
    local codec=assert(loadfile(arg[1]))()
    doc=codec:decode(codec:encode(doc))
    assert(rebind.validated_project(doc))
end

-- Expand westward across the wrapped coordinate origin. Keep the hidden
-- roof, advance each shared tile exactly once, and skip all layers if a
-- door replaces the source wall.
local expanded=layout(10,7,4094)
local result,err,stats=rebind.migrate(doc,expanded)
assert(result and stats.moved==3 and stats.skipped==0,err)
local room={layers=layers.open(result)}
local newwall='0:0:5x0:wall'
assert(room.layers[1].tiles[newwall]==red and room.layers[2].tiles[newwall]==blue)
assert(room.layers[3].tiles['0:0:5x2:roof']==blue and not room.layers[3].tiles[roof])
assert(layers.composite(room,newwall)==rgba(191,0,64,255))
room.layers[3].opacity=100
assert(layers.composite(room,'0:0:5x2:roof')==blue)
assert(result.layers[3].opacity==0 and doc.layers[3].opacity==0)
local door=copy(old)
door.buildings[1].levels[1][1]='##+####'
result,err,stats=rebind.migrate(doc,door)
assert(result and stats.moved==2 and stats.skipped==1,err)
assert(#result.tiles==1 and #result.layers[2].tiles==0)
local allHidden=copy(doc)
for _,p in ipairs(allHidden.layers) do p.visible=false end
allHidden.tiles={}
assert(rebind.validated_project(allHidden))
result=assert(rebind.migrate(allHidden,expanded))
assert(#result.tiles==0 and result.layers[1].tiles[2][1]==newwall)
for _,breakit in ipairs{
    function(d)d.layers=false end,
    function(d)d.layers[3]=nil end,
    function(d)d.layers[4]=d.layers[1] end,
    function(d)d.layers[2].opacity=101 end,
    function(d)d.layers[1].opacity=-1 end,
    function(d)d.layers[2].opacity=50.01 end,
    function(d)d.layers[2].visible=1 end,
    function(d)d.layers[2].script='extra' end,
    function(d)d.layers[3].tiles[2][1]='0:0:1x0:floor' end,
    function(d)d.layers[3].tiles[1][2]='invalid' end,
    function(d)d.layers[1].tiles[3]=d.layers[1].tiles[1] end,
    function(d)d.tiles[2][2]=red end,
    function(d)d.tiles[2]=nil end,
    function(d)d.tiles[3]={roof,red} end,
    function(d)d.layers[2].tiles[1][2]=clear end,
} do
    local broken=copy(doc)
    breakit(broken)
    local out,why=rebind.migrate(broken,door)
    assert(not out and why=='invalid_project' and not rebind.validated_project(broken))
end

-- 512 positions can each carry three independent stamps. A hidden 513th
-- position must also fail closed, without partially rewriting the project.
local full=project(layout(26,26,30))
local state={layers=layers.open(full)}
for n=0,511 do
    local k=('0:0:%dx%d:floor'):format(1+n%24,1+n//24)
    for _,p in ipairs(state.layers) do p.tiles[k]=blue end
end
state.layers[2].visible=false
assert(layers.write(state,full) and #full.tiles==512 and rebind.validated_project(full))
local key='0:0:24x24:floor'
state.layers[2].tiles[key]=red
local ok,why=layers.write(state,full)
assert(not ok and why=='too_many_tiles' and #full.layers[2].tiles==512)
full.layers[2].tiles[1]={key,red}
assert(rebind.validated_project(full)) -- the new loader accepts 513 even with a hidden plane
print('PASS layers43 legacy flattening, RGBA, hidden planes, expansion, stale and malformed source rejection, 512-position union')
