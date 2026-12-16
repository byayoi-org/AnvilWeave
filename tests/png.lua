-- Binary test vectors only. No filesystem, native decoder or network dependency.
local modules={}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local png=reqscript('internal/anvilweave/png')
local inflate=reqscript('internal/anvilweave/png-inflate')
local function hex(s) return (s:gsub('..',function(v) return string.char(tonumber(v,16)) end)) end
local function pack(n) return string.pack('>I4',n) end
local function chunk(kind,data)
    local str=kind..data
    local crc=0xffffffff
    for i=1,#str do
        crc=crc~str:byte(i)
        for bit=1,8 do
            local mask=-(crc&1)
            crc=(crc>>1)~(mask&0xedb88320)
        end
    end
    return pack(#data)..str..pack(crc~0xffffffff)
end
local function stored(s)
    local a,b=1,0
    for i=1,#s do
        a=(a+s:byte(i))%65521
        b=(b+a)%65521
    end
    return '\120\1\1'..string.pack('<I2I2',#s,65535-#s)..s..pack(b*65536+a)
end
local function fixture(w,h,depth,kind,raw,extra,adam)
    local stream=stored(raw)
    return '\137PNG\r\n\26\n'..chunk('IHDR',pack(w)..pack(h)..string.char(depth,kind,0,0,adam or 0))
        ..(extra or '')..chunk('IDAT',stream:sub(1,3))..chunk('IDAT',stream:sub(4))..chunk('IEND','')
end
local function check(w,h,depth,kind,raw,want,extra,adam)
    local bytes=fixture(w,h,depth,kind,raw,extra,adam)
    local pixels=assert(png.decode(bytes,w,h))
    assert(#pixels==#want)
    for i,v in ipairs(want) do assert(v==pixels[i],('sample %d got %08x'):format(i,pixels[i])) end
end
check(2,1,8,6,hex('000102030405060708'),{0x04030201,0x08070605})
check(2,1,8,2,hex('0001fe020401ff'),{0x0002fe01,0xffff0104},chunk('tRNS',hex('000100fe0002')))
check(1,1,8,4,hex('001e00'),{0x001e1e1e})
check(1,1,16,6,hex('00ffff000080000101'),{0x018000ff})
check(3,1,1,0,hex('0040'),{0,0xffffffff,0},chunk('tRNS',hex('0000')))
check(2,1,4,0,hex('00a5'),{0xffaaaaaa,0xff555555})
check(3,1,2,3,hex('0018'),{0,0x80ff0000,0xff00ff00},
    chunk('PLTE',hex('0000000000ff00ff00'))..chunk('tRNS',hex('0080')))
-- Filters None/Sub/Up/Average/Paeth. Each row should be {10,20}.
local rows={}
for i=1,5 do rows[#rows+1]=0xff0a0a0a rows[#rows+1]=0xff141414 end
check(2,5,8,0,hex('000a14010a0a020000030505040000'),rows)
-- Adam7 for a 3x3 grayscale sample. Empty passes consume no filter byte.
local nine={}
for i=1,9 do nine[i]=0xff000000+0x010101*i end
check(3,3,8,0,hex('000100030007090002000800040506'),nine,nil,1)
for _,raw in ipairs{'','\0','\5\1','\0\1\2'} do assert(not png.decode(fixture(1,1,8,0,raw),1,1)) end
assert(not png.decode(fixture(1,1,8,3,'\0\2',chunk('PLTE','abc')),1,1))
local sample=fixture(1,1,8,0,'\0\1')
assert(not png.decode(sample:sub(1,-2)..'\0',1,1))
assert(not png.decode(sample..'bad',1,1))
assert(not png.decode(sample,2,1))
local function verify(stream,expected)
    local n=0
    inflate.decode(stream,#expected,function(v)
        n=n+1
        assert(v==expected:byte(n))
    end)
    assert(n==#expected)
    local function noop() end
    assert(not pcall(inflate.decode,stream,#expected-1,noop))
    assert(not pcall(inflate.decode,stream..'!',#expected,noop))
    assert(not pcall(inflate.decode,stream:sub(1,-2)..'\0',#expected,noop))
end
verify(hex('789c4b4c4a4e1c45a368148da25134bc1000cbbd3e57'),('abc'):rep(500))
verify(hex('789cedc7a10d00300800b09376139060f9df2de1094c45457be645d6ca6833333333333333333333333333333333333333333333333333333333333333333333b3d37d3721c2e9'),('foo/abc/abc/ba'):rep(1300))
print('AnvilWeave PNG samples, filters, transparency, Adam7, stream limits and checksums passed')
