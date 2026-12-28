-- Standalone, no game and no platform image codecs.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local loaded={}
local function module(id)
    local name=id:match('[^/]+$')
    if loaded[name] then return loaded[name] end
    local env=setmetatable({reqscript=module},{__index=_G})
    loaded[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local gen,b=module('paintbox'),module('brush')
local o={seed=17,first=string.char(20,32,90,255),last=string.char(255,245,123,255)}
for _,style in ipairs{'east','south','diagonal','radial','brick','stone','grain','weave'} do
    for n=1,4 do for _,f in ipairs{2,4,6} do
        o.style,o.size,o.density=style,n,f
        local m=assert(gen.generate(o))
        assert(#m==n*n and m.w==n and m.h==n)
        local p=gen.png(m)
        local w,h=string.unpack('>I4I4',p,17)
        assert(w==8*n and h==12*n and p==gen.png(gen.generate(o)))
        assert(b.pixels(m[1]):sub(1,4)~=b.pixels(m[#m]):sub(-4) or style=='radial'
            or style=='brick' or style=='stone' or style=='weave' or style=='grain')
        if style=='radial' then
            assert(b.pixels(m[1]):sub(1,4)==o.last)
            local i,j=w//2,h//2
            local start=4*(j%12*8+i%8)+1
            assert(b.pixels(m[(j//12)*n+i//8+1]):sub(start,start+3)==o.first)
        end
    end end
end
o.last=('\0'):rep(4)
o.size,o.style=2,'east'
local m=gen.generate(o)
for j=1,4 do
    local p=b.pixels(m[j])
    for i=0,95 do
        local x=(j-1)%2*8+i%8
        assert(p:byte(i*4+4)==255-x*17)
        if x<15 then assert(p:sub(4*i+1,4*i+3)==o.first:sub(1,3)) end
    end
end
o.stencil=('\0\0\0\128'):rep(96)
assert(b.pixels(gen.generate(o)[1]):byte(4)==128)
o.stencil='short'
assert(not gen.generate(o))
o.stencil=nil
for _,k in ipairs{'first','last','style','size','density','seed'} do
    local original=o[k]
    o[k]=-1
    assert(not gen.generate(o))
    o[k]=original
end
local src={}
for i=0,9215 do src[i+1]=string.pack('>I4',i) end
local cover=assert(gen.preview(table.concat(src)))
for i=0,95 do
    local raw=b.pixels(cover[i+1])
    for p=0,95 do
        local pos=(i//12*12+p//8)*96+(i%12*8+p%8)
        assert(string.unpack('>I4',raw,4*p+1)==pos)
    end
end
print('PASS paintbox: 96 deterministic designs, gradients across tile boundaries, alpha, stencil, 9216 cover positions')

