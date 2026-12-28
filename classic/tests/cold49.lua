-- Real Lua compositor with synthetic 32 x 16 inputs. Timings exclude the
-- renderer and map. The fixture is identical to second/hostbench.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function context()
    local modules={}
    local function load(path)
        local name=path:match('[^/]+$')
        if modules[name] then return modules[name] end
        local m=setmetatable({reqscript=load},{__index=_G})
        modules[name]=m
        assert(loadfile(dir..'/../'..name..'.lua','t',m))()
        return m
    end
    return load('layers'),load('brush'),load('seams')
end
local layers,brush,seams=context()
local function key(x,y) return '0:0:'..x..'x'..y..':floor' end
local function tile(r,g,b) return brush.encode(string.char(r,g,b,255):rep(96)) end
local keys,planes={},{}
for i=1,8 do
    local layer={visible=true,opacity=i==1 and 100 or 70,mask={},tiles={},locked=false,
        transition=i>1 and 'soft' or nil,seam=2,blend=({'normal','multiply','screen','overlay'})[(i-1)%4+1]}
    for y=1,16 do for x=1,32 do
        local k=key(x,y)
        if i==1 then keys[#keys+1]=k end
        layer.tiles[k]=tile((i*31+x)%256,(y*5+x*3)%256,(x*11+y*13+i)%256)
    end end
    planes[i]=layer
end
local full={layers=planes}
local start=os.clock()
local cold,checked={},{}
local resumeCount=0
local function step()
    resumeCount=resumeCount+1
    if resumeCount%16==0 then coroutine.yield() end
end
local job=coroutine.create(function()
    for j,k in ipairs(keys) do
        cold[j]=assert(layers.composite(full,k,step))
        checked[k]=cold[j]
    end
end)
while coroutine.status(job)~='dead' do assert(coroutine.resume(job)) end
local first=os.clock()-start
assert(resumeCount==4096)
local flat=table.concat(cold)
local a,b=1,0
for j=1,#flat do a=(a+flat:byte(j))%65521;b=(b+a)%65521 end
assert(#flat==262144 and ((b<<16)|a)==0x77c9010e,'0.48 reference output changed')
local warm=os.clock()
for i=1,15 do for j,k in ipairs(keys) do assert(layers.composite(full,k)==cold[j]) end end
local total=os.clock()-warm
local ticks=0
local out=assert(layers.write(full,{},function() ticks=ticks+1 end,checked))
assert(ticks==512 and #out.tiles==512 and #out.stack==8)
for _,v in ipairs(out.tiles) do assert(checked[v[1]]==v[2]) end
local reload={layers=layers.open(out)}
local original=brush.pixels
local decodes=0
brush.pixels=function(x) decodes=decodes+1;return original(x) end
for j,k in ipairs(keys) do assert(layers.composite(reload,k)==cold[j]) end
assert(decodes==0)
reload.layers[8].tiles[key(2,2)]=nil
local affected=0
for j,k in ipairs(keys) do if layers.composite(reload,k)~=cold[j] then affected=affected+1 end end
assert(affected==9)
for j,k in ipairs(keys) do assert(layers.composite(full,k)==cold[j]) end
print(('PASS synthetic 512x8, 4096 layer checkpoints, 0.48 bytes, decoded on reopen 0, 9 affected; cold %.0f ms, 15 redraws %.0f ms'):format(first*1000,total*1000))
brush.pixels=original

-- Compare the precomputed opaque paths with the full masked route. All
-- nine source tiles carry different, directional per-pixel information.
local k=key(2,2)
local p={tiles={},visible=true,opacity=100}
for x=1,3 do for y=1,3 do
    local bytes={}
    for i=1,96 do
        bytes[i]=string.char((i*x+9)%256,(i*13+y)%256,(i*x*y)%256,255)
    end
    p.tiles[key(x,y)]=brush.encode(table.concat(bytes))
end end
for radius=1,3 do
    p.seam=radius
    local expected=seams.tile(p,k,p.tiles[k])
    assert(layers.composite({layers={p}},k)==expected)
    p.tiles[key(1,2)]=p.tiles[k]
    assert(layers.composite({layers={p}},k)==seams.tile(p,k,p.tiles[k]))
end
-- Interleave a second project while a clipped stack retains its base
-- transition. A cache slot replacement must not change the in-flight row.
local function stack(neighbours)
    local low={tiles={[k]=tile(10,20,40)},visible=true,opacity=100}
    local base={tiles={},visible=true,opacity=90,transition='soft',seam=1}
    local clip={tiles={[k]=tile(17,9,81)},visible=true,opacity=60,clip=true}
    for x=1,3 do for y=1,3 do
        if neighbours or x==2 and y==2 then base.tiles[key(x,y)]=tile(230,220,180) end
    end end
    return {layers={low,base,clip}}
end
local one,two=stack(false),stack(true)
local expected=layers.composite(one,k)
local replies=0
assert(layers.composite(one,k,function()
    replies=replies+1
    if replies==2 then assert(layers.composite(two,k)~=expected) end
end)==expected)
assert(replies==3)
print('PASS all opaque widths, patterned stamps, interleaved clipped documents')

-- An empty backdrop is cached under false. If a sibling with a painted
-- backdrop ages out, false must still keep the remaining branch alive.
local fresh=context()
local below={tiles={[k]=tile(3,1,1)},visible=true,opacity=100}
local upper={tiles={[k]=tile(7,2,1)},visible=true,opacity=70}
local sample={layers={below,upper}}
assert(fresh.composite(sample,k))
below.tiles[k]=nil
local single=fresh.composite(sample,k)
for i=1,4353 do
    upper.tiles[k]=tile(i%256,i//256,42)
    assert(fresh.composite(sample,k))
end
upper.tiles[k]=tile(7,2,1)
assert(fresh.composite(sample,k)==single)
for _,n in ipairs{1,16,17,32,496,512} do
    local value=tile(1,2,3)
    assert(not brush.pixels(value:sub(1,n-1)..'!'..value:sub(n+1)))
end
assert(not brush.pixels(('!'..('A'):rep(15)):rep(32)))
print('PASS nil backdrop eviction, aligned and non-aligned malformed stamps')

