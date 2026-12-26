-- Test the rectangular palette independently of DFHack and GPU state.
local base=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local now=0
local function script(name)
    local env=setmetatable({reqscript=function(path)
        assert(path=='internal/anvilweave/host-time')
        return {tick=function() return now end}
    end},{__index=_G})
    assert(loadfile(base..name..'.lua','t',env))()
    return env
end
local m,p=script('manifest'),script('patterns')
local function header(x,y)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',x,y)..string.rep('\0',9)
end
local function parse(text) return m.parse(text,'test') end
local function ok(text)
    local r,e,d=parse(text)
    assert(r,d or e)
    return r
end
local function reject(text,code)
    local r,e=parse(text)
    assert(r==nil and e==code,tostring(e))
end
reject('format=4\nbuilding.Workshop[size:3x3,state:idle]=0','format_required')
for _,v in ipairs{'stage:1,stage:2','size:3x3','sub:Workshop','foo',',state:idle','state:idle,'} do
    reject('format=5\nbuilding.any[size:3x3,'..v..']=1','invalid_condition')
end
for _,k in ipairs{'water[repeat:3x2]','building.Furnace[size:3x2]'} do
    reject('format=5\n'..k..'=0|1','invalid_index')
    -- Every frame, not just the starting cell, must fit both axes.
    for i=1,64 do
        for _,invalid in ipairs{30,352} do
            local frames={}
            for j=1,64 do frames[j]=j==i and invalid or 0 end
            local spec=ok(k..'='..table.concat(frames,',')..'@8\nformat=5\ntile=1')
            local r,e,d=m.check_image(spec,header(32,12))
            assert(not r and e=='rectangle_bounds' and d:find('line 1',1,true))
        end
    end
end
local manifest=ok([[
building.Workshop[subtype:Custom.SOAP_MAKER,material:INORGANIC.BASALT,size:3x3]=0,3@4
format=5
tile=1]])
assert(manifest.rectangle_animations==1 and manifest.building_conditions==1)
local spec=ok([[
tile=1
water[repeat:32x32]=0,57568,32@4
water[repeat:32x32,plane:1]=0,32@8
floor[repeat:32x32]=57568
wall=0,65535@4
open=65535|1
format=5]])
assert(m.check_image(spec,header(256,256))==65536)
local ids,wrap,track=p.prepare(spec,spec.rules)
assert(track.size==3074)
local calls=0
local function paint()
    calls=calls+1
    local result={}
    for _,k in ipairs{'water[repeat:32x32]','water[repeat:32x32,plane:1]','floor[repeat:32x32]'} do
        for y=0,31 do for x=0,31 do result[#result+1]={index=ids[k]+y*256+x} end end
    end
    return result,{'obsolete'}
end
local rows,removed=wrap(paint)()
assert(removed[1]=='obsolete')
local bytes={}
for i,t in ipairs(rows) do bytes[i]=string.pack('<I4I4I2BB',i,128,t.index,3,194) end
local scene={layers={[1]=table.concat(bytes)}}
local checks=0
for _,tick in ipairs{0,3,4,5,7,8,9,12,16,3,0,3000000000} do
    now=tick
    local output=track.apply(scene)[1]
    local frames={({0,57568,32})[(tick//4)%3+1]}
    frames[2],frames[3]=tick//8%2*32,57568
    for j=0,3071 do
        local a,b,tile,slot,alpha=string.unpack('<I4I4I2BB',output,12*j+1)
        assert(a==j+1 and b==128 and slot==3 and alpha==194)
        assert(tile==frames[j//1024+1]+(j//32%32)*256+j%32)
        checks=checks+1
    end
    assert(track.apply(scene)[1]==output)
end
assert(calls==1 and checks==36864)
local function load(n,steps)
    local manifest={'tile=1','format=5'}
    for i=1,n do
        manifest[#manifest+1]='building.Workshop[size:32x32,stage:'..i..']='..('0,'):rep(steps-1)..'32@4'
    end
    local config=ok(table.concat(manifest,'\n'))
    assert(m.check_image(config,header(256,256)))
    return p.prepare(config,config.rules)
end
local _,_,limit=load(64,16)
assert(limit.size==65536)
local a,b=load(65,2)
assert(not a and b=='palette_capacity')
a,b=load(17,64)
assert(not a and b=='animation_capacity')
print('PASS 256 rectangle bounds, 36864 full-size animation cells, late format, clock rewind, slot limits and budget')
