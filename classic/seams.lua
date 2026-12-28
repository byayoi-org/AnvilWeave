--@ module=true
-- Work in a single room/face and read only original stamps. Never feed a
-- composite back into its neighbours, even during reverse drag or undo.
local root='internal/anvilweave/ascii-v1/'
local brush=reqscript(root..'brush')
-- Avoid a script path lookup for each masked neighbour. Resolve layers
-- on first use and keep reading the current mask for each cell.
local layers
local function mask_read(layer,key)
    layers=layers or reqscript(root..'layers')
    return layers.mask_read(layer,key)
end
-- The eight stack slots share only checked immutable pixel dependencies.
-- A verified load can reopen fresh plane tables without recomputing every
-- seam. External callers use one separate slot, bounded like each plane.
local cache={}
function clearCache() cache={} end
local offsets={{-1,0},{1,0},{0,-1},{0,1},{-1,-1},{1,-1},{-1,1},{1,1}}
local function ramp(d,r,rough,x,y)
    if d>=r then return 0 end
    if d==0 then return 128 end
    local k=128*(r-d)//r
    if rough then
        local seed=((x*19391)~(y*7529))&0xffff
        k=math.min(127,math.max(1,k+((seed*seed+seed*31)%91)-45))
    end
    return k
end
-- Inside a continuous, opaque, unmasked material, the denominator is
-- always 256^2. Precompute source offsets and the separable weights.
-- Copy the unchanged spans as byte strings. Boundary cells, patterned
-- masks, variable alpha and organic edges use the full calculation below.
local plans={}
for radius=1,3 do
    local plan={}
    plans[radius]=plan
    for y=0,11 do
        local x=0
        while x<=7 do
            local h,v=x<4 and 1 or 2,y<6 and 3 or 4
            local u=ramp(math.min(x,7-x),radius)
            local w=ramp(math.min(y,11-y),radius)
            local pos=(8*y+x)*4+1
            local row={pos=pos}
            plan[#plan+1]=row
            if u==0 and w==0 then
                x=8-radius
                row.last=(8*y+x)*4
            else
                local a,b=(8*y+7-x)*4+1,(8*(11-y)+x)*4+1
                if u==0 or w==0 then
                    row.side,row.src,row.weight=u>0 and h or v,u>0 and a or b,u+w
                else
                    row.h,row.v,row.d=h,v,4+h+(v-3)*2
                    row.a,row.b,row.c=a,b,382-pos
                    row.base,row.wx,row.wy,row.corner=(256-u)*(256-w),u*(256-w),(256-u)*w,u*w
                end
                x=x+1
            end
        end
    end
end
local byte,char=string.byte,string.char
local function interior(base,near,radius)
    local out={}
    for j,row in ipairs(plans[radius]) do
        local p=row.pos
        if row.last then
            out[j]=base:sub(p,row.last)
        elseif row.side then
            local tile=near[row.side]
            if tile.same then
                out[j]=base:sub(p,p+3)
            else
                local src,u=row.src,row.weight
                local r,g,b=byte(base,p,p+2)
                local R,G,B=byte(tile.data,src,src+2)
                out[j]=char(r+((R-r)*u+128)//256,g+((G-g)*u+128)//256,b+((B-b)*u+128)//256,255)
            end
        else
            local a,b,c=row.a,row.b,row.c
            local r0,g0,b0=byte(base,p,p+2)
            local r1,g1,b1=byte(near[row.h].data,a,a+2)
            local r2,g2,b2=byte(near[row.v].data,b,b+2)
            local r3,g3,b3=byte(near[row.d].data,c,c+2)
            local s,t,u,v=row.base,row.wx,row.wy,row.corner
            out[j]=char((r0*s+r1*t+r2*u+r3*v+32768)//65536,
                        (g0*s+g1*t+g2*u+g3*v+32768)//65536,
                        (b0*s+b1*t+b2*u+b3*v+32768)//65536,255)
        end
    end
    return table.concat(out)
end
local function interpolate(raw,neighbours,radius,rough,tx,ty,decode,encode)
    local base=decode(raw)
    local result={}
    local function add(j,x,y,weight,r,g,b,total)
        local cell=neighbours[j]
        if weight==0 or not cell then return r,g,b,total end
        local n=8*y+x+1
        local R,G,B,A=cell.data:byte(4*n-3,4*n)
        local w=weight*A*(cell.mask and cell.mask:byte(n) or 255)
        return r+R*w,g+G*w,b+B*w,total+w
    end
    for y=0,11 do for x=0,7 do
        local pos=4*(8*y+x)+1
        local red,green,blue,alpha=base:byte(pos,pos+3)
        local h,v=x<4 and 1 or 2,y<6 and 3 or 4
        local dx,dy=math.min(x,7-x),math.min(y,11-y)
        local u=neighbours[h] and ramp(dx,radius,rough,tx+(h-1),ty*12+y) or 0
        local w=neighbours[v] and ramp(dy,radius,rough,tx*8+x,ty+(v-3)) or 0
        if alpha>0 and (u>0 or w>0) and not (u==0 and neighbours[v].same or w==0 and neighbours[h].same) then
            local sum=(256-u)*(256-w)*alpha*255
            local r,g,b=red*sum,green*sum,blue*sum
            r,g,b,sum=add(h,7-x,y,u*(256-w),r,g,b,sum)
            r,g,b,sum=add(v,x,11-y,(256-u)*w,r,g,b,sum)
            -- Diagonals only contribute with both cardinal neighbours.
            r,g,b,sum=add(4+h+(v-3)*2,7-x,11-y,u*w,r,g,b,sum)
            local half=sum//2
            red,green,blue=(r+half)//sum,(g+half)//sum,(b+half)//sum
        end
        result[#result+1]=string.char(red,green,blue,alpha)
    end end
    return encode(table.concat(result))
end
-- Store geometry once for repeated redraws. The table key includes the
-- building, floor and surface, so a wall cannot bleed into its floor.
function tile(layer,key,raw,decode,encode,opaque,plane)
    local r=layer.seam or 0
    if r==0 and (layer.transition or 'off')=='off' then return raw end
    local slot=type(plane)=='number' and plane>=1 and plane<=8 and math.tointeger(plane) or 0
    local entries=cache[slot]
    if not entries then entries={n=0};cache[slot]=entries end
    local old=entries[key]
    local mask,tiles=layer.mask,layer.tiles
    local row
    if old then
        if old.decoder==decode and old.encoder==encode and old.raw==raw and old.radius==r
            and old.rough==layer.rough and old.disabled==layer.mask_disabled
            and old.inverted==layer.mask_inverted then
            local keys=old.keys
            local hit=true
            for i=1,8 do
                local k=keys[i]
                if old[i]~=tiles[k] or old[i+8]~=(mask and mask[k]) then hit=false;break end
            end
            if hit then return old.result,old end
        end
        -- A paused compositor may still hold its base row across clipped
        -- layer checkpoints. Never mutate that row to serve a different job.
        row={keys=old.keys,x=old.x,y=old.y}
    else
        local prefix,x,y,face=key:match('^(.-:)(%d+)x(%d+)(:%a+)$')
        if not prefix then return raw end
        x,y=tonumber(x),tonumber(y)
        row={keys={},x=x,y=y}
        for i,p in ipairs(offsets) do row.keys[i]=prefix..(x+p[1])..'x'..(y+p[2])..face end
    end
    local varied=false
    for i=1,8 do
        local k=row.keys[i]
        local art=tiles[k]
        row[i],row[i+8]=art,mask and mask[k]
        if art and art~=raw then varied=true end
    end
    row.decoder,row.encoder=decode,encode
    row.raw,row.radius,row.rough=raw,r,layer.rough
    row.disabled,row.inverted=layer.mask_disabled,layer.mask_inverted
    row.result=raw
    if r>0 and varied then
        decode=decode or brush.pixels
        local near={}
        local solid=opaque and not layer.rough and opaque(raw)
        for i,k in ipairs(row.keys) do
            if row[i] then
                local m
                if not layer.mask_disabled and (row[i+8] or layer.mask_inverted) then
                    m=mask_read(layer,k)
                end
                near[i]={same=row[i]==raw,data=decode(row[i]),mask=m}
                solid=solid and not m and opaque(row[i])
            else solid=false end
        end
        if solid then
            row.solid=true
            row.result=(encode or brush.encode)(interior(decode(raw),near,r))
        else
            row.result=interpolate(raw,near,r,layer.rough,row.x,row.y,decode,encode or brush.encode)
        end
    end
    if not entries[key] then
        local pos=entries.n%512+1
        if entries[pos] then entries[entries[pos]]=nil end
        entries[pos],entries.n=key,pos
    end
    entries[key]=row
    return row.result,row
end

-- A cross-layer edge uses the *same pixel* in the already composited
-- underlay, never its neighbours. Adjacent original stamps control only
-- the edge width. Compare coverage relative to the local stamp so that
-- uniform semitransparent material does not acquire a grid of seams.
local function coverage(row,j,layer,decode,opaque)
    if not row[j] then return false end
    local raw=decode(row[j])
    local mask
    if not row.disabled and (row[j+8] or row.inverted) then
        mask=mask_read(layer,row.keys[j])
    end
    if not mask and opaque(row[j]) then return true end
    return {raw=raw,mask=mask}
end
local function exposed(cell,p,a)
    if not cell then return 255 end
    if cell==true then return 0 end
    local b=cell.raw:byte(4*p)*(cell.mask and cell.mask:byte(p) or 255)
    return math.max(0,255-(b*255+a//2)//a)
end
local function reduce(raw,low,output,row,mode,mask,near,encode)
    local width=row.radius>0 and row.radius or 2
    local out={}
    for y=0,11 do for x=0,7 do
        local n=8*y+x+1
        local pos=4*n-3
        local r,g,b,a=output:byte(pos,pos+3)
        local coverage=raw:byte(pos+3)*mask:byte(n)
        local dx,dy=math.min(x,7-x),math.min(y,11-y)
        if coverage>0 and a>0 and (dx<width or dy<width) then
            local h,v=x<4 and 1 or 2,y<6 and 3 or 4
            local ux,uy=8*row.x+x,12*row.y+y
            local horizontal=ramp(dx,width,row.rough,ux,uy)
            local vertical=ramp(dy,width,row.rough,ux,uy)
            local fh=horizontal*exposed(near[h],8*y+8-x,coverage)
            local fv=vertical*exposed(near[v],8*(11-y)+1+x,coverage)
            -- A missing diagonal also exposes a small concave corner.
            local fc=math.min(horizontal,vertical)*exposed(near[4+h+(v-3)*2],96-n+1,coverage)
            local falloff=math.max(fh,fv,fc//2)
            if falloff>0 then
                local R,G,B,A=low:byte(pos,pos+3)
                local k=(falloff*A+32512)//65025
                if mode=='height' then
                    -- Lighter features stand out in the overlap.
                    local d=((R-r)*54+(G-g)*183+(B-b)*19+128)//256
                    k=(k*(256+d)+128)//256
                elseif mode=='grain' then
                    local u=(ux*19391)~(uy*7529)
                    k=(k*(64+((u*u+u*31)%385))+128)//256
                end
                r,g,b=r+((R-r)*k+128)//256,g+((G-g)*k+128)//256,b+((B-b)*k+128)//256
            end
        end
        out[n]=string.char(r,g,b,a)
    end end
    return encode(table.concat(out))
end
function transition(layer,row,under,mixed,mask,decode,encode,opaque)
    if not row or row.solid then return mixed end
    local mode=layer.transition
    local prev=row.mix
    if prev and prev.low==under and prev.high==mixed and prev.mode==mode and prev.mask==mask then
        return prev.result
    end
    local near={}
    local interior=true
    for j=1,8 do
        near[j]=coverage(row,j,layer,decode,opaque)
        if near[j]~=true then interior=false end
    end
    local result=mixed
    if not interior then
        result=reduce(decode(row.raw),decode(under),decode(mixed),row,mode,mask,near,encode)
    end
    row.mix={low=under,high=mixed,mode=mode,mask=mask,result=result}
    return result
end
