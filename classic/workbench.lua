--@ module=true
-- A stroke is one undo transaction. The canvas uses room-local coordinates,
-- not coordinates from the viewport or the whole building's bounding box.
-- Pre-0.52 callers may still use a 512-cell exporter.
local function capacity(e) return e.capacity==4096 and 4096 or e.capacity==2048 and 2048 or 512 end
local function offset(x,y) return y*128+x end
local function line(x0,y0,x1,y1,put)
    local dx,dy=math.abs(x1-x0),-math.abs(y1-y0)
    local sx,sy=x0<x1 and 1 or -1,y0<y1 and 1 or -1
    local err=dx+dy
    while true do
        put(x0,y0)
        if x0==x1 and y0==y1 then break end
        local e=2*err
        if e>=dy then err=err+dy;x0=x0+sx end
        if e<=dx then err=err+dx;y0=y0+sy end
    end
end
function bounds(s,x,y) return x>=0 and y>=0 and x<s.w and y<s.h end
function cell(s,x,y)
    if not bounds(s,x,y) then return '.' end
    return s.rows[y+s.y+1]:sub(x+s.x+1,x+s.x+1)
end
function key(s,shared,roof,x,y)
    local c=cell(s,x,y)
    if (c~='#' and c~='o') or shared[offset(x,y)] then return end
    local face=roof and 'roof' or c=='#' and 'wall' or 'floor'
    return s.id..':'..x..'x'..y..':'..face,c
end
function earlier(p,s)
    if p.v~=s.v then return p.v<s.v end
    if p.u~=s.u then return p.u<s.u end
    if p.h~=s.h then return p.h<s.h end
    if p.w~=s.w then return p.w<s.w end
    return p.i<s.i
end
function find(list,x,y,z)
    local best,n
    for i,s in ipairs(list) do
        if s.z==z and cell(s,x-s.u,y-s.v)~='.' and (not best or earlier(s,best)) then best,n=s,i end
    end
    if best then return n,x-best.u,y-best.v end
end
function lookup(e,x,y)
    if e.gate and not e.gate(x,y) then return end
    return key(e.s,e.shared,e.roof,x,y)
end
local function pattern(e)
    local m=e.motif
    if m.aperiodic then
        local at=reqscript('internal/anvilweave/ascii-v1/paintbox').at
        local o=e.origin or {}
        local u,v=(o.x or 0)+(e.s.u or 0),(o.y or 0)+(e.s.v or 0)
        return function(x,y) return at(m,u+x,v+y) end
    end
    return function(_,_,x,y) return m[1+x%m.w+(y%m.h)*m.w] end
