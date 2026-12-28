-- Stock Lua only. Fixture flags and events are not an in-game sample.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks,reads,frame={},0,0
local dry={hidden=0,flow_size=0}
local wet={hidden=false,flow_size=7,liquid_type=false}
local df={
    flow_type={Steam=1,Mist=2,[2]='Mist',MagmaMist=4},
    builtin_mats={WATER=6},matter_state={Powder=3},
    block_square_event_type={material_spatter=7},
}
local function block(x,y,z)
    assert(x>=0 and x<=256 and y>=0 and y<=255 and z>=0 and z<8)
    reads=reads+1
    local k=z*65536+(x//16)*256+y//16
    if not blocks[k] then
        local t={designation={},flows={},block_events={}}
        for i=0,15 do
            t.designation[i]={}
            for j=0,15 do t.designation[i][j]=z==2 and wet or dry end
        end
        blocks[k]=t
    end
    return blocks[k]
end
local host={tile_block=block,dimensions=function()return 257,256,8 end}
local modules={hosts=host,['host-time']={tick=function()return frame end}}
for _,name in ipairs{'surface','manifest','patterns'} do
    local env=setmetatable({df=df,reqscript=function(key)
        return assert(modules[key:match('([^/]+)$')])
    end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    modules[name]=env
end
local parse,compile=modules.surface.parse,modules.surface.compile
local water,magma='surface[kind:water]','surface[kind:magma,alpha:255]'
local puddle,mist,snow='surface[kind:puddle]','surface[kind:waterfall]','surface[alpha:1,kind:snow]'
local all={[water]=0,[magma]=1,[puddle]=2,[mist]=3,[snow]=4}
for _,bad in ipairs{'surface','surface[]','surface[kind:Water]','surface[kind:rain]',
    'surface[kind:mist]','surface[kind:water,]','surface[kind:water,kind:water]',
    'surface[alpha:1]','surface[kind:snow,x:2]','surface[kind:water,alpha:0]',
    'surface[kind:puddle,alpha:01]','surface[kind:snow,alpha:256]','surface[kind:snow,alpha:1,alpha:1]'} do
    assert(not parse(bad),bad)
end
assert(parse(water).alpha==180 and parse(magma).alpha==255 and parse(snow).alpha==1)
local dup='surface[kind:water,alpha:12]'
local fn,err,key=compile{format=10,rules={[water]=1,[dup]=1},lines={[water]=1,[dup]=2}}
assert(not fn and err=='duplicate_condition' and key==dup)
assert(not compile{format=9,rules=all})
local function read(fmt,body)
    return modules.manifest.parse('format='..fmt..'\n'..body,'ripples')
end
local _,why=read(9,water..'=0')
assert(why=='format_required')
_,why=read(10,'surface[kind:moon]=0')
assert(why=='invalid_condition')
local pack=assert(read(10,water..'=0,1@2\n'..magma..'=2|3\n'..snow..'=4'))
assert(pack.surface==3 and pack.animations==1 and pack.variants==1)

local function put(x,y,z,n,t,hidden)
    block(x,y,z).designation[x%16][y%16]={hidden=hidden,liquid_type=t,flow_size=n}
end
local function spray(x,y,z,kind,density,dead)
    return {pos={x=x,y=y,z=z},type=kind,flags={DEAD=dead},density=density}
end
local function event(i,j,amount,material,state)
    return {getType=function()return 7 end,mat_type=material,mat_state=state,amount={[i]={[j]=amount}}}
end
local function provider(rules,opacity)
    return assert(compile{format=10,rules=rules,layer=5,opacity=opacity or 128})
end
local function check(delta)
    local live={}
    return function(v,count,added,removed)
        reads=0
        local add,drop=delta(v)
        if added then assert(#(add or {})==added) end
        if removed then assert(#(drop or {})==removed) end
        if added==0 and removed==0 then assert(not add and not drop) end
        local ids={}
        for _,id in ipairs(drop or {}) do
            assert(live[id] and not ids[id])
            live[id],ids[id]=nil,true
        end
        for _,row in ipairs(add or {}) do
            assert(not ids[row.id] and row.id:match('^s%d+$'))
            ids[row.id],live[row.id]=true,row
        end
        local found,map=0,{}
        for _,t in pairs(live) do
            assert(t.x>=v.x1 and t.x<=v.x2 and t.y>=v.y1 and t.y<=v.y2 and t.z==v.z)
            assert(t.layer==5 and t.atlas=='art' and t.opacity>0)
            local n=t.x*256+t.y
            assert(not map[n])
            map[n],found=t,found+1
        end
        assert(found==count,('expected %d, got %d'):format(count,found))
        return map,#(add or {}),#(drop or {})
    end
end
local v={x1=14,y1=1,x2=23,y2=9,z=1}
put(14,2,1,1,false,false)
put(15,2,1,2,0,0)
put(16,2,1,1,1,0)
put(17,2,1,7,true,false)
put(18,2,1,8,false,false)
put(19,2,1,4,nil,false)
put(20,2,1,4,false,nil)
put(21,2,1,4,false,true)
put(22,2,1,4.5,false,false)
put(13,2,1,4,false,false)
local b=block(16,2,1)
b.block_events={event(2,3,1,6,3),event(3,3,255,5,3),event(4,3,255,6,0),
    event(5,3,0,6,3),event(1,2,100,6,3),event(5,2,100,6,3)}
b.flows={spray(16,2,1,2,0,false),spray(17,2,1,2,3,true),spray(18,4,1,1,100,false),
    spray(19,4,1,4,100,0),spray(20,4,1,2,99,nil),spray(21,2,1,2,99,false),
    spray(22,4,0,2,99,false),spray(15,2,1,2,99,false),spray(23,2,1,2,9,0),
    spray(23,2,1,2,10,false),spray(23,3,1,2,nil,false)}
local step=check(provider(all))
local m=step(v,6,6,0)
assert(reads==2 and m[14*256+2].index==2 and m[15*256+2].index==0)
assert(m[16*256+2].index==1 and m[17*256+2].opacity==128)
assert(m[18*256+3].index==4 and m[18*256+3].opacity==1 and m[23*256+2].index==3)
assert(m[15*256+2].opacity==90)
step(v,6,0,0)
assert(check(provider({[water]=0}))(v,2)[14*256+2].index==0)
check(provider(all,0))(v,0,0,0)
assert(reads==0)
put(14,2,1,7,0,false)
put(17,2,1,0,false,false)
put(16,2,1,1,1,true)
b.flows[1].density=1
m=step(v,5,2,1)
assert(m[14*256+2].index==0 and m[17*256+2].index==4 and not m[16*256+2])
df.flow_type[2],df.matter_state.Powder='Smoke',nil
step(v,2,0,3)
df.flow_type[2],df.matter_state.Powder='Mist',3
step(v,5,3,0)
local flows,events=b.flows,b.block_events
local giant=setmetatable({},{__len=function()return 8193 end,__ipairs=function()error('oversize') end})
b.flows,b.block_events=giant,giant
step(v,2,0,3)
b.flows,b.block_events=flows,events
step(v,5,3,0)
host.tile_block=function(x,y,z)if x>=16 then error('missing') end return block(x,y,z) end
step(v,0,0,5)
host.tile_block=block
step(v,5,5,0)
v.z=7
step(v,0,0,5)
v.z=1
step(v,5,5,0)

-- Existing palette adapter animates retained cells without new surface edits.
put(17,2,1,2,1,false)
local selected,wrap,track=modules.patterns.prepare(pack,pack.rules)
local anim=check(wrap(provider(selected)))
local first=anim(v,4)
local index=first[15*256+2].index
local scene={layers={[1]=string.rep('\0',8)..string.pack('<I2',index)..'\0\0'}}
assert(string.unpack('<I2',track.apply(scene)[1],9)==0)
frame=2
anim(v,4,0,0)
assert(string.unpack('<I2',track.apply(scene)[1],9)==1)

-- A 256 x 256 flooded viewport must not erase sparse environmental cues.
v={x1=0,y1=0,x2=255,y2=255,z=2}
put(12,3,2,1,0,false)
put(44,32,2,6,1,false)
put(212,151,2,0,0,false)
block(212,151,2).block_events={event(4,7,3,6,3)}
block(25,22,2).flows={spray(25,22,2,2,7,false)}
local dense=check(provider(all))
local many=dense(v,8192,8192,0)
assert(reads==256 and many[12*256+3].index==2 and many[44*256+32].index==1)
assert(many[212*256+151].index==4 and many[25*256+22].index==3)
local bins={}
for _,t in pairs(many) do
    local k=(t.x//64)*4+t.y//64
    bins[k]=(bins[k] or 0)+1
end
for i=0,15 do assert(bins[i]>350 and bins[i]<700) end
dense(v,8192,0,0)
v.x1,v.x2=1,256
local _,shifted,dropped=dense(v,8192)
assert(shifted==dropped and shifted>0 and shifted<128)
v.x1=0
dense(v,0,0,8192)
assert(reads==0)
print(('PASS simulated liquid, mist and snow deltas, occlusion, invalid cues, animation, 8192/65536 rows, %d replacements on pan'):format(shifted))
