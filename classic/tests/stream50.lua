-- Standalone Lua 5.3. Optional arguments: DFHack json/internal.lua and
-- a project file, for a field-by-field comparison with the host decoder.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local stream=setmetatable({require=function()error('unexpected dependency')end},{__index=_G})
assert(loadfile(dir..'/../stream.lua','t',stream))()
local limit=8388608
local function reader(s,step)
    local i=1
    return function(n)
        assert(n>0 and n<=8192)
        if i>#s then return end
        local piece=s:sub(i,i+math.min(n,step or n)-1)
        i=i+#piece
        return piece
    end
end
local function same(a,b)
    if type(a)~='table' then assert(a==b);return end
    assert(type(b)=='table')
    for k,v in pairs(a) do same(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function check(s,want,step)
    local doc,why,raw=stream.decode(s)
    assert(why==nil and raw==s)
    same(want,doc)
    doc,why,raw=stream.read(reader(s,step or 1),#s)
    assert(why==nil and raw==s)
    same(want,doc)
end
local function bad(doc,why,raw)
    assert(doc==nil and why=='invalid_project' and raw==nil)
end
local function reject(s)
    bad(stream.decode(s))
    bad(stream.read(reader(s,7),limit))
end
check(' \r\n{ "a" : [ ] , "b": {} } \t\n',{a={},b={}})
check('[true,false,-3,0,1.5,-0.05e+02,7E-1]',{true,false,-3,0,1.5,-5,0.7})
check([=[{"\u0061":"\\\"\/\b\f\n\r\t\u0000"}]=],{a='\\"/\b\f\n\r\t\0'})
local glyphs=utf8.char(0x80,0x754c,0x1f340,0x10ffff)
check('["'..glyphs..[=[","\u0080\u754c\ud83c\udf40\udbff\udfff"]]=],{glyphs,glyphs})
for c=0,127 do
    local s='["'..string.char(c)..'"]'
    if c<32 or c==34 or c==92 then reject(s) else check(s,{string.char(c)}) end
end
for _,s in ipairs{
    '',' ', '{','[','{}{}','[]true','{} x','{}\0','\v{}','\f[]','{"x":1,}','[1,]',
    '{"x":false,"\\u0078":true}','{1:0}','{"x"1}','[0 0]','{"unknown":null}',
    '[null]','[[[]]',']','[truee]','[False]','[Infinity]','[NaN]','[1e999]',
    '[0x10]','[-]','[+2]','[.5]','[1.]','[1e]','[1e+]','[-01]','[00]','[1.2.3]',
    '["\\x00"]','["\\u0z00"]','["\\uD800"]','["\\udc00"]','["\\ud800\\u0041"]',
    '["\xc0\x80"]','["\xe0\x80\x80"]','["\xed\xa0\x80"]','["\xf4\x90\x80\x80"]',
    '["\x80"]','["\xe2\x82"]','["\xf0"]',('['):rep(128)..(']'):rep(128),
    '['..('1'):rep(129)..']','{'..'"'..('x'):rep(257)..'":true}',
} do reject(s) end
bad(stream.decode(nil))
bad(stream.read(function()return '' end,limit))
bad(stream.read(function()return 1 end,limit))
bad(stream.read(function(n)return (' '):rep(n+1) end,limit))
bad(stream.read(function()error('failed read') end,limit))
local first=true
bad(stream.read(function()
    if first then first=false;return '{}' end
    return nil,'failed read'
end,limit))
bad(stream.read(reader('{} '),2))
bad(stream.read(reader('{} '),2,nil,2))
bad(stream.read(reader('{}'),-1))
-- Force block boundaries inside numbers, literals, raw UTF-8 and escapes.
local edge='[false,true,-1.3e-04,"'..glyphs..'\\n\\u754c\\ud83c\\udf40"]'
local expected={false,true,-1.3e-4,glyphs..'\n'..utf8.char(0x754c,0x1f340)}
for cut=1,#edge do
    local pad=(' '):rep(8192-cut)
    check(pad..edge,expected,113)
    if cut<#edge then reject(pad..edge:sub(1,cut)) end
end
print('PASS strict JSON, UTF-8, escapes, split tokens, short reads and reader errors')

-- Yield on every check, including one made while parsing a single value.
local function job(s,chunked)
    local last=0
    local function pause(phase,i,total)
        assert(phase=='parse' and i>=last and i<=total and total==#s)
        assert(i-last<=8192)
        last=i
        coroutine.yield(i)
    end
    return coroutine.create(function()
        if chunked then return stream.read(reader(s,397),limit,pause,#s) end
        return stream.decode(s,pause)
    end)
end
local function run(s)
    local a,b=job(s),job(s,true)
    local function finish(co,checks)
        local last
        repeat
            local ok,doc,why,raw=coroutine.resume(co)
            assert(ok,doc)
            if coroutine.status(co)=='dead' then
                assert(not why and raw==s and last==#s and checks>=#s//8192)
                return doc,checks
            end
            last=doc
            checks=checks+1
        until false
    end
    local started,at=coroutine.resume(a)
    assert(started and at==0)
    local fromFile,checks=finish(b,0)
    same(fromFile,finish(a,1))
    return fromFile,checks
end
local stamp=('+A/0'):rep(262144)
assert(run('{"tile":"'..stamp..'"}').tile==stamp)
assert(run('["'..('\\n'):rep(16000)..'"]')[1]==('\n'):rep(16000))
local objects,n=run('['..('{"a":1,"b":false},'):rep(15000)..'{}]')
assert(#objects==15001 and n>300)
local full='{}'..(' '):rep(limit-2)
assert(type(run(full))=='table')
bad(stream.decode(full..'\n'))
bad(stream.read(reader(full..'\n'),limit))
bad(stream.decode('['..('0,'):rep(262144)..'0]'))
print('PASS interleaved coroutines, 1 MiB string, dense objects, 8 MiB whitespace, byte and node limits')

if arg[1] and arg[2] then
    local codec=assert(loadfile(arg[1]))()
    local f=assert(io.open(arg[2],'rb'))
    local s=f:read('*a')
    f:close()
    local start=os.clock()
    local ref=codec:decode(s)
    local host=os.clock()-start
    start=os.clock()
    local doc,why,raw=stream.decode(s)
    local elapsed=os.clock()-start
    assert(not why and raw==s)
    same(ref,doc)
    local streamed,checks=run(s)
    same(ref,streamed)
    print(('PASS %d project bytes, %d read checkpoints, host %.1f ms, decode %.1f ms')
        :format(#s,checks,host*1000,elapsed*1000))
end
