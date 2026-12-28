-- Missing links and host changes are deliberately simulated here.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local items,wild,buildings={},{},{}
local libs={['host-buildings']=buildings,['host-items']=items,['ascii-v1/wild']=wild,hosts={}}
local kinds={'BARREL','BOX','MEAT','DRINK','TOOL','CORPSE','BOULDER','ROUGH','WEAPON'}
local env=setmetatable({
    reqscript=function(path) return assert(libs[path:sub(#'internal/anvilweave/'+1)]) end,
    df={item_type=kinds,building_type={'Stockpile'}},
    dfhack={items={getContainedItems=function(o) return o.children end}},
},{__index=_G})
assert(loadfile(dir..'/../goods.lua','t',env))()
local defs={'ITEM_AXE','ITEM_PICK'}
function items.kind(i) return i.kind end
function items.subtype(i) return i.sub or -1 end
function items.subtype_count() return #defs end
function items.subtype_def(_,n) return {id=defs[n+1]} end
function items.live(i) return not i.gone end
function items.wear(i) return i.level end
function items.quantity(i) return i.count end
function items.container(i) return i.parent end
function items.material_type(i) return i.ore and 0 or -1 end
function items.material_index(i) return i.ore end
function items.decode(_,n)
    return {inorganic={id='ROCK',flags={METAL_ORE=n==1}},material={flags={IS_GEM=n==2}}}
end
local active,fire,fade,flags={},false,nil,{}
function buildings.find() return {settings={flags=flags}} end
function buildings.kind() return 1 end
function wild.survey(_,_,_,zones)
    zones[1]=7
    return {[1]=true},{[1]=fire or nil},{[1]=fade},{}
end
function wild.ground_items(_,_,cells,_,cb)
    local out={}
    if cells[1] then for _,o in ipairs(active) do cb(out,1,o,kinds[o.kind]) end end
    return out
end
local id=0
local function add(kind,parent,count)
    id=id+1
    local x={kind=kind,id=id,parent=parent,count=count or 1,flags={in_inventory=parent~=nil},children={}}
    if parent then
        parent.flags.container=true
        table.insert(parent.children,x)
    else table.insert(active,x) end
    return x
end
local rules={}
for i,k in ipairs{
    'item,type:BARREL','inside,content:empty','inside,content:food','inside,content:mixed',
    'inside,content:nested','fill,tier:1','fill,tier:2','fill,tier:3','wear,level:2','rot',
    'zone,class:empty','zone,class:food','zone,class:mixed','item,type:WEAPON,subtype:ITEM_AXE',
    'item,type:WEAPON','family,family:ore','family,family:gem','item,type:MIXED','item,type:OTHER',
    'item,type:TOOL','item,type:ROUGH,mineral:ROCK',
} do rules['goods[kind:'..k..']']=i end
local project=assert(env.compile{format=10,rules=rules})
local seen={}
local function expect(expected,stable)
    local a,b=project{z=2}
    if stable then assert(not a and not b) end
    for _,key in ipairs(b or {}) do assert(seen[key]);seen[key]=nil end
    for _,row in ipairs(a or {}) do
        assert(row.z==2 and row.opacity==(fade or 255))
        seen[row.id]=row
    end
    local out={}
    for _,v in pairs(seen) do table.insert(out,v.index) end
    table.sort(out)
    assert(table.concat(out,' ')==expected,table.concat(out,' ')..' expected '..expected)
end
local box=add(1)
expect('1 2 11')
expect('1 2 11',true)
flags.food=true
local m=add(3,box)
expect('1 3 6 12')
m.count=4;expect('1 3 7 12')
local drink=add(4,box)
flags.stone=true;expect('1 4 8 13')
for _,k in ipairs{'hidden','spider_web','on_ground'} do
    drink.flags[k]=true;expect('1 13');drink.flags[k]=false;expect('1 4 8 13')
end
drink.flags.in_inventory=false;expect('1 13')
drink.flags.in_inventory=true;drink.parent=nil;expect('1 13')
drink.parent=box;drink.gone=true;expect('1 13')
drink.gone=false;drink.count=-1;expect('1 13')
drink.count=1;box.children={m,m};expect('1 13')
box.children={};local sub=add(2,box);local leaf=add(3,sub)
expect('1 5 7 13')
sub.children={box};expect('1 13')
sub.children={leaf};leaf.flags.hidden=true;expect('1 13')
leaf.flags.hidden=false;local last=add(2,add(2,sub));expect('1 5 7 13')
add(3,add(2,last));expect('1 13')
box.children={}
for i=1,256 do add(3,box) end
expect('1 3 8 13')
add(3,box);expect('1 13')
box.children={};add(6,box);expect('1 13')
box.children=nil;expect('1 13')
box.children={};box.level=2;box.flags.rotten=true;expect('1 2 9 10 13')
add(1);expect('1 9 10 13')
add(5);expect('9 10 13 18')
active={};add(5);expect('13 20')
active={};local w=add(9);w.sub=0;expect('13 14')
defs={'ITEM_PICK','ITEM_AXE'};expect('13 15')
w.sub=1;expect('13 14')
w.sub=999;expect('13 15')
active={};local gem=add(8);gem.ore=2;expect('13 21')
gem.kind=7;expect('13 19')
gem.ore=1;fade=95;expect('13 16')
fire=true;expect('');fire=false;fade=nil;expect('13 16')
flags=nil;expect('16')
print('PASS goods stable RAW lookup, changing index, unknown contents, depth and link guards, decay, visibility, zones')
