-- Simulated room, atlas and direct-paint gate. No game, disk or account.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={}
local function module(id)
    local name=id:match('[^/]+$')
    if modules[name] then return modules[name] end
    local env=setmetatable({reqscript=module},{__index=_G})
    modules[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local m,w,b,l=module('mosaic'),module('workbench'),module('brush'),module('layers')
local function tile(n) return string.char(n,134,148,190):rep(96) end
local blank=b.encode(string.char(1,2,3,0):rep(96))
local function atlas(x,y)
    local a={w=x,h=y}
    for i=1,x*y do a[i]=b.encode(tile(i)) end
    return a
end
local function normalized(v)
    local bits=v&15
    if v&19==19 then bits=bits+16 end
    if v&38==38 then bits=bits+32 end
    if v&76==76 then bits=bits+64 end
    if v&137==137 then bits=bits+128 end
    return bits
end
local code={}
for i=0,255 do if normalized(i)==i then code[#code+1]=i end end
assert(#code==47)
local full=atlas(8,6)
local known=assert(m.edges8{motif=full})
assert(known.filled==0 and known.atlas[48]~=full[48] and not known.member[full[48]])
local old=atlas(4,4)
local promoted=assert(m.edges8{motif=old})
assert(promoted.filled==31)
for i=0,15 do assert(promoted[i|240]==old[i+1]) end
assert(promoted[15]~=old[16] and promoted[255]==old[16])
local e={stamp=tile(75)}
local auto=assert(m.edges8(e))
assert(m.edges8(e)==auto and auto.filled==46 and b.pixels(auto[255])==e.stamp)
assert(auto[0]~=auto[255] and auto[15]~=auto[255] and auto[0]~=auto[15])
local variants={}
for i,mask in ipairs(code) do
    assert(known[mask]==full[i] and auto[mask]==auto.atlas[i])
    assert(not variants[auto[mask]])
    variants[auto[mask]]=true
    local raw=b.pixels(auto[mask])
    for j=4,384,4 do assert(raw:byte(j)==190) end
end
for i=0,255 do assert(known[i]==known[normalized(i)]) end
-- The generated sheet can be selected again without another generation.
local saved=assert(m.edges8{motif=auto.atlas})
assert(saved.filled==0)
for i=1,48 do assert(saved.atlas[i]==auto.atlas[i]) end
local png,n=m.png8(e)
assert(n==46 and png:sub(1,8)=='\137PNG\r\n\26\n')
local width,height=string.unpack('>I4I4',png,17)
assert(width==64 and height==72)
local data=assert(png:find('IDAT',1,true))+4+2+5 -- 1 uncompressed block
for v=0,71 do
    assert(png:byte(data)==0)
    data=data+1
    for u=1,8 do
        local raw=b.pixels(saved.atlas[v//12*8+u])
        assert(png:sub(data,data+31)==raw:sub(v%12*32+1,v%12*32+32))
        data=data+32
    end
end
-- Sparse hand drawings win in every supplied cell. A painted inner NE
-- notch propagates to the same quarter of other NE-notched tiles.
local sparse=atlas(8,6)
for i=1,47 do sparse[i]=blank end
sparse[4],sparse[47]=full[4],full[47] -- masks 3 (inner NE) and 255
local fixed=assert(m.edges8{motif=sparse})
assert(fixed.filled==45 and fixed[3]==full[4] and fixed[255]==full[47])
assert(b.pixels(fixed[15]):sub(17,32)==tile(4):sub(17,32))
local padded={}
for i=0,95 do
    padded[#padded+1]=(i%8<2 or i%8>=6 or i//8<2 or i//8>=10)
        and '\1\2\3\0' or '\200\170\140\128'
end
e.stamp=table.concat(padded)
local pad=assert(m.edges8(e))
assert(pad~=auto and pad[3]~=pad[19])
for i=1,47 do
    local raw=b.pixels(pad.atlas[i])
    for j=4,384,4 do
        assert(raw:byte(j)==e.stamp:byte(j))
        if raw:byte(j)==0 then assert(raw:sub(j-3,j)=='\1\2\3\0') end
    end
end
local _,err=m.png8{stamp=b.pixels(blank)}
assert(err=='edge8_empty')
_,err=m.edges8{motif=atlas(3,4)}
assert(err=='edge8_size')
_,err=m.edges8{motif={w=8,h=6,[1]='bad'}}
assert(err=='edge8_size')
local function room()
    local r={s={id='0:0',x=0,y=0,w=5,h=5,rows={'ooooo','ooooo','ooooo','ooooo','oo+#o'}},
        layer=1,layers=l.open{tiles={}},count=0,shared={},tool='Edge8',motif=full}
    r.tiles=r.layers[1].tiles
    return r
end
local function k(x,y) return ('0:0:%dx%d:floor'):format(x,y) end
local function paint(r,x,y,erase,a,d)
    local _,why=w.begin(r,'tile',x,y,erase)
    assert(not why,why)
    if a then w.move(r,a,d) end
    return w.finish(r)
end
local r=room()
local dx,dy={0,1,0,-1,1,1,-1,-1},{-1,0,1,0,-1,1,1,-1}
local center=k(2,2)
-- Real stroke engine in all 256 local topologies, including diagonal-only.
for bits=0,255 do
    for j=1,8 do
        paint(r,2+dx[j],2+dy[j],bits&(1<<(j-1))==0)
    end
    paint(r,2,2)
    assert(r.tiles[center]==known[bits],bits)
end
local undo=paint(r,2,2,true)
assert(#undo==9 and r.count==8 and not r.tiles[center])
local redo=assert(w.apply(r,undo))
assert(r.tiles[center]==known[255] and r.count==9)
w.apply(r,redo)
assert(r.count==8 and not r.tiles[center])
r=room()
paint(r,1,1,false,3,3)
assert(r.count==3 and r.tiles[center]==known[0])
paint(r,3,3,true,1,1)
assert(r.count==0 and not next(r.tiles))
paint(r,2,2);paint(r,2,1);paint(r,3,2)
assert(r.tiles[center]==known[3])
undo=paint(r,3,1)
assert(r.tiles[center]==known[19])
w.apply(r,undo)
assert(r.tiles[center]==known[3])
-- Protected neighbors, doors, wrong material, layers, unrelated paint
-- and shared walls are not read into the mask and are never refreshed.
r.tiles[k(3,1)]=known[0];r.count=r.count+1
r.gate=function(x,y)return x~=3 or y~=1 end
r.layers[2].tiles[k(1,2)]=known[0]
r.tiles[k(2,3)]=blank;r.count=r.count+1
paint(r,2,2)
assert(r.tiles[center]==known[3] and r.tiles[k(3,1)]==known[0])
assert(r.layers[2].tiles[k(1,2)]==known[0] and r.tiles[k(2,3)]==blank)
paint(r,2,3,true)
assert(r.tiles[k(2,3)]==blank)
r.gate=nil;r.shared[1+128*4]=true
paint(r,0,4,false,4,4)
assert(r.tiles[k(0,4)]==known[0] and not r.tiles[k(1,4)] and not r.tiles[k(2,4)])
assert(not r.tiles['0:0:3x4:wall'] and r.tiles[k(4,4)]==known[0])
_,err=w.begin(r,'tile',2,4)
assert(not r.drag and err=='blocked')
-- Never retain an earlier pointer event's access to a newly covered tile.
r=room()
local guarded=k(3,1)
r.layers[1].mask[guarded]=l.mask_value(94)
local covered=false
r.gate=function(x,y)return not covered or x~=3 or y~=1 end
w.begin(r,'tile',2,1)
covered=true
w.move(r,3,1)
assert(not r.tiles[guarded])
covered=false
w.move(r,3,1)
w.finish(r)
assert(r.tiles[guarded]==known[8] and r.layers[1].mask[guarded]==l.mask_value(94))
assert(r.count==2 and l.count(r)==2)
-- Roll back the entire over-budget stroke, including prior neighbors.
r=room()
paint(r,0,0)
for j=1,510 do r.layers[3].tiles['hidden'..j]=blank end
local changes,msg=paint(r,1,0,false,3,0)
assert(not changes and msg=='too_many_tiles' and r.count==1 and l.count(r)==511)
assert(r.tiles[k(0,0)]==known[0] and not r.tiles[k(1,0)])
print('PASS 256 eight-way neighborhoods, 47 variants, sparse completion, 4x4 promotion, 64x72 PNG, alpha, gate, undo and rollback')
