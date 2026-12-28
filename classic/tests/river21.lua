-- Standalone Lua 5.3 checks. All blocks, directions and heights are synthetic.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(names)
    local result={}
    for i,name in ipairs(names) do result[i-1],result[name]=name,i-1 end
    return result
end
local temporary=enum{'north','south','east','northeast','west','northwest','southeast','southwest'}
local permanent=enum{'inactive','south','east','northeast','west','northwest','southeast','southwest',
    'down','none','north'}
local shape=enum{'EMPTY','FLOOR','WALL','RAMP_TOP','BOULDER','PEBBLES','FORTIFICATION','RAMP','STAIR_UP',
    'SAPLING','SHRUB','STAIR_DOWN','TWIG','ENDLESS_PIT'}
local attrs={}
for k,name in pairs(shape) do if type(k)=='number' then attrs[k]={shape=k} end end
local df={tile_liquid_temp_flow_dir=temporary,tile_liquid_flow_dir=permanent,
    tiletype={attrs=attrs},tiletype_shape=shape}
local blocks,reads,bad,leaked={},0,false,0
local dry={hidden=false,flow_size=0}
local filled={hidden=false,flow_size=7,liquid_type=false}
local hidden=setmetatable({hidden=true},{__index=function()
    leaked=leaked+1
    error('unrevealed data')
end})
local still={temp_flow_timer=0,perm_flow_dir=permanent.inactive,temp_dir=0}
local east={temp_flow_timer=0,perm_flow_dir=permanent.east}
local down={temp_flow_timer=0,perm_flow_dir=permanent.down}
local function block(x,y,z)
    reads=reads+1
    assert(x>=0 and y>=0 and z>=0 and x<257 and y<256 and z<9)
    if bad then error('host unavailable') end
    local key=(z<<24) | ((x//16)<<12) | (y//16)
    local t=blocks[key]
    if t then return t end
    t={tiletype={},liquid_flow={},designation={},flows={}}
    blocks[key]=t
    for i=0,15 do
        local tiles,flows,cells={},{},{}
        t.tiletype[i],t.liquid_flow[i],t.designation[i]=tiles,flows,cells
        for j=0,15 do
            tiles[j],flows[j],cells[j]=shape.FLOOR,z==8 and east or still,z==8 and filled or dry
        end
    end
    return t
end
local function put(x,y,z,d,t,f)
    local b,i,j=block(x,y,z),x%16,y%16
    b.designation[i][j],b.tiletype[i][j],b.liquid_flow[i][j]=d,t or shape.FLOOR,f or still
end
local function wet(n)return {hidden=0,flow_size=n,liquid_type=0} end
local host={tile_block=block,dimensions=function()return 257,256,9 end}
local env=setmetatable({df=df,reqscript=function(key)
    assert(key=='internal/anvilweave/hosts')
    return host
end},{__index=_G})
assert(loadfile(dir..'/../river.lua','t',env))()
local parse,compile=env.parse,env.compile
local function current(d)return 'river[kind:current,dir:'..d..']' end
local function bank(m)return 'river[kind:bank,mask:'..m..']' end
local function drop(h)return 'river[kind:drop,height:'..h..']' end
local all={}
for i,d in ipairs{'n','s','e','ne','w','nw','se','sw','down'} do
    all[current(d)]=i
    assert(parse(current(d)).dir==d)
end
for m=1,15 do all[bank(m)]=20+m;assert(parse(bank(m)).mask==m) end
for h=1,4 do all[drop(h)]=10+h;assert(parse(drop(h)).height==h) end
assert(parse(bank(1)).alpha==220)
assert(parse('river[height:4,alpha:255,kind:drop]').alpha==255)
assert(parse('river[dir:n,alpha:1,kind:current]').alpha==1)
assert(not parse(42) and not parse('river') and not parse('other[kind:current,dir:s]'))
for _,bad in ipairs{'','kind:T','mask:1','kind:current','kind:bank,mask:16','kind:bank,mask:01',
    'kind:bank,mask:0','kind:drop,height:0','kind:drop,height:5','kind:drop,height:2,height:3',
    'kind:current,dir:north','kind:current,dir:n,mask:1','kind:bank,mask:1,height:2',
    'kind:current,dir:e,alpha:0','kind:current,dir:e,alpha:256','kind:drop,height:4,foo:5',
    'kind:bank,mask:5,kind:drop','kind:bank,mask:7,','kind:current,dir:e,alpha:00'} do
    assert(not parse('river['..bad..']'),bad)
end
local dup='river[mask:3,kind:bank,alpha:25]'
local fn,err,key=compile{format=10,rules={[bank(3)]=0,[dup]=1},lines={[bank(3)]=1,[dup]=2}}
assert(not fn and err=='duplicate_condition' and key==dup)
assert(not compile{format=9,rules=all})
local function provider(rules,opacity)
    return assert(compile{format=10,rules=rules or all,opacity=opacity or 128,layer=17})
end
local one={x1=15,y1=15,x2=15,y2=15,z=5}
local function harness(delta)
    local live={}
    return function(v,values)
        reads=0
        local up,removed=delta(v)
        local seen={}
        for _,id in ipairs(removed or {}) do
            assert(live[id] and not seen[id])
            live[id],seen[id]=nil,true
        end
        for _,t in ipairs(up or {}) do
            assert(not seen[t.id] and t.id:match('^r%d+$'))
            live[t.id],seen[t.id]=t,true
        end
        local count,rows=0,{}
        for id,t in pairs(live) do
            assert(t.layer==17 and t.atlas=='art' and t.opacity==110)
            assert(t.z==v.z and t.x==v.x1 and t.y==v.y1 and not rows[t.river_pass])
            local pass=t.index<10 and 0 or t.index<20 and 1 or 2
            assert(t.river_pass==pass and t.index==values[pass+1],tostring(t.index))
            rows[pass]=id
            count=count+1
        end
        for i=1,3 do assert((values[i]~=nil)==(rows[i-1]~=nil),'missing pass '..i) end
        assert(count<=3 and leaked==0)
        return rows,up,removed
    end
end
local step=harness(provider())
put(15,15,5,wet(2),shape.EMPTY,down)
put(15,15,4,filled,shape.RAMP_TOP)
put(15,15,3,wet(4),shape.EMPTY)
put(15,15,2,wet(6),shape.EMPTY)
put(15,15,1,filled,shape.EMPTY)
put(15,15,0,wet(3))
local ids=step(one,{9,14,35})
local _,add,del=step(one,{9,14,35})
assert(add==nil and del==nil)
-- Hidden breaks the column. Water farther down never extends the run.
put(15,15,3,hidden)
local same,changed=step(one,{9,11,35})
assert(#changed==1 and same[1]==ids[1])
put(15,15,4,hidden)
step(one,{9,nil,35})
put(15,15,4,filled)
put(15,15,5,filled,shape.EMPTY,east)
step(one,{3,nil,35})
put(15,15,5,filled,shape.WALL,down)
step(one,{9,11,35})
put(15,15,5,wet(3),shape.FLOOR,still)
step(one,{nil,nil,35})
block(15,15,5).flows={{pos={x=15,y=15,z=5},density=100,type=2}}
step(one,{nil,nil,35})
-- A revealed halo may extend past the viewport across a block boundary.
local sides={{15,14},{16,15},{15,16},{14,15}}
for m=0,15 do
    for i,p in ipairs(sides) do put(p[1],p[2],5,(m & (1<<(i-1)))~=0 and dry or filled) end
    step(one,{nil,nil,m>0 and 20+m or nil})
    assert(reads==3)
end
for _,name in ipairs{'FLOOR','WALL','FORTIFICATION','BOULDER','PEBBLES','RAMP','STAIR_UP','SAPLING','SHRUB'} do
    put(16,15,5,dry,shape[name])
    step(one,{nil,nil,35})
end
for _,name in ipairs{'RAMP_TOP','EMPTY','ENDLESS_PIT','TWIG','STAIR_DOWN'} do
    put(16,15,5,dry,shape[name])
    step(one,{nil,nil,33})
end
put(15,14,5,{flow_size=1,liquid_type=1,hidden=false})
put(14,15,5,hidden)
put(15,16,5,dry,5000)
step(one,{})
assert(leaked==0)
-- Active temporary direction overrides a permanent downward direction.
for i=0,7 do
    put(15,15,5,filled,shape.FLOOR,{temp_flow_timer=7,temp_dir=i,perm_flow_dir=8})
    step(one,{i+1})
end
for i=0,10 do
    put(15,15,5,wet(2),shape.FLOOR,{temp_flow_timer=0,temp_dir=1,perm_flow_dir=i})
    if i==8 then step(one,{9,11})
    elseif i==10 then step(one,{1})
    elseif i==0 or i==9 then step(one,{})
    else step(one,{i+1}) end
end
for _,f in ipairs{{},{perm_flow_dir=2},{temp_flow_timer=8,temp_dir=0,perm_flow_dir=1},
    {temp_flow_timer=1,temp_dir=8,perm_flow_dir=1},{temp_flow_timer=0,perm_flow_dir=15}} do
    put(15,15,5,wet(1),shape.FLOOR,f)
    step(one,{})
end
put(15,15,5,wet(1),shape.FLOOR,east)
df.tile_liquid_flow_dir=nil
step(one,{})
df.tile_liquid_flow_dir=permanent
step(one,{3})
bad=true
step(one,{})
bad=false
step(one,{3})
for _,d in ipairs{hidden,{hidden=false,flow_size=0},{hidden=0,flow_size=4,liquid_type=true},
    {hidden=0,flow_size=4},{flow_size=7,liquid_type=false},wet(8),wet(-1),wet(1.5)} do
    put(15,15,5,d,shape.EMPTY,down)
    step(one,{})
end
put(15,15,5,wet(5),shape.EMPTY,down)
step(one,{9,11})
local low={x1=15,x2=15,y1=15,y2=15,z=0}
put(15,15,0,filled,shape.FLOOR,down)
local changed,up,removed=step(low,{9,nil,35})
assert(#up==2 and #removed==2 and changed[0]~=ids[0])
step({x1=-1,x2=2,y1=0,y2=2,z=0},{})
assert(reads==0)
step({x1=0,x2=256,y1=0,y2=255,z=0},{})
assert(reads==0)
put(0,0,0,wet(1))
step({x1=0,x2=0,y1=0,y2=0,z=0},{nil,nil,26})
assert(reads==1)
put(256,255,0,wet(1))
step({x1=256,x2=256,y1=255,y2=255,z=0},{nil,nil,29})
assert(reads==2)
-- Dense 256x256 case. Preserve a rare bank, a drop and a downward marker.
local dense=provider()
local area={x1=0,x2=255,y1=0,y2=255,z=8}
put(100,100,8,filled,shape.FLOOR,down)
put(100,100,7,filled)
put(101,100,8,dry)
local rows,deleted=dense(area)
assert(#rows==8192 and #deleted==0)
local hit={}
for _,t in ipairs(rows) do
    if t.x==100 and t.y==100 then hit[t.river_pass]=t.index end
end
assert(hit[0]==9 and hit[1]==11 and hit[2]==22)
assert(dense(area)==nil)
area.x1,area.x2=1,256
rows,deleted=dense(area)
assert(#rows==#deleted and #rows>0 and #rows<256)
assert(leaked==0)
print(('PASS simulated river: 8 temporary and 11 permanent codes, 16 bank masks, 4 drop steps, hidden boundaries, 8192/65536 dense rows, %d replacements on pan'):format(#rows))