end
-- Single stamp is indivisible, including across room ownership and HUD edges.
local function stamp(e,x,y)
    local m,rows,sample=e.motif,{},pattern(e)
    local _,material=lookup(e,x,y)
    for v=0,m.h-1 do for u=0,m.w-1 do
        local k,c=lookup(e,x+u,y+v)
        if not k or c~=material then return nil,'stamp_blocked' end
        rows[#rows+1]={e.tiles,k,sample(x+u,y+v,u,v)}
    end end
    return rows
end
local function fill(e,x,y,check)
    local first,material=lookup(e,x,y)
    if not first then return nil,'blocked' end
    local from=e.tiles[first]
    if not e.motif and from==e.ink then return {} end
    local todo,seen,out={},{},{}
    local function visit(u,v)
        local id,c=lookup(e,u,v)
        if id and c==material and not seen[id] and e.tiles[id]==from then
            seen[id]=true
            todo[#todo+1]={u,v}
            out[#out+1]={e.tiles,id,e.ink}
        end
    end
    visit(x,y)
    for i,p in ipairs(todo) do
        if check and i%64==0 then check('fill',i,#todo) end
        if #out>capacity(e) then return nil,'too_many_tiles' end
        visit(p[1]+1,p[2]);visit(p[1]-1,p[2])
        visit(p[1],p[2]-1);visit(p[1],p[2]+1)
    end
    -- Resolve only after the flood fits. A rejected fill of a huge area
    -- must not generate hundreds of dynamic tiles merely to discard them.
    if e.motif then
        local sample=pattern(e)
        for i,p in ipairs(todo) do
            out[i][3]=sample(p[1],p[2],p[1]-x,p[2]-y)
            if check then check('fill',i,#todo) end
        end
    end
    return out
end
local function copy(e,a,b,x,y)
    local left,top=math.min(a,x),math.min(b,y)
    local clip={roof=e.roof,w=math.abs(x-a)+1,h=math.abs(y-b)+1}
    local layer=e.layers and e.layers[e.layer]
    local mask=layer and layer.mask
    for v=top,top+clip.h-1 do for u=left,left+clip.w-1 do
        local id,c=lookup(e,u,v)
        if id and (e.tiles[id] or mask and mask[id]) then
            clip[#clip+1]={u-left,v-top,c,e.tiles[id],mask and mask[id]}
        end
    end end
    if #clip==0 then return nil,'empty_box' end
    e.clip=clip
    return #clip
end
local function paste(e,x,y)
    local clip=e.clip
    if not clip then return nil,'empty_box' end
    if e.roof~=clip.roof then return nil,'face_mismatch' end
    local layer=e.layers and e.layers[e.layer]
    local mask=layer and layer.mask
    local out={}
    for _,p in ipairs(clip) do
        local k,c=lookup(e,x+p[1],y+p[2])
        -- Reject the entire paste on a doorway, a shared wall, a different
        -- surface or outside the footprint. No partially applied motifs.
        if not k or p[3]~=c then return nil,'face_mismatch' end
        -- Mask-only selections leave the destination artwork intact.
        if p[4] then out[#out+1]={e.tiles,k,p[4]} end
        if mask then out[#out+1]={mask,k,p[5]} end
    end
    return out
end
-- Limit the union of layer keys, including hidden artwork. Switching
-- layers does not consume a new position or invalidate the undo stack.
local function other(e,k,target)
    for _,l in ipairs(e.layers) do
        if l.tiles~=target and l.tiles[k] or l.mask and l.mask~=target and l.mask[k] then return true end
    end
    return false
end
local function used(e)
    if not e.layers then return e.count end
    if e.sliced and e.capacity==4096 and e.inkCount~=nil then return e.inkCount end
    return reqscript('internal/anvilweave/ascii-v1/layers').count(e)
end
function matching(e,source,target,whole)
    if not source or not e.tiles[source] or e.tiles[source]==target then return {} end
    local scope=e.s.id..':'
    local face=source:match(':[a-z]+$')
    local rows={}
    for k,v in pairs(e.tiles) do
        if v==e.tiles[source] and k:sub(-#face)==face and (whole or k:sub(1,#scope)==scope) then
            rows[#rows+1]={e.tiles,k,target}
        end
    end
    return rows
end
function begin(e,kind,x,y,erase,check)
    local op=erase and 'Erase' or e.tool
    local mask,alpha
    local edges
    if kind=='tile' then
        e.x,e.y=x,y
        if e.tool=='Mask' then
            local layer=e.layers and e.layers[e.layer]
            if not layer or not layer.mask then return nil,'invalid_layer' end
            if layer.locked then return nil,'locked_layer' end
            if layer.group_hidden or not layer.visible or layer.opacity==0 then return nil,'hidden_layer' end
            if layer.mask_disabled then return nil,'mask_disabled' end
            if not lookup(e,x,y) then return nil,'blocked' end
            op,mask='Mask',layer.mask
            if not erase then
                local layers=reqscript('internal/anvilweave/ascii-v1/layers')
                alpha=layers.mask_value(e.maskInk==nil and 0 or e.maskInk)
                if not alpha then return nil,'invalid_mask' end
                if alpha==layers.mask_value(255) then alpha=nil end
            end
        end
        if e.tool=='Edge' or e.tool=='Edge8' then
            op=e.tool
            if not lookup(e,x,y) then return nil,'blocked' end
            local why
            local mosaic=reqscript('internal/anvilweave/ascii-v1/mosaic')
            local prepare=op=='Edge8' and mosaic.edges8 or mosaic.edges
            edges,why=prepare(e)
            if not edges then return nil,why end
        end
        if op=='Paint' and e.motif then return stamp(e,x,y) end
        if op=='Fill' then return fill(e,x,y,check) end
        if op=='Paste' then return paste(e,x,y) end
    end
    if op=='Pave' then
        if not e.motif then return nil,'need_motif' end
        if not lookup(e,x,y) then return nil,'blocked' end
    end
    e.drag={kind=kind,op=op,x=x,y=y,a=x,b=y,old={},undo={},erase=erase,used=used(e)}
    e.drag.mask,e.drag.alpha=mask,alpha
    if op=='Pave' or edges then
        local _,c=lookup(e,x,y)
        e.drag.material=c
        e.drag.chunks={}
        e.drag.edges=edges
        if op=='Pave' then e.drag.sample=pattern(e) end
    end
    return move(e,x,y)
end
-- Edge strokes can change the same cell more than once. Snapshot only
-- its first value so a whole line and its updated neighbours undo together.
local function write(e,d,k,v)
    local target=d.mask or e.tiles
    if target[k]==v then return end
    local delta=(v and 1 or 0)-(target[k] and 1 or 0)
    if delta~=0 and (not e.layers or not other(e,k,target)) then
        if d.used+delta>capacity(e) then d.limit=true;return end
        d.used=d.used+delta
    end
    if not d.old[k] then
        d.old[k]=true
        d.undo[#d.undo+1]={target,k,target[k]}
    end
    if not d.mask then e.count=e.count+delta end
    target[k]=v
    if e.markStroke then e:markStroke(d,k) end
end

local directions={{0,-1,1},{1,0,2},{0,1,4},{-1,0,8}}
local eight={directions[1],directions[2],directions[3],directions[4],
    {1,-1,16},{1,1,32},{-1,1,64},{-1,-1,128}}
local function connect(e,d,x,y)
    local set=d.edges
    local dirs=d.op=='Edge8' and eight or directions
    -- Updating a single corner can revisit one gate many times. Cache
    -- just the room/visibility lookup for this pointer event, never the
    -- painted contents or a previous view's protection decisions.
    local keys={}
    local function target(u,v)
        if not bounds(e.s,u,v) then return end
        local i=u+v*e.s.w
        if keys[i]==nil then
            local k,face=lookup(e,u,v)
            keys[i]=face==d.material and k or false
        end
        return keys[i]
    end
    local function adjacent(u,v,dir)
        local k=target(u+dir[1],v+dir[2])
        if k and set.member[e.tiles[k]] then return k end
    end
    local function refresh(u,v,k)
        local mask=0
        for _,dir in ipairs(dirs) do
            if adjacent(u,v,dir) then mask=mask|dir[3] end
        end
        write(e,d,k,set[mask])
    end
    local function paint(u,v)
        if d.limit then return end
        local k=target(u,v)
        if not k then return end
        if d.erase then
            if not set.member[e.tiles[k]] then return end
            write(e,d,k,nil)
        else refresh(u,v,k) end
        for _,dir in ipairs(dirs) do
            local near=adjacent(u,v,dir)
            if near then refresh(u+dir[1],v+dir[2],near) end
        end
    end
    -- Eight-way strokes follow the sampled line exactly. The atlas gates
    -- diagonal contacts, even for cells touched in one drag. Keep the
    -- orthogonal bridge for the four-way tool only.
    local a,b=d.x,d.y
    if a>x then a,b,x,y=x,y,a,b end
    line(a,b,x,y,function(u,v)
        if d.op=='Edge' and u~=a and v~=b and target(a,b) and target(u,v) then
            local i,j=math.min(a,u),a<u and v or b
            if target(i,j) then paint(i,j) else paint(math.max(a,u),a<u and b or v) end
        end
        paint(u,v)
        a,b=u,v
    end)
end
function move(e,x,y)
    local d=e.drag
    if not d then return end
    if d.kind=='dot' then
        if x<0 or x>=8 or y<0 or y>=12 then return end
        line(d.x,d.y,x,y,function(a,b)
            local off=(b*8+a)*4
            if not d.before then d.before=e.stamp end
            e.stamp=e.stamp:sub(1,off)..(d.erase and '\0\0\0\0' or e.pen)..e.stamp:sub(off+5)
        end)
    else
        if not bounds(e.s,x,y) then return end
        e.x,e.y=x,y
        if d.edges then
            connect(e,d,x,y)
        elseif d.op~='Box' then
            local function put(a,b,i,j)
                local k,surface=lookup(e,a,b)
                if d.material and d.material~=surface then return end
                if not k or d.old[k] then return end
                local v=i and d.sample(a,b,i,j) or e.ink
                if d.op=='Erase' then v=nil end
                if d.mask then v=d.alpha end
                write(e,d,k,v)
            end
            if d.op=='Pave' then
                -- Always phase-lock to the first press. Reverse strokes
                -- and skipped mouse events cannot shift a repeating pattern.
                local m=e.motif
                local function chunk(cx,cy)
                    local pos=cy*512+cx
                    if d.chunks[pos] then return end
                    d.chunks[pos]=true
                    for j=0,m.h-1 do for i=0,m.w-1 do
                        put(d.a+cx*m.w+i,d.b+cy*m.h+j,i,j)
                    end end
                end
                line((d.x-d.a)//m.w,(d.y-d.b)//m.h,(x-d.a)//m.w,(y-d.b)//m.h,chunk)
            else line(d.x,d.y,x,y,put) end
        end
    end
    d.x,d.y=x,y
end
function finish(e)
    local d=e.drag
    if not d then return end
    e.drag=nil
    if d.kind=='dot' then
        if d.before and d.before~=e.stamp then return {{e,'stamp',d.before}},'brush' end
    elseif (e.capacity==4096 or e.capacity==2048 or d.op=='Pave' or d.edges or d.mask) and d.limit then
        -- d.used reflects the in-progress drag. The cached count still
        -- describes the canvas before the gesture, not this temporary state.
        e.inkCount=nil
        apply(e,d.undo)
        return nil,'too_many_tiles'
    elseif d.op=='Box' then
        local n,why=copy(e,d.a,d.b,d.x,d.y)
        if n then e.tool='Paste' end
        return nil,why or 'copied',n
    else
        if e.sliced and e.capacity==4096 then d.undo.inkCount=d.used end
        return d.undo,d.limit and 'too_many_tiles' or #d.undo>0 and 'painted' or 'unchanged',#d.undo
    end
end
function apply(e,changes)
    if not changes then return end
    local count=e.count
    local undo={}
    for _,row in ipairs(changes) do
        local t,k,v=table.unpack(row)
        if t[k]~=v then
            undo[#undo+1]={t,k,t[k]}
        end
    end
    -- A paste can carry artwork and a mask at the same position. Test the
    -- final union once, restoring every value on overflow before returning.
    -- A local edit changes the union only where the last reference was
    -- erased or the first was added. Count each affected key once even when
    -- a paste writes several planes and masks. Structural changes and large
    -- batches still use the authoritative complete count.
    local prior=e.inkCount
    local touched
    if prior and e.sliced and e.capacity==4096 and e.layers and #changes<=512 then
        touched={}
        for _,row in ipairs(changes) do
            local t,k,v=row[1],row[2],row[3]
            if t==e and k=='layers' then touched=nil;break end
            if t~=e and t~=e.zones and (t[k]==nil)~=(v==nil) and touched[k]==nil then
                touched[k]=other(e,k,nil) or false
            end
        end
    end
    -- A batch may touch one tile more than once. Apply the delta to
    -- the immediate predecessor, while undo retains the original values.
    for _,row in ipairs(changes) do
        local t,k,v=row[1],row[2],row[3]
        if t==e.tiles then count=count+(v and 1 or 0)-(t[k] and 1 or 0) end
        t[k]=v
    end
    local occupied
    if touched then
        occupied=prior
        for k,was in pairs(touched) do
            local active=other(e,k,nil) or false
            if active~=was then occupied=occupied+(active and 1 or -1) end
        end
    else
        e.inkCount=nil
        occupied=e.layers and used(e) or count
    end
    if occupied>capacity(e) then
        e.inkCount=prior
        for _,row in ipairs(undo) do row[1][row[2]]=row[3] end
        return nil,'too_many_tiles'
    end
    if e.sliced and e.capacity==4096 then
        e.inkCount,undo.inkCount=occupied,occupied
    end
    e.count=count
    return undo
end
