-- Stock Lua only. No game resources are read or modified.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks={}
local function block(x,y,z)
    assert(x>=0 and x<128 and y>=0 and y<128 and z==0)
    local id=x//16*8+y//16
    if not blocks[id] then
        local b={designation={},tiletype={}}
        for i=0,15 do
            b.designation[i]={}
            b.tiletype[i]={}
            for j=0,15 do
                b.designation[i][j]={hidden=false,flow_size=0,liquid_type=false}
                b.tiletype[i][j]=1
            end
        end
        blocks[id]=b
    end
    return blocks[id]
end
local function cell(x,y,kind)
    local b=block(x,y,0)
    if kind then b.tiletype[x%16][y%16]=kind end
    return b.designation[x%16][y%16]
end
local env=setmetatable({df={tiletype={attrs={{shape=1},{shape=2},{shape=3},{shape=4}}},
    tiletype_shape={'FLOOR','WALL','EMPTY','SHRUB'}},
    reqscript=function()return {tile_block=block,dimensions=function()return 128,128,1 end}end},{__index=_G})
assert(loadfile(dir..'/../optics.lua','t',env))()
local a,b='optics[kind:reflection]','optics[kind:refraction]'
for _,k in ipairs{'optics[]','optics[kind:shade]','optics[kind:reflection,alpha:00]',
        'optics[kind:reflection,alpha:256]','optics[kind:reflection,kind:refraction]'} do assert(not env.parse(k)) end
assert(not env.compile{format=9,rules={[a]=0}})
assert(select(2,env.compile{format=10,rules={[a]=1,['optics[kind:reflection,alpha:1]']=2}})=='duplicate_condition')
local spec={format=10,rules={[a]=1,[b]=0}}
local run=assert(env.compile(spec))
local v={x1=12,x2=12,y1=16,y2=21,z=0}
cell(12,15,2)
for y=16,21 do cell(12,y).flow_size=y-15 end
local state={}
local function check(expected,count)
    local edit,drop=run(v)
    assert(#(edit or {})+#(drop or {})==count)
    for _,id in ipairs(drop or {}) do assert(state[id]);state[id]=nil end
    for _,row in ipairs(edit or {}) do
        assert(row.optics_pass==row.index and row.x==12 and row.z==0)
        state[row.id]=row
    end
    local items={}
    for _,row in pairs(state) do items[#items+1]=row.y..row.index..'='..row.opacity end
    table.sort(items)
    assert(table.concat(items,',')==expected,table.concat(items,','))
    local e,r=run(v)
    assert(not e and not r)
end
check('160=130,161=158,170=104,171=105,180=78,181=53,190=52',7)
v.y1=18
check('180=78,181=53,190=52',4)
cell(12,16).hidden=true
check('180=78,190=52',1)
cell(12,16).hidden=false
cell(12,17).liquid_type=true
check('180=78,190=52',0)
cell(12,17,4).liquid_type=false
cell(12,17).flow_size=0
check('180=78,181=158,190=52,191=105',2)
cell(12,18,3)
check('181=158,190=52,191=105',1)
v.z=1
check('',3)
for x=0,127 do for y=0,127 do cell(x,y,1).flow_size=y%2 end end
local dense={x1=0,x2=127,y1=0,y2=127,z=0}
local edits=run(dense)
assert(#edits==4096 and not run(dense))
print('PASS simulated bank silhouette, cross-block halo, depth, gaps, exclusions, retraction and capacity')
