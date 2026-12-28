local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local lib={}
local function module(id)
    local name=id:match('[^/]+$')
    if lib[name] then return lib[name] end
    local env=setmetatable({reqscript=module},{__index=_G})
    lib[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local brush,seams=module('brush'),module('seams')
local function rgb(r,g,b,a) return brush.encode(string.char(r,g,b,a or 255):rep(96)) end
local red,blue,green,white=rgb(255,0,0),rgb(0,0,255),rgb(0,255,0),rgb(255,255,255)
local k,m,n,q='0:0:2x2:floor','0:0:3x2:floor','0:0:2x3:floor','0:0:3x3:floor'
local p={tiles={[k]=red,[m]=blue},mask={},seam=3}
local function get(id,x,y)
    local bytes=brush.pixels(seams.tile(p,id,p.tiles[id]))
    local i=(y*8+x)*4
    return bytes:sub(i+1,i+4)
end
local function pixel(r,g,b) return string.char(r,g,b,255) end
for _,style in ipairs{true,false} do
    p.rough=style
    for i=1,3 do
        p.seam=i
        for y=0,11 do
            assert(get(k,7,y)==get(m,0,y) and get(k,7,y)==pixel(128,0,128))
            assert(get(k,7-i,y)==pixel(255,0,0))
        end
    end
end
p.tiles[q]=white
assert(get(k,7,11)==pixel(128,0,128))
p.tiles[n]=green
for _,pos in ipairs{{k,7,11},{m,0,11},{n,7,0},{q,0,0}} do
    assert(get(table.unpack(pos))==pixel(128,128,128))
end
p.tiles[n],p.tiles[q]=nil,nil
p.mask[m]=('\0'):rep(96)
assert(get(k,7,6)==pixel(255,0,0))
p.mask_disabled=true
assert(get(k,7,6)==pixel(128,0,128))
p.tiles[m]=rgb(255,255,255,0)
assert(get(k,7,6)==pixel(255,0,0))
p.tiles[m]=nil
p.tiles['1:0:3x2:floor'],p.tiles['0:0:3x2:wall']=white,white
assert(seams.tile(p,k,red)==red)
p.tiles[m]=green
assert(get(k,7,2)==pixel(128,128,0))
p.seam=0
assert(seams.tile(p,k,red)==red and p.tiles[k]==red)
print('PASS material blending: 3 widths, edge symmetry, diagonal gating, four-way corners, alpha, masks, isolation and cache invalidation')
