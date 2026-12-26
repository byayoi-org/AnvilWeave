-- Stock Lua 5.3 only. Real streaming, spatial index and Lua projection.
-- A sparse synthetic world keeps this long traversal inexpensive. No DF or SDL.
local source=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local spatial=setmetatable({}, {__index=_G})
assert(loadfile(source..'/../spatial.lua','t',spatial))()
local frames,width,height=180000,131071,65537
local budget,rate=16,4
local epoch,requests,edge_requests=0,0,0
local function marker(x,y,z)
    return (x//16+37*(y//16)+127*z+epoch*101)%65536
end
local function provider(r)
    requests=requests+1
    assert(r.size==16 and r.x1%16==0 and r.y1%16==0)
    assert(r.x2==math.min(width-1,r.x1+15) and r.y2==math.min(height-1,r.y1+15))
    if r.x2-r.x1<15 or r.y2-r.y1<15 then edge_requests=edge_requests+1 end
    return {{x=r.x1,y=r.y1,z=r.z,atlas='one',index=marker(r.x1,r.y1,r.z),layer=0,opacity=255}}
end
local function dense(rows) return #rows end
local function validate(_,t) return t end
local function population(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local scene=assert(spatial.stream(provider,{prefetch=1,loads_per_frame=rate,max_regions=budget}))
local owner={scene=scene,atlases={one={slot=7}},reused=0}
local v={map_w=width,map_h=height,depth=250,cols=24,rows=18,
    cell_w=8,cell_h=12,mouse_x=-1,mouse_y=-1}
local mask={}
local function viewport(x,y,z)
    v.x1,v.y1,v.x2,v.y2=x,y,x+v.cols-1,y+v.rows-1
    v.left,v.top,v.z=x,y,z
    v.ox,v.oy=-x*8,-y*12
end
local function check()
    local data=scene.layers[0] or ''
    assert(#data==12*scene.visible and scene.occluded==0)
    -- Validate every projected position and its current layer/epoch. Pending
    -- regions may be absent, but no stale mark is permitted even mid-load.
    local seen={}
    for i=1,#data,12 do
        local dx,dy,w,h,index,slot,alpha=string.unpack('<I2I2I2I2I2BB',data,i)
        assert(w==8 and h==12 and slot==7 and alpha==255)
        assert(dx%8==0 and dy%12==0 and dx<8*v.cols and dy<12*v.rows)
        local x,y=v.left+dx//8,v.top+dy//12
        assert(x%16==0 and y%16==0 and index==marker(x,y,v.z))
        local cell=dy*256+dx
        assert(not seen[cell])
        seen[cell]=true
    end
    if scene.pending==0 then
        local nx=v.x2//16-(v.x1-1)//16
        local ny=v.y2//16-(v.y1-1)//16
        assert(scene.visible==nx*ny,'missing visible mark')
    end
end
local start=os.clock()
local drops,resets,jumps,switches,max_x=0,0,0,0,0
local peak_regions,peak_pending,peak_loads=0,0,0
local warm,peak_live
collectgarbage('collect')
local initial=collectgarbage('count')
print('frames,loads,evictions,regions,projections,reused,post_gc_kib')
for n=1,frames do
    -- Travel across the entire map in both directions, periodically holding
    -- steady and jumping to the clipped far corner and back.
    local step=n-n//13
    local span=width-v.cols
    local x=span-math.abs(step%(2*span)-span)
    local y=(step//79*31)%(height-v.rows+1)
    if n%4096<8 then x,y=span,height-v.rows end
    local z=(step//197)%v.depth
    if n>1 and z~=v.z then switches=switches+1 end
    if n>1 and math.abs(x-v.left)>1024 then jumps=jumps+1 end
    max_x=math.max(x,max_x)
    viewport(x,y,z)
    if n%2003==0 then
        spatial.reset(scene)
        epoch=epoch+1
        resets=resets+1
        assert(scene.regions==0 and scene.count==0 and scene.pending==0)
    elseif n%503==0 then
        assert(spatial.drop(scene,x,y,z))
        drops=drops+1
    end
    local before=requests
    assert(spatial.prepare(scene,v,owner,dense,validate))
    assert(requests-before<=rate and scene.loads==requests)
    assert(scene.regions<=budget and scene.count==scene.regions)
    assert(scene.pending>=0 and scene.pending<=budget)
    peak_loads=math.max(peak_loads,requests-before)
    peak_regions=math.max(peak_regions,scene.regions)
    peak_pending=math.max(peak_pending,scene.pending)
    local result,err=spatial.compile(owner,v,mask,'')
    assert(result==scene and not err,err)
    check()
    if n%10000==0 then
        assert(population(scene.cache)==scene.regions)
        assert(population(scene.active)<=9 and #scene.plan.queue<=budget)
        collectgarbage('collect')
        local live=collectgarbage('count')
        warm=warm or live
        peak_live=math.max(peak_live or live,live)
        print(('%d,%d,%d,%d,%d,%d,%.2f'):format(n,scene.loads,scene.evictions,
            scene.regions,scene.projections,owner.reused,live))
        -- Bound live Lua objects, not the OS allocator's retained working set.
        assert(live<initial+1024 and live<warm+256,'unexpected live heap growth')
    end
end
assert(max_x==width-v.cols and jumps>=80 and switches>=800 and edge_requests>0)
assert(scene.evictions>10000 and peak_regions==budget and peak_loads==rate)
assert(drops>300 and resets>=80 and owner.reused>1000)
assert(scene.projections+owner.reused==frames)
print(('PASS %d simulated frames, max_x=%d, jumps=%d, z_changes=%d, drops=%d, resets=%d, edge_loads=%d')
    :format(frames,max_x,jumps,switches,drops,resets,edge_requests))
print(('peak_regions=%d, peak_pending=%d, peak_loads_per_frame=%d, initial_kib=%.2f, warm_kib=%.2f, peak_post_gc_kib=%.2f, seconds=%.2f')
    :format(peak_regions,peak_pending,peak_loads,initial,warm,peak_live,os.clock()-start))
