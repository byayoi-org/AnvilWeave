-- Real editor atlas generation and batch packing with a simulated driver.
-- Reconstruct both row transfers and the stored DEFLATE blocks in brush.png.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={}
local function module(path)
    local name=path:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module},{__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local brush,easel=module('brush'),module('easel')
local view={screen_pixel_x=1200,screen_pixel_y=800}
local d,t,images={},nil,{}
local transfers,submitted,draws,checked,stampUploads=0,0,0,0,0
local fail,letters,patches
local function pixels(n) return string.pack('>I4',n*256+255):rep(96) end
local function fresh()
    t={slots={15,16,17},screen={stamp=pixels(777)}}
    images={}
end
local function rows(slot,data,top,w)
    if slot==fail then fail=nil;return 'capacity' end
    local stride=(w==8 and (t.screen.capacity==4096 and 256 or 128) or 512)*4
    local h=w==8 and 12 or 16
    assert(top%h==0 and #data%(stride*h)==0 and #data>0)
    assert(top+#data//stride<=(w==8 and (t.screen.capacity==4096 and 1800 or t.screen.capacity==2048 and 2040 or 768) or 1536))
    if not images[slot] or not images[slot].dynamic then
        if top>0 then return 'uninitialized' end
        images[slot]={dynamic=true}
    end
    for pos=1,#data,stride do
        images[slot][top+(pos-1)//stride]=data:sub(pos,pos+stride-1)
    end
    transfers=transfers+1
end
d.editor_rows=rows
function d.atlas(slot,data,w,h)
    assert(data:sub(1,8)=='\137PNG\r\n\26\n')
    local width,height=string.unpack('>I4I4',data,17)
    assert(width<=2048 and height<=2048 and height%h==0 and width%w==0)
    local pos=assert(data:find('IDAT',1,true))+6
    local blocks={}
    repeat
        local last,n,inv,nextpos=string.unpack('<BI2I2',data,pos)
        assert(n+inv==65535)
        blocks[#blocks+1]=data:sub(nextpos,nextpos+n-1)
        pos=nextpos+n
    until last==1
    local raw=table.concat(blocks)
    local stride=width*4+1
    assert(#raw==height*stride)
    images[slot]={}
    for i=0,height-1 do
        assert(raw:byte(i*stride+1)==0)
        images[slot][i]=raw:sub(i*stride+2,(i+1)*stride)
    end
    if slot==t.slots[3] then stampUploads=stampUploads+1 end
    transfers=transfers+1
end
function d.submit(data,w,h)
    submitted=submitted+1
    assert(#data==12*(#letters+#patches+2) and w==1200 and h==800)
    for i=1,#data,12 do
        local index,slot,opacity=string.unpack('<I2BB',data,i+8)
        local sheet=images[slot]
        if not sheet then return 'tile' end
        local j=(i-1)//12+1
        local n,cols,cw,ch
        if j<=#letters then
            assert(slot==t.slots[1] and opacity==255)
            n,cols,cw,ch=letters[j],32,16,16
        elseif j<=#letters+#patches then
            assert(slot==t.slots[2] and opacity==123)
            n,cols,cw,ch=patches[j-#letters],t.screen.capacity==4096 and 32 or 16,8,12
        elseif j==#letters+#patches+1 then
            assert(slot==t.slots[2] and index==147 and sheet[t.screen.capacity==4096 and 48 or 108])
        else
            assert(slot==t.slots[3] and index==0)
            n,cols,cw,ch=777,1,8,12
        end
        if n then
            local y,x=index//cols*ch,index%cols*cw*4
            assert(string.unpack('>I4',sheet[y],x+1)==n*256+255)
            assert(string.unpack('>I4',sheet[y+ch-1],x+4*cw-3)==n*256+255)
            checked=checked+1
        end
    end
end
local function render(a,b)
    letters,patches=a,b
    easel.frame(t,d,view,function(c)
        draws=draws+1
        for _,n in ipairs(a) do c:box(0,0,16,16,n) end
        for _,n in ipairs(b) do c:feature(0,0,8,12,'vault',0,brush.encode(pixels(n)),123) end
        c:feature(0,0,8,12,'grove',3)
        c:ink(0,0,8,12)
    end)
    return t.screen.atlasStats
end
local function range(n,base)
    local a={}
    for i=1,n do a[i]=i+(base or 0) end
    return a
end
fresh()
local a,b=range(3072),range(832)
local stats=render(a,b)
assert(stats.bytes==(512*1536+128*768)*4 and stats.png==0)
local before=transfers
for i=1,20 do render(a,b) end
assert(transfers==before)
-- New entries appear first, the old first entries appear last. Neither may
-- overwrite the other. Both sheets change at once and keep their lengths.
local bytes=stats.bytes
a[1],a[1024]=4000,1
b[1],b[753]=2000,1
render(a,b)
assert(stats.recycles==2 and stats.bytes-bytes==32768+6144 and stats.png==0)
assert(stats.letters==3072 and stats.patches==832)
print('PASS full row capacities, stable redraws, pinned late references and two single-row replacements')

fresh()
a,b={1},range(833)
stats=render(a,b)
before=transfers
for i=1,40 do render(a,b) end
assert(stats.png==1 and transfers==before)
render(a,{833,77})
assert(stats.png==1 and stats.patches==2 and images[16].dynamic)
fail=16
render({1,2},{833,77,3})
assert(stats.png==2 and not images[16].dynamic and images[15].dynamic)
render({1,2,3},{4})
assert(stats.png==2 and images[16].dynamic)
images[16]=nil
render({1},{5})
assert(stats.retries==1 and stats.png==2)
images={}
local n,m,s=submitted,draws,stampUploads
render({1},{5})
assert(submitted==n+2 and draws==m+1 and stampUploads==s+1 and stats.retries==2)
t.slots[2]=23
render({1},{5})
assert(images[23].dynamic)
fresh()
d.editor_rows=nil
stats=render({8},{1,2})
before=transfers
render({8},{1,2})
assert(stats.png==2 and transfers==before)
d.editor_rows=rows
render({9},{3})
assert(images[15].dynamic and images[16].dynamic)
print('PASS stable oversized PNG, row recovery after pressure, clear, slot change and legacy driver')

fresh()
t.screen.capacity=2048
local wide=range(2528)
stats=render({7},wide)
assert(stats.bytes==512*16*4+128*2040*4 and stats.png==0)
local total=stats.bytes
render({7},wide)
assert(stats.reuses==1 and stats.builds==1)
wide[1302]=6000
render({7},wide)
assert(stats.png==0 and stats.bytes==total+128*12*4)
render({7},{4,5})
assert(stats.builds>=2)
render({7},range(2048,7000))
assert(stats.png==0 and stats.patches==2528)
local ok=pcall(render,{7},range(2529))
assert(not ok)
render({7},range(2048,7000))
assert(stats.png==0)
print('PASS dynamic 2528, stable command reuse, one row replaced, truncated frame, 2529 refused')
fresh()
-- Wide patch rows keep the same linear indices as the narrow sheet.
t.screen.capacity=4096
d.editor_rows_wide=rows
local extra=range(4608)
stats=render({1},extra)
assert(stats.bytes==512*16*4+256*1800*4 and stats.png==0)
local initial=stats.bytes
extra[33]=9001
render({1},extra)
assert(stats.bytes-initial==256*12*4 and stats.png==0)
assert(not pcall(render,{1},range(4609)))
for i=1,3 do render({1},range(4096,10000*i)) end
assert(stats.patches==4608 and stats.png==0)
d.editor_rows_wide=nil
render({1},range(4096,50000))
assert(stats.png==1 and not images[16].dynamic)
print('PASS dynamic 4608, one narrow-band retransmit, 4609 refused, 4096 unique legacy PNG fallback')
fresh()
local count=tonumber(arg[1]) or 12000
assert(count>=1000 and count<10000000)
-- A hot cell interleaved with fresh material, in a single session.
local hot={1,2,3,4}
stats=render(hot,range(832))
local bytes0=stats.bytes
local function heap() collectgarbage('collect');return collectgarbage('count') end
local mark,peak=0,0
local start=os.clock()
for i=1,count do
    render(hot,{1000+i,1,2,3,1000+i})
    assert(#t.patches==832 and #t.letters==4)
    if i%500==0 then
        local mem=heap()
        if i==500 then mark=mem end
        peak=math.max(peak,mem)
    end
end
assert(stats.png==0 and stats.recycles==count and stats.bytes-bytes0==6144*count)
assert(peak-mark<1024)
print(('PASS %d rotations, %d validated commands, %d row bytes, %d PNG fallbacks, Lua heap %.1f to %.1f KiB (peak after GC), %.3f s')
    :format(count,checked,stats.bytes-bytes0,stats.png,mark,peak,os.clock()-start))
-- Alternate disjoint paintings after the initial bridge. Each generation
-- must evict stale lookup keys as well as pixel arrays.
fresh()
for i=1,40 do
    stats=render({1},range(500,i*500))
    assert(stats.patches<=1000 and stats.png<=1)
end
assert(stats.png==1 and stats.recycles>30)
local keys=0
for k,v in pairs(t.patches) do
    if type(k)=='string' and #k==512 then
        keys=keys+1
        assert(t.patches[v+1].key==k)
    end
end
assert(keys==#t.patches)
print('PASS 40 disjoint 500-cell paintings, one PNG bridge, no stale keys')

