-- Offline, synthetic image and room. No DF/SDL or file writes.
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
local mosaic,work,brush,layers=module('mosaic'),module('workbench'),module('brush'),module('layers')
local function tile(n) return string.char(n,103,182,255):rep(96) end
local function first(n,w,h)
    local m={w=w,h=h}
    for i=1,w*h do m[i]=brush.encode(tile(n+i-1)) end
    return m
end
local function stamp()
    local q={}
    for p=0,95 do q[#q+1]=string.char(p,128,200,p==0 and 0 or p==95 and 255 or 192) end
    return table.concat(q)
end
local function pixel(raw,x,y)
    local i=(y*8+x)*4
    return raw:sub(i+1,i+4)
end
local function transform(e,op,n)
    return assert(work.apply(e,assert(mosaic.transform(e,op,n))))
end
local src=stamp()
local e={stamp=src,count=0}
for _,op in ipairs{'flipx','flipy'} do
    transform(e,op)
    for y=0,11 do for x=0,7 do
        assert(pixel(e.stamp,x,y)==pixel(src,op=='flipx' and 7-x or x,op=='flipy' and 11-y or y))
    end end
    transform(e,op);assert(e.stamp==src and not e.brushPose)
end
transform(e,'rotate',180)
for y=0,11 do for x=0,7 do assert(pixel(e.stamp,x,y)==pixel(src,7-x,11-y)) end end
transform(e,'reset')
transform(e,'rotate',90)
assert(pixel(e.stamp,0,0)==pixel(src,0,11))
local undo=transform(e,'rotate',37)
local tilted=e.stamp
assert(mosaic.pose(e)==127 and not e.motif and tilted~=src)
local redo=work.apply(e,undo)
assert(mosaic.pose(e)==90)
work.apply(e,redo)
assert(mosaic.pose(e)==127 and e.stamp==tilted)
transform(e,'reset')
for i=1,360 do
    transform(e,'rotate',1)
    if i==127 then assert(e.stamp==tilted) end
end
assert(e.stamp==src and mosaic.pose(e)==0)
transform(e,'rotate',-45)
assert(pixel(e.stamp,0,0)=='\0\0\0\0' and mosaic.pose(e)==315)
transform(e,'flipx')
local mirrored=e.stamp
transform(e,'rotate',90)
assert(pixel(e.stamp,0,0)==pixel(mirrored,7,11))
transform(e,'rotate',-90)
assert(e.stamp==mirrored)
-- An edited single brush becomes a new source rather than being silently
-- replaced by a previously transformed image.
e.stamp=tile(212)
assert(mosaic.pose(e)==0)
transform(e,'reset')
assert(e.stamp==tile(212))
local multi=first(1,3,2)
e={motif=multi,stamp=tile(1),count=0}
transform(e,'rotate',90)
assert(e.motif.w==2 and e.motif.h==3)
for i,a in ipairs{4,1,5,2,6,3} do assert(e.motif[i]==multi[a]) end
transform(e,'flipx')
for i,a in ipairs{1,4,2,5,3,6} do assert(e.motif[i]==multi[a]) end
transform(e,'reset')
assert(e.motif==multi and e.stamp==tile(1))
e.motif=first(1,8,8)
transform(e,'rotate',31)
assert(e.motif.w==8 and e.motif.h==8 and #e.motif==64)
for _,ink in ipairs(e.motif) do assert(#brush.pixels(ink)==384) end
transform(e,'rotate',-31)
assert(e.motif[64]==brush.encode(tile(64)))
assert(not mosaic.edges(e))

local function room(m)
    local s={id='0:0',x=0,y=0,w=8,h=5,rows={'oooooooo','oooooooo','ooooooo+','oooooo#o','oooooooo'}}
    local state={s=s,shared={},tool='Edge',count=0,motif=m,stamp=m and brush.pixels(m[1]) or src,
        layers=layers.open{tiles={}}}
    state.tiles=state.layers[1].tiles
    return state
end
local function stroke(r,x,y,u,v,erase)
    local _,err=work.begin(r,'tile',x,y,erase)
    assert(not err,err)
    if u then work.move(r,u,v) end
    return work.finish(r)
end
local function check(r,x,y,mask)
    local k=work.key(r.s,r.shared,false,x,y)
    assert(k)
    local value=mask and mosaic.edges(r)[mask] or nil
    assert(r.tiles[k]==value,('%d,%d expected %s'):format(x,y,tostring(mask)))
end
-- East, straight, west, T, corner and isolated. Recompute matched
-- neighbours, but never touch a protected, differently painted or hidden cell.
for _,grid in ipairs{false,first(5,4,4)} do
    local r=room(grid or nil)
    local edge=mosaic.edges(r)
    if grid then
        for mask=0,15 do assert(edge[mask]==grid[1+mask]) end
    else
        assert(edge[15]==brush.encode(src))
        local bevel=brush.pixels(edge[0])
        assert(bevel~=src)
        for i=4,384,4 do assert(bevel:byte(i)==src:byte(i)) end
    end
    local row=stroke(r,1,1,3,1)
    assert(#row==3 and r.count==3)
    check(r,1,1,2);check(r,2,1,10);check(r,3,1,8)
    local tee=stroke(r,2,2)
    assert(#tee==2)
    check(r,2,1,14);check(r,2,2,1)
    stroke(r,2,0);check(r,2,1,15)
    local removed=stroke(r,2,1,nil,nil,true)
    assert(#removed==5 and r.count==4)
    check(r,2,1,nil);check(r,1,1,0);check(r,2,2,0)
    redo=work.apply(r,removed);check(r,2,1,15)
    work.apply(r,redo);check(r,2,1,nil)
    local block='0:0:4x1:floor'
    r.tiles[block]=brush.encode(tile(220));r.count=r.count+1
    stroke(r,4,1,nil,nil,true)
    assert(r.tiles[block]==brush.encode(tile(220)))
    r.gate=function(x,y) return x~=3 end
    stroke(r,2,1)
    check(r,2,1,13);check(r,3,1,0)
    r.gate=nil
    stroke(r,2,1);check(r,2,1,15);check(r,3,1,8)
    r.shared[5+128*4]=true
    stroke(r,4,4,7,4);check(r,4,4,0);check(r,6,4,2)
    assert(not r.tiles['0:0:5x4:floor'])
    stroke(r,5,3,7,3);check(r,6,3,nil)
    assert(not work.begin(r,'tile',7,2) and not r.drag)
end
local r=room()
stroke(r,0,0,4,2)
assert(r.count==7)
stroke(r,4,2,0,0,true)
assert(r.count==0 and not next(r.tiles))
stroke(r,0,0)
for i=1,510 do r.layers[3].tiles['hidden'..i]='other' end
r.layers[3].visible=false
local result,msg=stroke(r,1,0,3,0)
assert(not result and msg=='too_many_tiles' and r.count==1 and layers.count(r)==511)
check(r,0,0,0)
print('PASS source-based transforms, RGBA, mirror, grid rotations, generated and atlas joins, neighbours, clipping, erase and rollback')
