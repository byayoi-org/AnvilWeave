-- Run from the repository root with Lua 5.3.
local codec=assert(loadfile('sdk/client-state.lua','t'))()
local encode,decode=codec.encode,codec.decode
local function rejects(fn,input,why)
    local ok,err=pcall(fn,input)
    assert(not ok, 'unexpectedly accepted invalid client state')
    if why then assert(tostring(err):find(why,1,true),err) end
end

local binary='\0\255\r\nreturn os.exit(1)'
local shared={false, true, '', binary}
local sites={A={[-3]=math.mininteger, [1.25]=math.maxinteger, [1]=1.0,
    ['1']=-0.0, ['a\0']=shared, a=shared}, B={x=1/3, y={}}}
local bytes=encode(sites)
local copy=decode(bytes)
assert(copy.A[-3]==math.mininteger and copy.A[1.25]==math.maxinteger)
assert(math.type(copy.A[1])=='float' and copy.A[1]==1 and math.type(copy.A[-3])=='integer')
assert(1/copy.A['1']==-math.huge and copy.B.x==1/3 and next(copy.B.y)==nil)
assert(copy.A.a[1]==false and copy.A.a[2]==true and copy.A.a[3]=='' and copy.A.a[4]==binary)
assert(copy.A.a~=copy.A['a\0'] and encode(copy)==bytes)
assert(encode{B={y={},x=1/3}, A={a=shared, ['a\0']=shared, ['1']=-0.0,
    [1]=1.0, [1.25]=math.maxinteger, [-3]=math.mininteger}}==bytes)

for n=0,#bytes-1 do rejects(decode,bytes:sub(1,n)) end
rejects(decode,bytes..'x','trailing')
rejects(decode,'return {}','header')
rejects(encode,{A={}})
rejects(encode,{A={},B={},C={}})
local cycle={}
cycle.self=cycle
for _,bad in ipairs{cycle, setmetatable({},{__metatable=false}), {[true]=1}, {[{}]=1},
        {[math.huge]=1}, {print}, {math.huge}, {-math.huge}, {0/0}} do
    rejects(encode,{A=bad,B={}})
end

local header='AWCS\1'
local function map(n) return 'm'..string.pack('<I4',n) end
local key='s'..string.pack('<s4','k')
assert(encode{A={},B={}}==header..map(0)..map(0))
local function invalid(a,why) rejects(decode,header..a..map(0),why) end
invalid('T','sites')
invalid('x','tag')
invalid(map(0xffffffff),'truncated')
invalid(map(1)..'T'..key,'key')
invalid(map(1)..key..'s'..string.pack('<I4',0xffffffff))
invalid(map(2)..key..'F'..key..'T','duplicate')
invalid(map(2)..'i'..string.pack('<i8',1)..'F'..'d'..string.pack('<d',1.0)..'T','duplicate')
for _,n in ipairs{math.huge,-math.huge,0/0} do
    local bad='d'..string.pack('<d',n)
    invalid(map(1)..key..bad,'non-finite')
    invalid(map(1)..bad..'T','non-finite')
end

local nested={}
for i=2,64 do nested={k=nested} end
local deep=encode{A=nested,B={}}
assert(encode(decode(deep))==deep)
rejects(encode,{A={k=nested},B={}},'deeply')
invalid((map(1)..key):rep(64)..map(0),'deeply')
local limit=4*1024*1024
local data={A={text=''},B={}}
data.A.text=('z'):rep(limit-#encode(data))
local full=encode(data)
assert(#full==limit and decode(full).A.text==data.A.text)
data.B.extra=true
rejects(encode,data,'4 MiB')
rejects(decode,full..'x','4 MiB')
print('PASS client state round trip, malformed data, depth and size limits')
