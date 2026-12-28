-- Stock Lua verification only. No writes to weather or game objects.
local path=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local frame,reads=0,0
local W,H=41,39
local blocks={}
local weather={None=0,Rain=1,Snow=2}
local df={global={},weather_type=weather}
local function forecast(kind)
    local field={}
    for i=0,4 do
        field[i]={}
        for j=0,4 do
            field[i][j]=kind or (i+2*j)%3
        end
    end
    df.global.current_weather=field
end
local function field()
    for i=0,(W-1)//16 do
        for j=0,(H-1)//16 do
            local d={}
            for k=0,15 do
                d[k]={}
                for l=0,15 do d[k][l]={outside=true,hidden=false} end
            end
            blocks[i*4096+j]={designation=d}
        end
    end
end
local function block(x,y)return blocks[x//16*4096+y//16] end
local function flags(x,y)return block(x,y).designation[x%16][y%16] end
local host={
    tile_block=function(x,y,z)
        assert(x>=0 and y>=0 and x<W and y<H and z>=0 and z<4)
        reads=reads+1
        return block(x,y)
    end,
    dimensions=function()return W,H,4 end,
}
local modules={hosts=host,['host-time']={tick=function()return frame end}}
for _,name in ipairs{'weather','patterns','manifest'} do
    local m=setmetatable({df=df,reqscript=function(k)return assert(modules[k:match('([^/]+)$')])end},{__index=_G})
    assert(loadfile(path..name..'.lua','t',m))()
    modules[name]=m
end
local parse,compile=modules.weather.parse,modules.weather.compile
for _,bad in ipairs{'weather','weather[]','weather[kind:snow,]','weather[kind:snow,kind:rain]',
    'weather[kind:rain,density:0]','weather[kind:rain,density:101]','weather[kind:snow,wind:-3]',
    'weather[kind:snow,wind:1.5]','weather[kind:rain,life:0]','weather[kind:rain,life:1]',
    'weather[kind:rain,life:02]','weather[kind:rain,life:17]','weather[kind:rain,delay:-1]',
    'weather[kind:snow,life:16,delay:1]','weather[kind:snow,alpha:0]','weather[kind:snow,alpha:256]',
    'weather[kind:snow,track:0]','weather[kind:snow,track:5]','weather[kind:rain,wind:0,wind:0]',
    'weather[kind:rain,x:1]','weather[wind:0]','weather[kind:mist]','weather[kind:Rain]'} do
    assert(not parse(bad),bad)
end
local rain='weather[kind:rain]'
local r=parse(rain)
assert(r.kind=='rain' and r.density==12 and r.wind==0 and r.delay==0 and r.track==1 and r.life==8 and r.alpha==180)
assert(parse('weather[kind:snow,wind:-2,life:2,delay:14,track:4,density:100,alpha:255]'))
local duplicate='weather[kind:rain,wind:2,track:1]'
local fn,err,key=compile{format=10,rules={[rain]=0,[duplicate]=1},lines={[rain]=1,[duplicate]=2}}
assert(not fn and err=='duplicate_condition' and key==duplicate)
assert(not compile{format=9,rules={[rain]=1}})
local function run(rules,opacity,effects)
    local spec={id='sky',layer=42,rules=rules,format=10,opacity=opacity or 255,effects=effects or {}}
    local selectors,wrap=modules.patterns.prepare(spec,rules)
    spec.rules=selectors
    local delta=assert(compile(spec))
    if wrap then delta=wrap(delta) end
    local live={}
    return function(view)
        reads=0
        local add,remove=delta(view)
        local used={}
        for _,id in ipairs(remove or {}) do
            assert(live[id] and not used[id])
            live[id]=nil
            used[id]=true
        end
        for _,a in ipairs(add or {}) do
            assert(not used[a.id] and #a.id<=64 and a.id:match('^[%w_.%-]+$'))
            assert(a.x>=view.x1 and a.x<=view.x2 and a.y>=view.y1 and a.y<=view.y2 and a.z==view.z)
            assert(a.fx_track>=1 and a.fx_track<=4 and a.layer==42 and a.atlas=='art')
            assert(a.dx>=-8 and a.dx<8 and a.dy>=-8 and a.dy<8 and a.cut>=0 and a.cut<=7)
            used[a.id]=true
            live[a.id]=a
        end
        local list={}
        for _,a in pairs(live)do list[#list+1]=a end
        assert(#list<=2048)
        return list,add,remove
    end
end

local v={x1=0,x2=W-1,y1=0,y2=H-1,z=3}
local f1='weather[kind:rain,density:48,wind:2,life:8]'
local f2='weather[kind:rain,density:21,track:2,wind:-2,life:8,delay:4,alpha:255]'
local f3='weather[kind:snow,density:50,wind:-1,life:12,alpha:128]'
local manifest='format=10\n'..f1..'=2\n'..f2..'=3\n'..f3..'=4'
local spec=assert(modules.manifest.parse(manifest,'rainfall'))
assert(spec.weather==3 and spec.fx_tracks==2 and spec.rules[f2]==3)
local _,why=modules.manifest.parse('format=9\n'..f2..'=0','rainfall')
assert(why=='format_required')
_,why=modules.manifest.parse('format=10\nweather[kind:rain,wind:-3]=0','rainfall')
assert(why=='invalid_condition')
_,why=modules.manifest.parse('tile=1024\n'..manifest,'rainfall')
assert(why=='range')
local mixed=run(spec.rules,128)
local q={
    {kind=1,density=48,wind=2,life=8,start=0,index=2,alpha=90,track=1},
    {kind=1,density=21,wind=-2,life=8,start=4,index=3,alpha=128,track=2},
    {kind=2,density=50,wind=-1,life=12,start=0,index=4,alpha=64,track=1}}
local function sky(x,y,k)
    if x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return false end
    local d=flags(x,y)
    return df.global.current_weather[math.floor(5*x/W)][math.floor(5*y/H)]==k
        and (d.outside==1 or d.outside==true) and (d.hidden==false or d.hidden==0)
end
local function signature(index,x,y,cut,alpha,track)
    return table.concat({index,x,y,cut,alpha,track},',')
end
local measured,crossed,clipped=0,0,0
local function check()
    local actual=mixed(v)
    local count={}
    for _,a in ipairs(actual) do
        local s=signature(a.index,16*a.x+a.dx,16*a.y+a.dy,a.cut,a.opacity,a.fx_track)
        count[s]=(count[s] or 0)+1
    end
    assert(reads<=9)
    for y=v.y1,v.y2 do
        for x=v.x1,v.x2 do
            local hash=((73856093*x)~(19349663*y)~(83492791*v.z))%2147483648
            for _,p in ipairs(q) do
                local a=(frame+math.floor(hash/100))%12-p.start
                if a>=0 and a<p.life and hash%100<p.density and sky(x,y,p.kind) then
                    local u=a/p.life
                    local snow=p.kind==2
                    local px=x*16+math.floor(.5+16*p.wind*u+(snow and 8*math.sin(2*math.pi*u) or 0))
                    local py=y*16+math.floor(.5+(snow and 32 or 48)*u)
                    local tx,ty=math.floor(px/16+.5),math.floor(py/16+.5)
                    if sky(tx,ty,p.kind) then
                        local dx,dy=px-tx*16,py-ty*16
                        local nx,ny=tx+(dx<0 and -1 or 1),ty+(dy<0 and -1 or 1)
                        local xok=dx~=0 and sky(nx,ty,p.kind)
                        local yok=dy~=0 and sky(tx,ny,p.kind)
                        local mask=0
                        if not xok then mask=mask+1 end
                        if not yok then mask=mask+2 end
                        if not (xok and yok and sky(nx,ny,p.kind)) then mask=mask+4 end
                        local s=signature(p.index,px,py,mask,p.alpha,p.track)
                        assert(count[s] and count[s]>0,s)
                        count[s]=count[s]-1
                        measured=measured+1
                        if tx~=x or ty~=y then crossed=crossed+1 end
                        if dx~=0 and not xok or dy~=0 and not yok then clipped=clipped+1 end
                    end
                end
            end
        end
    end
    for _,n in pairs(count)do assert(n==0) end
    local same,add,remove=mixed(v)
    assert(#actual==#same and not add and not remove)
end

field()
forecast()
for x=0,W-1 do
    flags(x,15).hidden=true
    flags(x,17).outside=false
    flags(x,18).outside=nil
    flags(x,19).hidden=nil
    flags(x,20).outside=1
    flags(x,20).hidden=0
end
for i=0,23 do frame=i;check() end
for z=1,3 do
    v.z=z;v.x1=v.x1+1;v.y2=v.y2-2;check()
end
frame=0;check()
forecast(2);check()
forecast(1);check()
field();check()
assert(measured>5000 and crossed>1000 and clipped>10)
forecast(0)
assert(#mixed(v)==0 and reads==0)
forecast(1)
assert(#mixed(v)>0)
df.global.current_weather=nil
assert(#mixed(v)==0 and reads==0)
forecast(2)
df.weather_type=nil
assert(#mixed(v)==0 and reads==0)
df.weather_type=weather
assert(#mixed(v)>0)
frame=nil
assert(#mixed(v)==0 and reads==0)
frame=4
assert(#mixed(v)>0)
local old=host.tile_block
host.tile_block=function()error('unavailable') end
assert(#mixed(v)==0)
host.tile_block=old
check()

-- Mixed animated and random artwork must not mutate retained selectors.
forecast(1)
local art=run({[f1]=0,[f2]=2},255,{[f1]={frames={0,1}},[f2]={frames={2,3},ticks=1}})
local original=art(v)
assert(#original>0)
local paused,adds,drops=art(v)
assert(#paused==#original and not adds and not drops)
local empty=run({[f1]=1},0)
assert(#empty(v)==0 and reads==0)
W,H=256,256
field()
local dense=run({['weather[kind:rain,density:100,wind:2]']=3})
v.x1,v.y1,v.x2,v.y2=0,0,W-1,H-1
local many=dense(v)
assert(#many==2048 and reads<=256)
local quads={}
for _,p in ipairs(many)do quads[(p.x//128)*2+p.y//128]=true end
assert(quads[0] and quads[1] and quads[2] and quads[3])
W,v.x2=257,256
assert(#dense(v)==0 and reads==0)
print(('PASS %d simulated weather sprites, %d cell crossings, %d clipped edges, time layers, mixed sectors, budgets, paused deltas'):format(measured,crossed,clipped))
