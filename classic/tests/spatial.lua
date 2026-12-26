-- Stock Lua 5.3 differential test. Run the same operations against the real
-- spatial index and the older retained path, and independently replay the
-- author's ordered rows through onFrame. No DLL, renderer or game involved.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
-- Pass an optional integer seed as the first script argument to replay a run.
local initial_seed=arg[1] and assert(math.tointeger(arg[1]),'expected integer seed') or 0x58a40
local seed=initial_seed
local function random(n)
    seed=(1664525*seed+1013904223)&0xffffffff
    return (seed>>8)%n
end
local calls,frames,patches,commands=0,0,0,0

-- Reference implementation of the binary driver.project contract. Decode
-- every record independently and compare directly against each screen rect.
local function project(data,meta,rects)
    calls=calls+1
    assert(#data%12==0 and #meta==48 and #rects%16==0)
    local left,top,ox,oy,w,h,x1,y1,x2,y2,mx,my=
        string.unpack('<i4i4I4I4I4I4I4I4I4I4i4i4',meta)
    local out,hidden={},0
    for i=1,#data,12 do
        local x,y,index,slot,alpha=string.unpack('<I4I4I2BB',data,i)
        if x>=x1 and x<=x2 and y>=y1 and y<=y2 and alpha~=0 and (x~=mx or y~=my) then
            local col,row,covered=x-left,y-top,false
            for j=1,#rects,16 do
                local a,b,width,height=string.unpack('<I4I4I4I4',rects,j)
                if col>=a and col<a+width and row>=b and row<b+height then covered=true;break end
            end
            if covered then hidden=hidden+1
            else
                out[#out+1]=string.pack('<I2I2I2I2I2BB',ox+col*w,oy+row*h,w,h,index,slot,alpha)
            end
        end
    end
    return table.concat(out),hidden
end

local c={}
local mi={options={},squads={},bottom_mode_selected=-1,current_hover=-1}
local p={dimx=102,dimy=48,mouse_x=-1,mouse_y=-1}
local r={}
local ui={x1=0,y1=0,width=p.dimx,height=p.dimy}
local g={gps=p,game={main_interface=mi},world={viewport={corner=c}},enabler={renderer=r}}
local function camera(x,y,z)
    c.x,c.y,c.z=x,y,z
    g.window_x,g.window_y,g.window_z=x,y,z
end
local function resize(w,h,ox,oy)
    p.tile_pixel_x,p.tile_pixel_y,r.dispx_z,r.dispy_z=w,h,w,h
    r.origin_x,r.origin_y=ox,oy
    r.cur_w,r.cur_h=ox+p.dimx*w,oy+p.dimy*h
    p.screen_pixel_x,p.screen_pixel_y=r.cur_w,r.cur_h
end
camera(24,25,1)
resize(8,12,0,4)
local function instance(helper)
    local service,packet
    local owner={id='fixture'}
    function owner:onRender(_,fn)self.fn=fn end
    function owner:offRender()self.fn=nil end
    local driver={project=helper,atlas=function()end,clear=function()end,
        info=function()return 'software 1 1 1 36 0' end,
        status=function()return 'ok 816 580 0 0 0 0 0 0 0 0' end,
        submit=function(data)packet=data end}
    local overlay={isOverlayEnabled=function()return true end,
        get_state=function()return {db={},config={}} end}
    local modules={
        anvilweave={API=1,check=function()return true end,mod=function()return owner end},
        hosts={info=function()return {platform='windows',df='53.18',dfhack='53.18-r1'} end,
            dimensions=function()return 149,92,3 end},
        runtime={ready=function()return true end,has_client=function()return true end},
        registry={script_origin=function()return '@fixture.lua' end},
        render={attach_classic=function(s)service=s;return true end,
            stage_classic=function(f,_,b)f[#f+1]=b end,reserve_classic=function()return true end},
        sha256={digest=function()return '@DLL_SHA256@' end},
        ['media-files']={relative=function(path)return path end,
            read_file=function()
                return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',128,16)..string.rep('\0',9)
            end},
    }
    local map=setmetatable({
        df={global=g,viewscreen_dwarfmodest={is_instance=function()return true end}},
        dfhack={
            screen={inGraphicsMode=function()return false end},
            findScript=function()return 'mock/anvilweave-ascii.lua' end,
            gui={getCurFocus=function()return {'dwarfmode/Default'} end,
                getCurViewscreen=function()return {} end,
                getDwarfmodeViewDims=function()return {map_x1=0,map_y1=0,map_x2=p.dimx-1,map_y2=p.dimy-1} end},
        },
        reqscript=function(path)
            if path=='internal/anvilweave/ascii-v1/spatial' then
                assert(helper,'unexpected spatial import by reference renderer')
                local mod=setmetatable({},{__index=_G})
                assert(loadfile(dir..'/../spatial.lua','t',mod))()
                return mod
            end
            return assert(modules[path:match('[^/]+$')])
        end,
        require=function(name)
            if name=='plugins.overlay' then return overlay end
            assert(name=='gui')
            return {get_interface_rect=function()return ui end}
        end,
        io={open=function()return {read=function()return 'fixture' end,close=function()end} end},
        package={loadlib=function()return function()return driver end end},
    },{__index=_G})
    assert(loadfile(dir..'/../anvilweave-ascii.lua','t',map))()
    local h=assert(map.open(owner))
    assert(map.capability().native_projection==(helper~=nil))
    assert(h:atlas('a','first.png',16,16)==8 and h:atlas('b','second.png',16,16)==8)
    return h,function(rects,expected_error)
        local f={}
        packet=nil
        owner.fn(f)
        service.present(f,false,rects)
        local info=h:status()
        assert(packet and info.error==expected_error and map.stats().last_batch~='host_error',info.error or 'render error')
        return packet,info
    end
end

local indexed,indexed_frame=instance(project)
local legacy,legacy_frame=instance()
local direct,direct_frame=instance()
local rows={}
assert(direct:onFrame(function()return rows end))
local function replace(list)
    rows=list
    assert(indexed:setTiles(rows))
    assert(legacy:setTiles(rows))
end
local function patch(changes,removals)
    assert(indexed:patchTiles(changes,removals))
    assert(legacy:patchTiles(changes,removals))
    patches=patches+1
    -- Simple ordered-list model. Never use the renderer's page/index tables.
    local edits,next_rows={},{}
    for _,id in ipairs(removals) do edits[id]=false end
    for _,t in ipairs(changes) do edits[t.id]=t end
    for _,t in ipairs(rows) do
        local updated=edits[t.id]
        if updated~=false then next_rows[#next_rows+1]=updated or t end
        edits[t.id]=nil
    end
    for _,t in ipairs(changes) do
        if edits[t.id] then next_rows[#next_rows+1]=t end
    end
    rows=next_rows
end
local function check(rects)
    frames=frames+1
    rects=rects or {}
    local actual,status=indexed_frame(rects)
    local previous,old=legacy_frame(rects)
    local expected,ref=direct_frame(rects)
    if actual~=expected or previous~=expected then
        local offset=1
        while offset<=#expected and actual:byte(offset)==expected:byte(offset)
            and previous:byte(offset)==expected:byte(offset) do offset=offset+1 end
        error(('frame %d seed %d at (%d,%d,%d) first difference at byte %d, indexed %d old %d expected %d')
            :format(frames,initial_seed,c.x,c.y,c.z,offset,#actual,#previous,#expected))
    end
    assert(status.retained==#rows and status.visible*12==#expected)
    assert(status.occluded==old.occluded and status.occluded==ref.occluded)
    assert(status.candidates<=#rows and status.candidates>=status.visible+status.occluded)
    commands=commands+status.visible
    return status
end
local function tile(id,x,y,z,layer,alpha)
    return {id=id,atlas=random(2)==0 and 'a' or 'b',index=random(8),
        x=x,y=y,z=z,layer=layer,opacity=alpha}
end
local function random_tile(id)
    return tile(id,random(149),random(92),random(3),random(7)-3,random(256))
end

-- Six pages. Interleaved world buckets and exact overlaps must preserve
-- insertion order across page boundaries even with reverse-order patches.
local initial={}
for i=1,641 do
    if i%2==0 then initial[i]=tile(i,48,32,1,0,i%255)
    else initial[i]=random_tile(i) end
end
replace(initial)
local start=check()
assert(start.rebuilt_blocks==6 and calls>0)
patch({tile(257,48,32,1,0,1),tile(256,33,32,0,32767,255),
    tile(129,48,32,1,0,127),tile(128,97,32,1,-32768,255)},{})
local changed=check()
assert(changed.rebuilt_blocks==start.rebuilt_blocks+3)
local previous_calls=calls
assert(check().reused_frames==changed.reused_frames+1 and calls==previous_calls)
camera(25,25,1)
local pan=check()
assert(pan.entered>changed.entered and pan.rebuilt_blocks==changed.rebuilt_blocks)
camera(26,25,1)
local step=check()
assert(step.entered==pan.entered and step.exited==pan.exited and step.projections==pan.projections+1)
local shields={{21,7,12,7},{23,7,5,2}}
local masked=check(shields)
assert(masked.occluded>200)
assert(check({shields[2],shields[1]}).reused_frames==masked.reused_frames+1)

-- Move across partial map edges, change Z, resize and vary mouse position.
-- Continuous deletes plus appends trigger repeated compaction and reindexing.
local next_id=641
for i=1,384 do
    if i%8==1 then camera(random(141)-14,random(83)-10,random(3))
    else camera(c.x+random(3)-1,c.y+random(3)-1,c.z) end
    if i%13==0 then resize(6+random(9),9+random(11),random(8),random(8)) end
    p.mouse_x,p.mouse_y=random(p.dimx),random(p.dimy)
    if i%3~=0 then
        local edits,removed,seen={},{},{}
        local function pick()
            local id
            repeat id=rows[1+random(#rows)].id until not seen[id]
            seen[id]=true
            return id
        end
        for j=1,7 do edits[j]=random_tile(pick()) end
        for j=1,4 do
            removed[j]=pick()
            next_id=next_id+1
            edits[#edits+1]=random_tile(next_id)
        end
        patch(edits,removed)
    end
    local rects={}
    for j=1,i%5 do rects[j]={random(90)-3,random(44)-3,1+random(25),1+random(20)} end
    check(rects)
end

-- A highly layered scene goes through the spatial module's portable
-- projection fallback. Painter order and alpha still match both references.
camera(24,25,1)
p.mouse_x,p.mouse_y=-1,-1
local layered={}
for i=1,129 do layered[i]=tile(i,48,32,1,65-i,i) end
replace(layered)
previous_calls=calls
assert(check().visible==129 and calls==previous_calls)
assert(check({{24,7,1,1}}).occluded==129)
replace({})
assert(check().regions==0)
assert(indexed:stop() and legacy:stop() and direct:stop())

-- An invalid late page must not cause repeated encoding of earlier pages.
-- A rejected edit keeps the failure, an accepted repair restores rendering.
local faulty,draw=instance(project)
local list={}
for i=1,385 do
    list[i]={id=i,x=48,y=32,z=1,atlas='a',index=(i==385 and 7 or 0)}
end
assert(faulty:setTiles(list))
assert(#draw({})==385*12)
assert(faulty:atlas('a','first.png',128,16)==1)
local empty,failed=draw({},'tile')
assert(empty=='')
assert(not faulty:patchTiles({list[385]},{}))
for i=1,240 do
    camera(24+i%18,25,1)
    local data,again=draw({},'tile')
    assert(data=='' and again.rebuilt_blocks==failed.rebuilt_blocks)
end
list[385].index=0
assert(faulty:patchTiles({list[385]},{}))
assert(#draw({})==385*12)
assert(faulty:stop())
print('PASS retained atlas failure, 240 moving frames without rebuild, single edit recovery')
print(('PASS %d spatial differential frames, %d patches, %d mock projections, %d ordered commands (seed %d)')
    :format(frames,patches,calls,commands,initial_seed))
