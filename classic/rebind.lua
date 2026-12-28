--@ module=true
-- aw-fort-project-1. Match the maker's survey alignment, mutual floor
-- overlap, and shared-wall ownership. No map, file or texture access here.
local themes={vault=true,frost=true,grove=true,ember=true}
local function keys(s)
    local out={}
    for k in s:gmatch('%S+') do out[k]=true end
    return out
end
local uses=keys('Unknown Bedroom DiningHall Dormitory Office Tomb Barracks MeetingArea Hospital Tavern Temple Library Guildhall Workshop Furnace Stockpile')
local layoutFields=keys('format width height depth buildings anchor')
local roomFields=keys('x y z width height levels uses pins group')
local function record(v,allowed)
    assert(type(v)=='table')
    for k in pairs(v) do assert(allowed[k]) end
end
local function integer(n,lo,hi)
    assert(type(n)=='number' and math.tointeger(n) and n>=lo and n<=hi)
    return math.tointeger(n)
end
local function array(v,lo,hi)
    assert(type(v)=='table')
    local n=integer(#v,lo,hi)
    local count=0
    for k in pairs(v) do integer(k,1,n);count=count+1 end
    assert(count==n)
    return n
end
local function pin(v)
    assert(type(v)=='string' and #v==16 and not v:find('[^0-9a-f]'))
end
local function pixels(v)
    assert(type(v)=='string' and #v==512 and not v:find('[^A-Za-z0-9+/]'))
end
local function cell(s,x,y)
    local row=s.rows[y-s.y+1]
    if row and x>=s.x then return row:byte(x-s.x+1) end
end
local function key(x,y,z) return (z*1024+y)*1024+x end

-- Exterior flood only. Enclosed courtyards may have '.' cells.
local function enclosed(rows,w,h,check)
    local seen,q={},{}
    local function add(x,y)
        if x<1 or x>w or y<1 or y>h then return end
        local c=rows[y]:byte(x)
        assert(c~=111)
        local k=(y<<8)|x
        if c==46 and not seen[k] then seen[k]=true;q[#q+1]=k end
    end
    for x=1,w do add(x,1);add(x,h) end
    for y=2,h-1 do add(1,y);add(w,y) end
    for i,k in ipairs(q) do
        if check and i%512==0 then check() end
        local x,y=k&255,k>>8
        add(x-1,y);add(x+1,y);add(x,y-1);add(x,y+1)
    end
end

local function before(a,b)
    if a.v~=b.v then return a.v<b.v end
    if a.u~=b.u then return a.u<b.u end
    if a.bottom~=b.bottom then return a.bottom<b.bottom end
    if a.right~=b.right then return a.right<b.right end
    return a.i<b.i
end

local function survey(data,check)
    record(data,layoutFields)
    assert(data.format=='aw-fort-1')
    local w,h,d=integer(data.width,1,1024),integer(data.height,1,1024),integer(data.depth,1,1024)
    array(data.buildings,1,512)
    local out={slots={},owner={},pins={},count=0}
    local total=0
    for i,b in ipairs(data.buildings) do
        if check then check() end
        record(b,roomFields)
        local width,height=integer(b.width,3,128),integer(b.height,3,128)
        local n=array(b.levels,1,4)
        local x,y,z=integer(b.x,0,w-width),integer(b.y,0,h-height),integer(b.z,0,d-n)
        total=total+width*height*n
        assert(total<=262144)
        if b.group~=nil then integer(b.group,1,512) end
        if b.pins~=nil then array(b.pins,n,n) end
        if b.uses~=nil then array(b.uses,n,n) end
        for j,rows in ipairs(b.levels) do
            if b.uses then assert(uses[b.uses[j]]) end
            array(rows,height,height)
            local s={id=(i-1)..':'..(j-1),i=i,x=x,y=y,z=z+j-1,rows=rows,
                u=w,v=h,right=0,bottom=0,size=0}
            for r,row in ipairs(rows) do
                if check and r%8==1 then check() end
                assert(type(row)=='string' and #row==width and not row:find('[^#+.o]'))
                local left=row:find('[^.]')
                if left then
                    s.u,s.v=math.min(s.u,x+left-1),math.min(s.v,y+r-1)
                    s.right,s.bottom=math.max(s.right,x+#row:gsub('%.+$','')-1),y+r-1
                end
            end
            enclosed(rows,width,height,check)
            for r,row in ipairs(rows) do
                if check and r%8==1 then check() end
                for col in row:gmatch('()[^.]') do
                    local c=row:byte(col)
                    local tx,ty=x+col-1,y+r-1
                    local k=key(tx,ty,s.z)
                    local prior=out.owner[k]
                    if prior then assert(c~=111 and cell(prior,tx,ty)==c) end
                    if not prior or before(s,prior) then out.owner[k]=s end
                    if c==111 then s.size=s.size+1 end
                end
            end
            assert(s.size>0)
            if b.pins then
                local id=b.pins[j]
                pin(id);assert(not out.pins[id]);out.pins[id]=s
            end
            out.slots[s.id]=s
            out.count=out.count+1
        end
    end
    return out
end

local function vote(s,t,n)
    if n>(s.best or 0) then s.best,s.match=n,t
    elseif s.best==n then s.match=nil end
end
local function overlap(old,fresh,dx,dy,dz,check)
    for _,s in pairs(fresh.slots) do
        local tally={}
        local z=s.z+dz
        if z>=0 and z<1024 then
            for r,row in ipairs(s.rows) do
                if check and r%8==1 then check() end
                local y=s.y+r-1+dy
                for col in row:gmatch('()o') do
                    local x=s.x+col-1+dx
                    if x>=0 and y>=0 and x<1024 and y<1024 then
                        local t=old.owner[key(x,y,z)]
                        if t and cell(t,x,y)==111 then tally[t]=(tally[t] or 0)+1 end
                    end
                end
            end
        end
        for t,n in pairs(tally) do vote(s,t,n);vote(t,s,n) end
    end
    local matches={}
    for id,s in pairs(old.slots) do
        local t=s.match
        if t and t.match==s and 2*s.best>math.min(s.size,t.size) then matches[id]=t end
    end
    return matches
end

local function surface(map,s,u,v,face)
    if u<0 or v<0 then return end
    local x,y=s.u+u,s.v+v
    local c=cell(s,x,y)
    if c~=35 and c~=111 or map.owner[key(x,y,s.z)]~=s then return end
    if face=='roof' or face==(c==35 and 'wall' or 'floor') then return c end
end
local function anchor(a)
    record(a,keys('site x y z'))
    pin(a.site)
    for _,k in ipairs{'x','y','z'} do integer(a[k],0,4095) end
end
local function shift(a,b) return (math.tointeger(b)-math.tointeger(a)+2048)%4096-2048 end

-- Region browsing repeatedly checks one immutable survey against a live
-- layout. Compare against a bounded, validated copy rather than trusting
-- table identity. Even an in-place change must rerun ownership matching.
local function sameLayout(known,current,check)
    local compared=0
    local function equal(a,b)
        if type(a)~='table' then return a==b end
        if type(b)~='table' then return false end
        for k,v in pairs(a) do
            if not equal(v,b[k]) then return false end
            compared=compared+1
            if check and compared%512==0 then check() end
        end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    return equal(known,current)
end
local function frozenLayout(t)
    local out={}
    for k,v in pairs(t) do out[k]=type(v)=='table' and frozenLayout(v) or v end
    return out
end
local function migrate_project(doc,layout,inspect,check,verified,preview,priority,box,owns,maxTiles,reader)
    maxTiles=maxTiles or 4096
    record(doc,keys('format layout base zones tiles stamp layers stack'))
    assert(doc.format=='aw-fort-project-1')
    local a,b=doc.layout.anchor,layout.anchor
    if not a or not b then return nil,'missing_anchor' end
    anchor(a);anchor(b)
    if a.site~=b.site then return nil,'different_site' end
    local base=doc.base
    record(base,keys('id theme color trim flags'))
    assert(type(base.id)=='string' and #base.id<=48 and base.id:match('^[a-z][a-z0-9_-]*$'))
    assert(themes[base.theme] and type(base.color)=='string' and #base.color==7 and base.color:match('^#%x+$'))
    assert(type(base.trim)=='boolean' and type(base.flags)=='boolean')
    if doc.stamp~=nil then pixels(doc.stamp) end
    local old
    if reader and reader.old then
        assert(sameLayout(reader.layout,doc.layout,check))
        old=reader.old
    else
        old=survey(doc.layout,check)
        if reader then
            local frozen=frozenLayout(doc.layout)
            for _,s in pairs(old.slots) do
                s.rows=frozen.buildings[s.i].levels[s.z-frozen.buildings[s.i].z+1]
            end
            reader.layout,reader.old=frozen,old
        end
    end
    array(doc.zones,0,old.count)
    local exact=inspect or reader and sameLayout(reader.layout,layout,check)
    local fresh=exact and old or survey(layout,check)
    local dx,dy,dz=shift(a.x,b.x),shift(a.y,b.y),shift(a.z,b.z)
    -- Common pins locate a storey's occupied corner, including setbacks.
    -- A moved corner can have a new pin, but shared ones must agree.
    for id,t in pairs(fresh.pins) do
        local s=old.pins[id]
        if s and (s.u-t.u~=dx or s.v-t.v~=dy or s.z-t.z~=dz) then
            return nil,'inconsistent_anchor'
        end
    end
    -- overlap updates vote counters; never modify a reusable index.
    if reader and not exact then old=survey(doc.layout,check) end
    local matches=exact and old.slots or overlap(old,fresh,dx,dy,dz,check)
    local zones,seen={},{}
    for _,pair in ipairs(doc.zones) do
        array(pair,2,2)
        local id,theme=pair[1],pair[2]
        assert(old.slots[id] and themes[theme] and not seen[id])
        seen[id]=true
        local t=matches[id]
        if t then zones[#zones+1]={t.id,theme} end
    end
    -- Match each position only once, including positions that currently
    -- occur only on hidden layers. A dropped surface drops all its layers.
    local function destination(id)
        local ref,x,y,face=id:match('^(%d+:%d+):(%d+)x(%d+):(%a+)$')
        local s,t=old.slots[ref],matches[ref]
        assert(s and #x<=3 and #y<=3 and tostring(tonumber(x))==x and tostring(tonumber(y))==y)
        x,y=tonumber(x),tonumber(y)
        local source=assert(surface(old,s,x,y,face))
        if t then
            local u,v=s.u+x-t.u-dx,s.v+y-t.v-dy
            if surface(fresh,t,u,v,face)==source then
                return t.id..':'..u..'x'..v..':'..face
            end
        end
        return false
    end
    local positions,total,moved={},0,#zones
    local remapped=false
    local function transfer(list,decode_mask)
        array(list,0,maxTiles)
        local data,source={},{}
        for j,pair in ipairs(list) do
            if check and j%32==0 then check() end
            array(pair,2,2)
            local id,art=pair[1],pair[2]
            assert(type(id)=='string' and #id<=24 and not source[id])
            if decode_mask then source[id]=assert(decode_mask(art))
            else pixels(art);source[id]=art end
            local dest=positions[id]
            if dest==nil then
                total=total+1
                assert(total<=maxTiles)
                dest=destination(id)
                positions[id]=dest
                if dest~=id then remapped=true end
                if dest then moved=moved+1 end
            end
            if dest then data[#data+1]={dest,art} end
        end
        return data,source
    end
    local tiles,flat=transfer(doc.tiles)
    local out={format=doc.format,layout=layout,base={},zones=zones,tiles=tiles,stamp=doc.stamp}
    for k,v in pairs(base) do out.base[k]=v end
    if doc.layers~=nil or doc.stack~=nil then
        local custom=doc.stack~=nil
        assert(not custom or doc.layers==nil)
        local field=custom and 'stack' or 'layers'
        array(doc[field],custom and 1 or 3,custom and 8 or 3)
        local fields=keys(custom and 'tiles visible opacity locked name group group_hidden blend mask mask_inverted mask_disabled brightness contrast saturation warmth strength effect effects_disabled clip seam rough transition'
            or 'tiles visible opacity')
        local layers=reqscript('internal/anvilweave/ascii-v1/layers')
        local source,updated={layers={}},{}
        for i,p in ipairs(doc[field]) do
            record(p,fields)
            assert(type(p.visible)=='boolean')
            local opacity=integer(p.opacity,0,100)
            local data,raw=transfer(p.tiles)
            source.layers[i]={tiles=raw,visible=p.visible,opacity=opacity}
            updated[i]={tiles=data,visible=p.visible,opacity=opacity}
            if custom then
                assert(type(p.locked)=='boolean' and (p.name==nil or layers.valid_name(p.name)))
                updated[i].name,updated[i].locked=p.name,p.locked
                if p.mask~=nil then
                    updated[i].mask,source.layers[i].mask=transfer(p.mask,layers.mask_decode)
                end
                for _,layer in ipairs{source.layers[i],updated[i]} do
                    layers.copy_settings(layer,p)
                    layer.group,layer.group_hidden,layer.blend=p.group,p.group_hidden,p.blend
                    layer.mask_disabled,layer.mask_inverted=p.mask_disabled,p.mask_inverted
                end
            end
        end
        if custom then assert(layers.valid_stack(source.layers)) end
        -- A stale composite must never override edits in either direction,
        -- even if this expansion removes the mismatched tile.
        if not verified then
            local keys={}
            for id in pairs(positions) do keys[#keys+1]=id end
            if type(priority)~='string' or not fresh.slots[priority] then priority=nil end
            if preview or priority then
                -- Compare the surface before x/y. A roof directly over a floor
                -- must not restart the sample on every alternate cell.
                -- Rank by destination, never by the old room number after a
                -- survey change. No preview is exposed for remapped cells.
                local left,top,right,bottom
                if priority and type(box)=='table' then
                    local x,y=math.tointeger(box.x),math.tointeger(box.y)
                    local w,h=math.tointeger(box.w),math.tointeger(box.h)
                    if x and y and w and h and w>0 and h>0 then
                        left,top,right,bottom=x,y,x+w,y+h
                    end
                end
                local ranks={}
                for i,k in ipairs(keys) do
                    local slot,floor,x,y,face=k:match('^(%d+):(%d+):(%d+)x(%d+):(%a+)$')
                    local room,inView=1,1
                    if priority and positions[k] then
                        local id,u,v=positions[k]:match('^(%d+:%d+):(%d+)x(%d+):')
                        if id==priority then
                            room=0
                            u,v=tonumber(u),tonumber(v)
                            if left and u>=left and u<right and v>=top and v<bottom then
                                inView=0
                            end
                        end
                    end
                    ranks[k]=('%d/%04d/%04d/%s/%d/%03d/%03d'):format(
                        room,slot,floor,face=='roof' and 'r' or 'p',inView,x,y)
                    if check and i%32==0 then check() end
                end
                table.sort(keys,function(a,b)return ranks[a]<ranks[b] end)
            end
            for n,id in ipairs(keys) do
                if not owns or owns(id) then assert(flat[id]==layers.composite(source,id,check)) end
                -- Only expose already verified cells, and never approximate
                -- the boundary of a room that has since moved or expanded.
                if preview and not remapped and flat[id] then preview(id,flat[id],n,total) end
                if check then check('validate',n,total) end
            end
        end
        -- Template and pack consumers work on a standalone flat copy.
        if not inspect then
            out[field]=updated
            -- A changed footprint can remove a neighbor and change a
            -- surviving seam. Never re-use the old flat art in that case.
            for _,plane in ipairs(updated) do
                if remapped and ((plane.seam or 0)>0 or (plane.transition or 'off')~='off') then
                    assert(layers.write({layers=layers.open(out),capacity=maxTiles},out,check))
                    break
                end
            end
        end
    end
    if inspect then
        return out,nil,function(id,x,y,face)
            local room=old.slots[id]
            return room and surface(old,room,x,y,face)
        end
    end
    return out,nil,{moved=moved,skipped=#doc.zones+total-moved,remapped=remapped}
end

-- Only the interior has a complete neighborhood. Check the halo's
-- ownership and raw layers, but never expose or trust its flat pixels.
local function partial(doc,layout,check,owns,reader)
    if type(owns)~='function' then return nil,'invalid_project' end
    local ok,out,why,stats=pcall(migrate_project,doc,layout,false,check,false,nil,nil,nil,owns,nil,reader)
    if not ok or not out or stats.skipped~=0 or stats.remapped then
        return nil,ok and why or 'invalid_project'
    end
    return out,nil,stats
end

function migrate_region(doc,layout,check,owns)
    return partial(doc,layout,check,owns)
end
-- Owned by one private vault directory. Releasing it also releases the
-- owner grid; no mutable index or restoration token escapes this closure.
function region_reader()
    local reader={}
    return function(doc,layout,check,owns) return partial(doc,layout,check,owns,reader) end
end

-- Copy only the edits. The survey is shared and read-only. This keeps
-- template placement and migration on exactly the same ownership rules.
function validated_project(doc,check)
    if type(doc)~='table' then return nil,'invalid_project' end
    local ok,out,why,owns=pcall(migrate_project,doc,doc.layout,true,check)
    if not ok then return nil,'invalid_project' end
    return out,why,owns
end

function contour_valid(rows,use,style)
    if not uses[use] or style~=nil and not themes[style] then return false end
    local ok=pcall(function()
        local h=array(rows,3,128)
        local w=integer(#rows[1],3,128)
        local floor
        for _,r in ipairs(rows) do
            assert(type(r)=='string' and #r==w and not r:find('[^#+.o]'))
            floor=floor or r:find('o')
        end
        assert(floor)
        enclosed(rows,w,h)
    end)
    return ok
end

-- Keep the 8 MiB limit for legacy callers. Explicit 2048 and 4096 modes permit 16 and 32 MiB.
-- Whitelists and bounded arrays also cap the decoded payload here.
function migrate(doc,layout,bytes,check,capacity)
    if bytes~=nil and (type(bytes)~='number' or bytes<0 or bytes>(capacity==4096 and 33554432 or capacity==2048 and 16777216 or 8388608)) then return nil,'invalid_project' end
    local ok,out,why,stats=pcall(migrate_project,doc,layout,false,check,false,nil,nil,nil,nil,capacity==4096 and 4096 or 2048)
    if not ok then return nil,'invalid_project' end
    return out,why,stats
end

-- One bounded exact-byte match, private to this module. Never trust a
-- filename, mtime, backup header or an editable document table as a hit.
-- Replay placement and site checks even on a hit. A changed footprint
-- recomputes affected filters after the verified source has been moved.
local lastValidated,lastDecoded,staged
-- One private read-ahead slot. This never grants a cache hit for validation.
-- All paths use the current file's exact bytes before consuming it.
function forget_stage() staged=nil end
function forget_cache() lastValidated,lastDecoded,staged=nil,nil,nil end
function prefetch(path,task,check)
    staged=nil
    local file=io.open(path,'rb')
    if not file then return nil,'missing' end
    task.file=file
    local len=file:seek('end')
    if not len then return nil,'read_failed' end
    if len>33554432 then return nil,'project_too_large' end
    if not file:seek('set',0) then return nil,'read_failed' end
    -- Warm files are cheap to compare. Changed content always re-parses.
    if lastDecoded and len==#lastValidated then
        local same=true
        for i=1,len,32768 do
            if file:read(32768)~=lastValidated:sub(i,i+32767) then same=false;break end
            if check then check('read',math.min(i+32767,len),len) end
        end
        if same then return 'warm' end
        if not file:seek('set',0) then return nil,'read_failed' end
    end
    local stream=reqscript('internal/anvilweave/ascii-v1/stream')
    local doc,why,bytes=stream.read(function(n)return file:read(n)end,33554432,check,len)
    if type(doc)~='table' then return nil,why or 'invalid_project' end
    staged={doc=doc,bytes=bytes}
    return 'parsed'
end
function load_bytes(bytes,layout,check,preview,priority,box)
    if type(bytes)~='string' or #bytes>33554432 then return nil,'invalid_project' end
    -- Keep the private parsed input, never the mutable result returned to
    -- the editor. migrate_project only copies scalar marks out of this table.
    local prior=bytes==lastValidated and lastDecoded
    local from_stage=staged and staged.bytes==bytes
    if from_stage then prior=staged.doc end
    staged=nil
    if not prior then
        if check and (preview or bytes:sub(1,1)=='{') then
            prior=reqscript('internal/anvilweave/ascii-v1/stream').decode(bytes,check,33554432)
            if not prior then return nil,'invalid_project' end
        else
            local ok
            ok,prior=pcall(require('json').decode,bytes)
            if not ok then return nil,'invalid_project' end
        end
    end
    if check then check('layout') end
    local hit=bytes==lastValidated
    local valid,out,why,stats=pcall(migrate_project,prior,layout,false,check,hit,preview,priority,box)
    if not valid then return nil,'invalid_project' end
    if out then
        lastValidated,lastDecoded=bytes,#bytes<=4194304 and prior or nil
        stats.verified_hit=hit
        stats.prefetched=from_stage or false
    end
    return out,why,stats
end
