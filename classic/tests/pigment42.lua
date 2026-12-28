-- Offline, Lua 5.3. The sampler here is an ABI fixture, not SDL or game evidence.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function module(file,env)
    env=setmetatable(env or {},{__index=_G})
    assert(loadfile(dir..'/../'..file..'.lua','t',env))()
    return env
end
local atlas=module('brush-atlas')
local p=module('pigment',{reqscript=function(name)
    assert(name=='internal/anvilweave/ascii-v1/brush-atlas')
    return atlas
end})
local function fixture(w,h)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w,h)..('\0'):rep(33)
end
local src=fixture(8,12)
local tile=('\255\32\90\128\128\129\130\0'):rep(48)
local calls=0
local driver={rgba=function(bytes)
    calls=calls+1
    assert(bytes==src)
    return tile
end}
local function reject(expected,fn,...)
    local value,err=fn(...)
    assert(not value and err==expected,tostring(err))
end
for _,bad in ipairs{false,{},42,'',src:sub(1,56),'x'..src:sub(2)} do
    reject('invalid_png',p.import,bad,driver)
end
for _,bad in ipairs{fixture(0,1),fixture(8,0),fixture(2049,12),fixture(1,2049),src..('0'):rep(8388608)} do
    reject('png_limit',p.import,bad,driver)
end
assert(calls==0)
reject('png_unavailable',p.import,src)
reject('png_unavailable',p.import,src,{})
reject('invalid_png',p.import,src,{rgba=function()return nil,'invalid_png' end})
reject('png_decode',p.import,src,{rgba=function()error('inaccessible') end})
reject('png_decode',p.import,src,{rgba=function()return tile..'x' end})
assert(p.import(src,driver)==tile and calls==1)
reject('invalid_pixels',p.tint,src,'vault')
reject('invalid_theme',p.tint,tile,'unknown')
local touched={}
for _,theme in ipairs{'ember','frost','grove','vault'} do
    local result=assert(p.tint(tile,theme))
    assert(not touched[result] and #result==384)
    touched[result]=true
    assert(result:sub(4,8)==tile:sub(4,8))
    local prev=0
    for x=0,255 do
        local input=string.char(x,x,x,255-x%255)
        local r,g,b,a=p.tint(input:rep(96),theme):byte(1,4)
        local level=(30*r+59*g+11*b+50)//100
        assert(level>=prev and math.abs(level-x)<=1 and a==255-x%255)
        prev=level
        local index=p.nearest(r,g,b)
        assert(index>=0 and index<=15 and index%1==0)
    end
end
assert(p.nearest(0,0,0)==0 and p.nearest(255,255,255)==15)
assert(p.nearest(32,125,241)==1 and p.nearest(255,17,58)==4)
print('PASS pigment42 simulated PNG guard, decoder fallback, four tints x 256 lightness levels, alpha and GUI quantization')
