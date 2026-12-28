-- Lua wrapper checks for paged atlas imports. Decoder responses here are
-- test fixtures. The native SDL / Lua ABI has an independent check.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local p=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../pigment.lua','t',p))()
local function header(w,h)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w,h)..('\0'):rep(33)
end
local bytes=header(1536,2048)
local calls=0
local driver={grid=function(data,c,r,first,n,span)
    calls=calls+1
    assert(data==bytes and c==256 and r==256)
    local stamps={}
    for i=0,n-1 do
        local index=first+(span and i//span*c+i%span or i)
        stamps[#stamps+1]=string.pack('>I2I2',index,0xffc0):rep(96)
    end
    return table.concat(stamps)
end}
local function check(first,n,span,indices)
    local pixels=assert(p.grid(bytes,driver,256,256,first,n,span))
    assert(#pixels==384*n)
    for i,index in ipairs(indices) do
        assert(string.unpack('>I2',pixels,(i-1)*384+1)==index)
    end
end
check(0,1,nil,{0})
check(254,4,nil,{254,255,256,257})
check(65535,1,1,{65535})
check(5,6,3,{5,6,7,261,262,263})
check(63736,64,8,{63736,63737,63738,63739,63740,63741,63742,63743,63992})
local function reject(err,...)
    local value,why=p.grid(...)
    assert(not value and why==err,tostring(why))
end
for _,args in ipairs{{0,1,0,1},{1,0,0,1},{1,1,-1,1},{1,1,0,0},{1,1,0,2},{256,256,0,65},
    {256,256,65535,2},{512,256,0,1},{2048,1,0,1},{1,1024,0,1,0},{5,1,0,1},{1,7,0,1},
    {256,256,0,1,2},{256,256,255,2,2},{256,256,65280,2,1},{256,256,0,5,2},{},
    {1,1,0,1,0},{'1',1,0,1},{true,1,0,1},{1,1/0,0,1},{1,1,0/0,1},{1,1,0,0.1},{1,1,0,1,false}} do
    reject('invalid_grid',bytes,driver,table.unpack(args))
end
reject('invalid_png','bad',driver,1,1,0,1)
reject('png_limit',header(2049,1),driver,1,1,0,1)
reject('png_unavailable',bytes,{rgba=function()error('wrong API')end},1,1,0,1)
assert(calls==5)
for _,fn in ipairs{
    function()return ('x'):rep(384)end,
    function()return ('x'):rep(769)end,
    function()return nil,'unknown' end,
    function()error('driver')end
} do reject('png_decode',bytes,{grid=fn},2,1,0,2) end
for _,reason in ipairs{'invalid_png','png_limit','invalid_grid'} do
    reject(reason,bytes,{grid=function()return nil,reason end},1,1,0,1)
end
print('PASS pigment44 simulated pages, strided crops, invalid geometry and decoder isolation')
