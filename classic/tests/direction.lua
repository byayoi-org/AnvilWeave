-- Lua 5.3. Simulated positions, visibility and simulation time only.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick,reads=0,0
local block={designation={}}
for i=0,15 do
    block.designation[i]={}
    for j=0,15 do block.designation[i][j]={hidden=false} end
end
local function resident(id,x,y)
    return {id=id,x=x,y=y,z=4,visible=true,flags1={caged=false}}
end
local u=resident(4,15,8)
local people={u}
local function yes() return true end
local host={
    tile_block=function() return block end,
    unit_position=function(o) return o.x,o.y,o.z end,
    is_active=yes,is_alive=yes,is_citizen=yes,
    citizens=function() return people end,
}
local function load_script(name)
    local env=setmetatable({
        reqscript=function(key)
            if key=='internal/anvilweave/hosts' then return host end
            if key=='internal/anvilweave/host-items' then return {} end
            if key=='internal/anvilweave/host-time' then
                return {tick=function() reads=reads+1;return tick end}
            end
            error(key)
        end,
        dfhack={units={isVisible=function(o) return o.visible end}}
    },{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local manifest,markers,patterns=load_script('manifest'),load_script('markers'),load_script('patterns')
local function parse(s) return manifest.parse(s,'trial') end
local function reject(s,code)
    local r,why,detail=parse(s)
    assert(not r and code==why and detail:find('line '),s..' '..tostring(why))
end

-- Format can be the last field. A rule contributes once to each relevant count.
local mixed=assert(parse([[
floor[near:water,mask:3,season:autumn]=0,1@3
wall[edge:any]=0|1
grass[side:n]=2
soil[near:magma]=3
tree[season:summer]=4
citizen[move:s]=6
format=3
]]))
assert(mixed.joins==4 and mixed.seasons==2 and mixed.directions==1)
assert(mixed.animations==1 and mixed.variants==1 and mixed.conditions==6)
for _,key in ipairs{'floor[mask:0]','floor[near:wall]','wall[edge:s]','tree[side:w]',
        'water[season:spring]','citizen[move:n]'} do
    for _,version in ipairs{1,2} do
        reject(key..'=0\nformat='..version,'format_required')
    end
end
for _,key in ipairs{'citizen[move:N]','citizen[move:ne]','citizen[move:n,move:w]',
        'citizen[move:e,season:winter]','citizen[season:winter]','item[move:n]',
        'item.BAR[move:n]','wall[move:w]','citizen[move:]','citizen[move:north]'} do
    reject('format=3\n'..key..'=2','invalid_condition')
end
local long='floor[material:'..('A'):rep(112)..']'
assert(#long==128 and parse(long..'=0\nformat=3'))
reject(long..'=0\nformat=2','syntax')
reject('format=3\nx'..long..'=0','syntax')
local old=assert(parse('citizen=0'))
assert(old.joins==0 and old.seasons==0 and old.directions==0)
local v={x1=9,y1=5,x2=24,y2=14,z=4}
assert(markers.compile(old))(v)
assert(reads==0) -- no time dependency in old packs
assert(not markers.compile{format=2,rules={['citizen[move:n]']=1}})
assert(not markers.compile{format=3,rules={['citizen[move:ne]']=1}})

local spec=assert(parse([[
format=3
citizen=0
citizen[move:n]=1
citizen[move:e]=2
citizen[move:s]=3
citizen[move:w]=4
citizen[move:idle]=5
]]))
local run=assert(markers.compile(spec))
local frame_count=0
local function frame(t,x,y,index)
    frame_count=frame_count+1
    tick,u.x,u.y=t,x,y
    local changed,removed=run(v)
    if index==nil then
        assert(not changed and not removed,frame_count)
    elseif index=='removed' then
        assert(#changed==0 and #removed==1 and removed[1]=='u4',frame_count)
    else
        assert(#changed==1 and #removed==0,frame_count)
        local r=changed[1]
        assert(r.id=='u4' and r.index==index and r.x==x and r.y==y and r.z==v.z,frame_count)
    end
end
frame(0,15,8,0)
frame(0,15,8)
frame(1,15,8,5)
frame(2.0,16,8,2) -- integral host number, crossing a block boundary
for i=1,100 do frame(2,16,8) end
frame(3,16,8,5)
frame(4,16,7,1)
frame(5,15,7,4)
frame(6,15,8,3)
frame(7,14,9,0) -- diagonal
frame(8,17,9,0) -- jump
frame(11,18,9,0) -- observation gap
frame(8,17,9,0) -- rewind
frame(8,18,9,0) -- displacement within the same tick
frame(9,17,9,4)
frame(nil,18,9,0)
frame(10,19,9,0)
frame(11,19,9,5)
v.x2=18
frame(11,19,9,'removed')
v.x2=24
frame(12,18,9,0)
u.visible=false
frame(12,18,9,'removed')
u.visible=true
frame(13,17,9,0)
block.designation[1][9].hidden=true
frame(13,17,9,'removed')
block.designation[1][9].hidden=false
frame(14,18,9,0)
u.z,v.z=5,5
frame(15,19,9,0)
u.z,v.z=4,4
frame(16,20,9,0)
frame(17,20,9,5)
v.x1=8
frame(18,20,9) -- camera moved, citizen did not
local lookup=host.citizens
host.citizens=function() error('read failed') end
assert(not pcall(run,v))
host.citizens=lookup
frame(19,21,9,0)

-- A stacked resident is still visible to the observation pass. A different
-- resident arriving at the same location must not inherit a motion history.
people[2]=resident(5,21,9)
frame(20,21,9,5)
people[2].x,tick=22,21
local out=run(v)
assert(#out==1 and out[1].id=='u5' and out[1].index==2)
people[2]=nil
-- A new pack always starts with no history. No matching tile means no claim.
local sparse=assert(markers.compile(assert(parse('format=3\ncitizen[move:e]=0'))))
assert(not sparse(v))
u.x,tick=22,22
assert(sparse(v)[1].index==0)
tick=23
local added,removed=sparse(v)
assert(#added==0 and #removed==1 and removed[1]=='u4')

-- Direction-dependent animations and stable variants share the regular
-- physical-index remapper. Trigger both without invoking native rendering.
local fx=assert(parse('format=3\ncitizen[move:e]=2,3@1\ncitizen[move:w]=4|5'))
local rules,wrap,track=patterns.prepare(fx,fx.rules)
local move=wrap(assert(markers.compile{format=3,rules=rules}))
assert(not move(v))
local function physical(x,t)
    u.x,tick=x,t
    local row=move(v)[1]
    local data=string.pack('<I8I2I2',0,row.index,0)
    local layers=track.apply({layers={data}})
    local value=string.unpack('<I2',layers[1],9)
    return value
end
assert(physical(23,24)==2 and physical(24,25)==3)
local variant=physical(23,26)
assert((variant==4 or variant==5) and physical(22,27)==variant)
print('PASS format 3 counters, direction gating, '..frame_count..' sampled frames, visibility, stacks, errors, effects')
