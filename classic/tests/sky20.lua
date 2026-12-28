-- Simulated calendar and outdoor mask, real 12-byte Classic command stream.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local time,blocks,reads=0,{},0
local host={dimensions=function()return 256,256,2 end}
function host.tile_block(x,y)
    reads=reads+1
    return blocks[(x//16)*16+y//16]
end
local env=setmetatable({reqscript=function(k)
    if k:match('/hosts$') then return host end
    assert(k:match('/host%-time$'))
    return {year_tick=function()return time end}
end},{__index=_G})
assert(loadfile(dir..'/../sky.lua','t',env))()
local names={'dawn','day','dusk','night'}
local spec={format=10,layer=-2,rules={}}
for i,n in ipairs(names) do spec.rules['sky[kind:'..n..',alpha:100]']=i end
assert(env.parse('sky[kind:night]').alpha==48)
for _,body in ipairs{'','kind:night,','alpha:1','kind:Day','kind:rain','kind:day,alpha:0',
    'kind:day,alpha:256','kind:day,alpha:01','kind:day,alpha:1,alpha:2','kind:night,t:4'} do
    assert(not env.parse('sky['..body..']'),body)
end
local key='sky[kind:night]'
spec.rules[key]=42
assert(select(2,env.compile(spec))=='duplicate_condition')
spec.rules[key]=nil
local delta,_,_,_,tint=env.compile(spec)
local all={hidden=0,outside=1}
local function block(d)
    local a={}
    for i=0,15 do a[i]={};for j=0,15 do a[i][j]=d end end
    return {designation=a}
end
blocks[0]=block(all)
local v={x1=15,y1=15,x2=16,y2=16,z=1}
local live,layers={},{}
local updates=0
local function step()
    local up,down=delta(v)
    if up then
        for _,id in ipairs(down) do assert(live[id]);live[id]=nil end
        for _,r in ipairs(up) do live[r.id]=r end
        layers={}
        for _,r in pairs(live) do
            local k=r.layer+0.28125+r.sky_pass/32
            layers[k]=(layers[k] or '')..string.pack('<I2I2I2I2I2BB',37,10,8,12,r.index,2,255)
        end
        updates=updates+1
    end
    local pixels=assert(tint(layers))
    assert(tint(layers)==pixels)
    local result={}
    for k,p in pairs(pixels) do
        for i=1,#p,12 do
            local x,y,w,h,index,slot,a=string.unpack('<I2I2I2I2I2BB',p,i)
            assert(x==37 and y==10 and w==8 and h==12 and slot==2)
            result[index]=a
        end
    end
    return result,up,down
end
for t=0,2399 do
    time=t
    local a=step()
    local d=t%1200
    for i,span in ipairs{{250,350},{350,850},{850,950},{950,1450}} do
        local y=i==4 and d<275 and d+1200 or d
        local target=math.max(0,math.min(100,2*(25+y-span[1]),2*(25+span[2]-y)))
        assert((a[i] or 0)==target,('phase %d at tick %d'):format(i,t))
    end
end
assert(updates==17 and reads==9600)
assert(select(2,step())==nil)
-- Hide, shelter and re-expose in a single paused tick.
local col=blocks[0].designation[15]
for _,d in ipairs{{hidden=true,outside=true},{hidden=false,outside=false},{outside=true},{hidden=false}} do
    col[15]=d
    assert(next((step()))==nil)
end
col[15]=all
assert(step()[4]==100)
v.z=0
assert(#select(2,step())==1)
time=0/0
assert(next((step()))==nil)
time=1000
assert(step()[4]==100)
blocks[0]=nil
assert(next((step()))==nil)
-- Replacement strings containing '%' must preserve all 12 packet bytes.
local change,_,_,_,paint=env.compile{format=10,rules={['sky[kind:night,alpha:37]']=1}}
blocks[0]=block(all)
assert(change(v))
local p=string.rep(('%'):rep(11)..string.char(255),300)
assert(paint({[0.28125]=p})[0.28125]==('%'):rep(3600))
assert(select(2,paint({[0.28125]='x'}))=='sky_mask')
-- No partial tint on very large views, single phase if a blend cannot fit.
for i=0,255 do blocks[i]=blocks[0] end
v.x1,v.x2,v.y1,v.y2=0,255,0,127
time=250
local many=assert(env.compile(spec))
local up=assert(many(v))
assert(#up==32768 and up[1].index==1)
v.y2=128
local a,b=many(v)
assert(#a==0 and #b==32768)
assert(many(v)==nil)
print('PASS 2400 simulated sky ticks, 17 geometry updates, crossfade and midnight, exposure, alpha 37, 32768 fallback')
