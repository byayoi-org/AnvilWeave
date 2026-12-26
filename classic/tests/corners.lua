-- Lua 5.3. Exhaustive, independent checks for diagonal and layered rules.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local width,height=45,41
local blocks,access,season={},0,'spring'
local function id(x,y) return x//16*3+y//16 end
local function region(x,y)
    local l,t=x-x%16,y-y%16
    return {x1=l,y1=t,x2=math.min(width-1,l+15),y2=math.min(height-1,t+15),z=2,size=16}
end
local host={dimensions=function()return width,height,3 end}
function host.tile_block(x,y,z)
    assert(x>=0 and y>=0 and x<width and y<height and z==2,'outside')
    access=access+1
    return blocks[id(x,y)]
end
local df={
    tiletype_shape={[0]='FLOOR','WALL',FLOOR=0,WALL=1},
    tiletype_material={[0]='STONE',STONE=0},
    tiletype={[0]='Floor','Wall',Floor=0,Wall=1,
              attrs={[0]={shape=0,material=0},{shape=1,material=0}}},
}
local tick=0
local function script(name)
    local env=setmetatable({df=df,reqscript=function(path)
        if path=='internal/anvilweave/hosts' then return host end
        if path=='internal/anvilweave/ascii-v1/terrain' then return {season=function()return season end} end
        if path=='internal/anvilweave/host-time' then return {tick=function()return tick end} end
        error(path)
    end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local mapping=script('mapping')
local bad={__index=function()error('hidden material or occupancy')end}
local function set(x,y,t,water)
    local b=blocks[id(x,y)]
    if not b then
        b={designation={},tiletype={},occupancy={}}
        blocks[id(x,y)]=b
        for k=0,15 do b.designation[k],b.tiletype[k],b.occupancy[k]={},{},{} end
    end
    local i,j=x%16,y%16
    b.designation[i][j]=t and {flow_size=water and 2 or 0,liquid_type=false,hidden=false}
        or setmetatable({hidden=true},bad)
    b.tiletype[i][j]=t or 999
    b.occupancy[i][j]=t and {building=0} or setmetatable({},bad)
end
for x=0,width-1 do for y=0,height-1 do set(x,y) end end
local function compile(keys,spec)
    spec=spec or {}
    spec.format=spec.format or 4
    spec.rules,spec.lines={},{}
    for n,k in ipairs(keys) do spec.rules[k],spec.lines[k]=n-1,n end
    return mapping.compile(spec)
end
local function draw(fn,x,y)
    local out={}
    access=0
    for _,r in ipairs(fn(region(x,y))) do
        if r.x==x and r.y==y then
            assert(r.z==2 and r.atlas=='art' and not out[r.layer])
            out[r.layer]=r
        end
    end
    assert(access<=9)
    return out
end
local function at(fn,x,y)
    local t=draw(fn,x,y)[0]
    return t and t.index
end
local dirs={{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}}
local function fill(x,y,n)
    set(x,y,1)
    for i,v in ipairs(dirs) do
        local a,b=x+v[1],y+v[2]
        if a>=0 and a<width and b>=0 and b<height then
            if n & (1<<(i-1))~=0 then set(a,b,1,true) else set(a,b) end
        end
    end
end
-- Enumerate the 47 canonical masks independently by listing all admissible
-- diagonal supersets of each base. Sort before assigning the ordinal.
local canonical,ordinal={},{}
for base=0,15 do
    local options={base}
    for i=0,3 do
        if base & (1<<i)~=0 and base & (1<<((i+1)%4))~=0 then
            for j=1,#options do options[#options+1]=options[j]+(16<<i) end
        end
    end
    for _,mask in ipairs(options) do canonical[#canonical+1]=mask end
end
assert(#canonical==47)
table.sort(canonical)
for i,v in ipairs(canonical) do ordinal[v]=i-1 end
local function expected(n)
    for i=#canonical,1,-1 do
        local mask=canonical[i]
        if mask & n==mask and mask%16==n%16 then return ordinal[mask] end
    end
end
local function masks(key,count)
    local keys={}
    for n=0,count-1 do keys[#keys+1]='wall['..key..':'..n..']' end
    return assert(compile(keys))
end
local exact,blob=masks('mask8',256),masks('blob',47)
local second=masks('near:water,mask8',256)
local inner,outer={},{}
for i,k in ipairs{'ne','se','sw','nw'} do
    inner[i]=assert(compile{'wall[inner:'..k..']'})
    outer[i]=assert(compile{'wall[outer:'..k..']'})
end
local checked=0
for _,p in ipairs{{16,16},{31,16},{31,31},{16,31},{22,21}} do
    local x,y=table.unpack(p)
    for n=0,255 do
        fill(x,y,n)
        assert(at(exact,x,y)==n)
        assert(at(second,x,y)==n)
        assert(at(blob,x,y)==expected(n))
        if p[1]==22 then
            for i=1,4 do
                local first=n & (1<<(i-1))~=0
                local next_side=n & (1<<(i%4))~=0
                local diagonal=n & (8<<i)~=0
                assert((at(inner[i],x,y)==0)==(first and next_side and not diagonal))
                assert((at(outer[i],x,y)==0)==(not first and not next_side))
            end
        end
        checked=checked+1
    end
    fill(x,y,0)
    set(x,y)
end
fill(0,0,255)
assert(at(exact,0,0)==38)
fill(width-1,height-1,255)
assert(at(exact,width-1,height-1)==137)
fill(16,16,255)
local missing=blocks[0]
blocks[0]=nil
assert(at(exact,16,16)==127)
blocks[0]=missing
assert(at(exact,16,16)==255)
fill(16,16,1)
local layered=assert(compile({
    'wall','wall[plane:1,alpha:15,repeat:3x5]',
    'wall[plane:2,alpha:220,mask8:1]',
    'wall[plane:2,season:spring,mask:1]',
    'wall[plane:3,inner:ne]','wall[plane:3,side:n,alpha:90]',
},{layer=-2,opacity=114,columns=13}))
local result=draw(layered,16,16)
assert(result[-2].index==0 and result[-2].opacity==114)
assert(result[-1].index==1+13+1 and result[-1].opacity==15)
assert(result[0].index==3 and result[0].opacity==114)
assert(result[1].index==5 and result[1].opacity==90)
season='winter'
assert(draw(layered,16,16)[0].index==2 and draw(layered,16,16)[0].opacity==220)
fill(16,16,3)
assert(draw(layered,16,16)[1].index==4 and not draw(layered,16,16)[0])
local same=assert(compile({'wall[mask8:3,alpha:255]','wall[mask:3]','wall'},{opacity=0}))
assert(draw(same,16,16)[0].opacity==255)
local only=assert(compile({'wall[plane:2,mask8:3]'}))
assert(not draw(only,16,16)[0] and draw(only,16,16)[2].index==0)
for x=0,width-1 do for y=0,height-1 do set(x,y,1) end end
local full=assert(compile({'wall[repeat:5x3]','wall[plane:1]','wall[plane:2]','wall[plane:3]'},{columns=7}))
local count=0
for x=0,width-1,16 do for y=0,height-1,16 do
    local p=region(x,y)
    local rows=full(p)
    assert(#rows==(p.x2-x+1)*(p.y2-y+1)*4)
    for _,r in ipairs(rows) do
        count=count+1
        if r.layer==0 then assert(r.index==(r.y%3)*7+(r.x%5))
        else assert(r.layer==r.index) end
    end
end end
assert(count==width*height*4)
for _,body in ipairs{'mask8:256','mask8:00','mask8:+2','mask8:-1','blob:47','blob:01','blob:1.2',
        'plane:0','plane:4','alpha:0','alpha:256','inner:n','outer:nw,edge:n','blob:0,side:n',
        'mask8:0,mask:0','repeat:0x2','repeat:33x1','repeat:1x34','repeat:2x1,repeat:3x1'} do
    assert(not compile({'wall['..body..']'},{columns=64}),body)
end
for _,body in ipairs{'mask8:3','blob:0','inner:se','outer:nw','repeat:2x2','alpha:32','plane:1'} do
    assert(not compile({'wall['..body..']'},{format=3,columns=64}),body)
end
assert(not compile({'wall[plane:1]'},{layer=32767}))
assert(not compile({'wall[repeat:2x3]'}))
assert(not compile({'wall[repeat:2x3]'},{columns=1}))
assert(not compile({'wall[alpha:12,mask:2]','wall[mask:2,alpha:24]'}))
assert(not compile({'wall[outer:nw]','shape.WALL[outer:nw]'}))
local many={}
for plane=0,1 do
    for mask=0,255 do
        many[#many+1]='wall[mask8:'..mask..(plane>0 and ',plane:1' or '')..']'
    end
end
assert(compile(many))
many[#many+1]='wall[plane:2]'
local extra,code=compile(many)
assert(not extra and code=='conditional_limit')

-- Use the real parser and palette path. A repeating rectangle with stride 8
-- beginning in column 3 shares a channel with both variants and an animation.
local manifest,patterns=script('manifest'),script('patterns')
local spec=assert(manifest.parse([[
format=4
tile=8
wall[repeat:3x2]=11
wall[plane:1,mask8:255,alpha:22]=0,1@4
wall[plane:2,blob:46,alpha:60]=32|33
wall[plane:3,season:winter]=35
]],'joint'))
local png='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',64,40)..string.rep('\0',9)
assert(manifest.check_image(spec,png)==40 and spec.columns==8)
assert(spec.corners==2 and spec.planes==3 and spec.repeats==1 and spec.top_plane==3)
local logical,wrap,timeline=patterns.prepare(spec,spec.rules)
assert(logical['wall[repeat:3x2]']==131072+11)
local provider=wrap(assert(mapping.compile{
    rules=logical,columns=spec.columns,lines=spec.lines,format=spec.format,
}))
local stable={}
for frame=0,8 do
    tick=frame
    for _,x in ipairs{15,16,17,30,31,32} do
        for _,y in ipairs{15,16,31,32} do
            local scene={layers={}}
            local rows=draw(provider,x,y)
            assert(rows[1].opacity==22 and rows[2].opacity==60)
            for k,t in pairs(rows) do
                scene.layers[k]=string.pack('<I4I4I2BB',x,y,t.index,0,t.opacity)
            end
            local layers=assert(timeline.apply(scene))
            local function tile(k) return string.unpack('<I2',layers[k],9) end
            assert(tile(0)==11+(y%2)*8+x%3)
            assert(tile(1)==frame//4%2 and tile(3)==35)
            local key=x*height+y
            if frame==0 then stable[key]=tile(2) end
            assert((tile(2)==32 or tile(2)==33) and tile(2)==stable[key])
        end
    end
end
-- The last cell of a 256x256 atlas is a legal physical index. Its private
-- token must not overlap the variant selector or truncate during conversion.
local last=assert(manifest.parse([[
format=4
tile=1
wall[repeat:2x2]=65278
wall[plane:1]=65534,0@1
wall[plane:2]=0|65535
]],'last'))
local header='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',256,256)..string.rep('\0',9)
assert(manifest.check_image(last,header)==65536)
local keys,adapt,track=patterns.prepare(last,last.rules)
assert(keys['wall[repeat:2x2]']==131072+65278)
local fn=adapt(assert(mapping.compile{rules=keys,columns=last.columns,lines=last.lines,format=4}))
for x=15,16 do for y=15,16 do
    local scene={layers={}}
    for k,t in pairs(draw(fn,x,y)) do
        scene.layers[k]=string.pack('<I4I4I2BB',x,y,t.index,0,t.opacity)
    end
    local layers=assert(track.apply(scene))
    assert(string.unpack('<I2',layers[0],9)==65278+x%2+(y%2)*256)
    assert(string.unpack('<I2',layers[1],9)==65534)
    local v=string.unpack('<I2',layers[2],9)
    assert(v==0 or v==65535)
end end
print('PASS '..checked..' eight-neighbor cases, 47 canonical masks, 2048 corner checks, '..count..
      ' layered commands, 220 animated repeat checks through tile 65535, partial blocks, malformed rules')
