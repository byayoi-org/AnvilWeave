--@ module=true
-- A motif is an immutable rectangle of encoded 8x12 cells.
local root='internal/anvilweave/ascii-v1/'
local brush=reqscript(root..'brush')
function fromItem(item)
    if not item.cells or (item.w==1 and item.h==1) then return end
    local m={w=item.w,h=item.h}
    if m.w<1 or m.h<1 or m.w>8 or m.h>8 or #item.cells~=m.w*m.h then return end
    for i,v in ipairs(item.cells) do
        if #v~=384 then return end
        m[i]=brush.encode(v)
    end
    return m
end
function clipped(clip)
    if not clip or clip.w>8 or clip.h>8 or #clip~=clip.w*clip.h then return end
    local m={w=clip.w,h=clip.h}
    for _,r in ipairs(clip) do m[r[2]*m.w+r[1]+1]=r[4] end
    return m
end
function tint(m,name)
    local p=reqscript(root..'pigment')
    local out={w=m.w,h=m.h}
    for i,v in ipairs(m) do out[i]=brush.encode(p.tint(brush.pixels(v),name)) end
    return out
end
function draw(c,m,x,y,w,h)
    local tw=math.max(1,math.floor(math.min(w/m.w,h*2/(3*m.h))))
    local th=math.floor(tw*1.5)
    x,y=x+(w-tw*m.w)//2,y+(h-th*m.h)//2
    for i,v in ipairs(m) do
        c:feature(x+((i-1)%m.w)*tw,y+((i-1)//m.w)*th,tw,th,'vault',0,v)
    end
end

-- Retain one immutable source, never the previous resampled result. This
-- belongs to the editing history, not the exported map or the PNG file.
local function current(e)
    local p=e.brushPose
    if p and e.motif==p.motif and e.stamp==p.stamp then return p end
end
function pose(e)
    local p=current(e)
    if p then return p.angle,p.flipX,p.flipY end
    return 0,false,false
end

local function raster(p)
    local source=p.source
    local m=source.motif
    local cols,rows=m and m.w or 1,m and m.h or 1
    local original={source.stamp}
    if m then for i,v in ipairs(m) do original[i]=brush.pixels(v) end end
    local w,h=cols*8,rows*12
    local c,s=math.cos(math.rad(p.angle)),math.sin(math.rad(p.angle))
    local cw,ch=cols,rows
    local sx,sy=1,1
    if p.angle%90==0 then
        -- Turn the complete tile rectangle, including its cell order.
        -- Quarter turns map each 8x12 cell back onto an 8x12 grid.
        c,s=math.floor(c+.5),math.floor(s+.5)
        if c==0 then cw,ch=rows,cols;sx,sy=12/8,8/12 end
    else
        -- Keep a single brush single. Long motifs change footprint as
        -- they turn, but no axis grows beyond the 8-cell brush limit.
        cw=math.floor(math.sqrt((cols*c)^2+(rows*s)^2)+.5)
        ch=math.floor(math.sqrt((cols*s)^2+(rows*c)^2)+.5)
        local width=w*math.abs(c)+h*math.abs(s)
        local height=w*math.abs(s)+h*math.abs(c)
        sx=math.max(width/(cw*8),height/(ch*12))
        sy=sx
    end
    local out=m and {w=cw,h=ch}
    local first
    for j=0,ch-1 do for i=0,cw-1 do
        local data={}
        for y=0,11 do for x=0,7 do
            local u=(i*8+x+.5-cw*4)*sx
            local v=(j*12+y+.5-ch*6)*sy
            if p.flipX then u=-u end
            if p.flipY then v=-v end
            local a=math.floor(c*u+s*v+w/2)
            local b=math.floor(c*v-s*u+h/2)
            local rgba='\0\0\0\0'
            if a>=0 and b>=0 and a<w and b<h then
                local cell=original[1+(b//12)*cols+a//8]
                local pos=4*((b%12)*8+a%8)
                rgba=cell:sub(pos+1,pos+4)
            end
            data[#data+1]=rgba
        end end
        local raw=table.concat(data)
        first=first or raw
        if out then out[#out+1]=brush.encode(raw) end
    end end
    return first,out
end

-- Returns a single workbench transaction. Positive rotation is clockwise
-- on screen, even after reflecting the brush in one of the view axes.
function transform(e,op,n)
    local old=current(e)
    local source=old and old.source or {stamp=e.stamp,motif=e.motif}
    local angle,x,y=pose(e)
    if op=='reset' then angle,x,y=0,false,false
    elseif op=='flipx' then x=not x
    elseif op=='flipy' then y=not y
    elseif op=='rotate' and math.tointeger(n) then
        local step=math.tointeger(n)%360
        angle=(angle+(x==y and step or -step))%360
    else return nil,'invalid_transform' end
    local stamp,motif,p=source.stamp,source.motif
    if angle~=0 or x or y then
        p={source=source,angle=angle,flipX=x,flipY=y}
        stamp,motif=raster(p)
        p.stamp,p.motif=stamp,motif
    end
    return {{e,'stamp',stamp},{e,'motif',motif},{e,'brushPose',p}}
end

-- Produce bevels only at open edges. Follow the first nontransparent
-- pixel in each scanline so a sprite may also have transparent padding.
local function derive(stamp,raw)
    local sides={}
    local function mark(start,step,n,bit)
        for j=0,n-1 do
            local i=start+j*step
            if stamp:byte(i*4+4)>0 then
                sides[i]=(sides[i] or 0)|bit
                return
            end
        end
    end
    for x=0,7 do mark(x,8,12,1);mark(88+x,-8,12,4) end
    for y=0,11 do mark(y*8+7,-1,8,2);mark(y*8,1,8,8) end
    local set={}
    for mask=0,15 do
        local data={}
        for i=0,95 do
            local at=i*4
            local side=(sides[i] or 0)&(~mask)
            if side==0 then data[i+1]=stamp:sub(at+1,at+4)
            else
                local r,g,b,a=stamp:byte(at+1,at+4)
                -- Warm highlights at the top/left, cool shadows below.
                if side&9~=0 then
                    r,g,b=(3*r+255)//4,(3*g+236)//4,(3*b+199)//4
                else
                    r,g,b=(2*r+14)//3,(2*g+21)//3,(2*b+29)//3
                end
                data[i+1]=string.char(r,g,b,a)
            end
        end
        local pixels=table.concat(data)
        set[mask]=raw and pixels or brush.encode(pixels)
    end
    return set
end

-- Match by original encoded pixels on the active layer, so a saved
-- project needs no additional sidecar to reconnect a previously drawn run.
local edgeCache=setmetatable({},{__mode='k'})
function edges(e)
    local m=e.motif
    local cache=edgeCache[e]
    if cache and cache.motif==m and cache.stamp==e.stamp then return cache.set end
    local set
    if not m or m.w==1 and m.h==1 then
        set=derive(e.stamp)
    elseif m.w==4 and m.h==4 then
        set={}
        for i=0,15 do set[i]=m[i+1] end
    else return nil,'edge_size' end
    set.member={}
    for i=0,15 do set.member[set[i]]=true end
    edgeCache[e]={motif=m,stamp=e.stamp,set=set}
    return set
end

-- Same mask order as the runtime's blob:0..46 and the maker's 8x6
-- templates. A corner can only connect if both bordering sides do.
local corners={{3,16,4,0},{6,32,4,6},{12,64,0,6},{9,128,0,0}}
local masks,index,weight={},{},{}
for bits=0,255 do
    local mask=bits
    for _,c in ipairs(corners) do
        if bits&c[1]~=c[1] then mask=mask&~c[2] end
    end
    if bits==mask then masks[#masks+1]=mask;index[mask]=#masks
    else index[bits]=index[mask] end
    -- Matching straight sides matters more than distant diagonal detail.
    weight[bits]=bits==0 and 0 or weight[bits&(bits-1)]+(bits&15~=0 and 3 or 1)
end
local function state(mask,c)
    local sides=mask&c[1]
    if sides==c[1] and mask&c[2]==0 then return -1 end -- inner notch
    return sides -- 0 is an outer corner
end
local function donor(source,mask,c,want)
    local best,score
    for _,bits in ipairs(masks) do
        if source[bits] and state(bits,c)==want then
            local d=weight[bits~mask]
            if not score or d<score then best,score=source[bits],d end
        end
    end
    return best
end
-- Carve a short diagonal bevel into the nearest visible corner. Preserve
-- alpha and the interior texture, including on a padded or translucent PNG.
local function corner(raw,c,inner)
    local dist,near={}
    for y=0,5 do for x=0,3 do
        local i=8*(c[4]+y)+c[3]+x
        if raw:byte(i*4+4)~=0 then
            local d=(c[3]==0 and x or 3-x)+(c[4]==0 and y or 5-y)
            dist[i]=d
            near=math.min(near or d,d)
        end
    end end
    if not near then return raw end
    local light=c[4]==0
    if inner then light=not light end
    for i,d in pairs(dist) do
        if d<=near+1 then
            local p=i*4
            local r,g,b=raw:byte(p+1,p+3)
            local f=d==near and 2 or 4
            local function mix(v,warm,cool)
                return ((f-1)*v+(light and warm or cool))//f
            end
            raw=raw:sub(1,p)..string.char(mix(r,255,14),mix(g,236,21),mix(b,199,29))..raw:sub(p+4)
        end
    end
    return raw
end
-- Each of the four 4x6 quadrants has five possible shapes. Prefer an
-- exact painted quadrant, then derive only the missing shape. Never use
-- a generated tile to fill another one, so holes cannot propagate.
local function complete(source,mask,base)
    local rows={}
    for _,c in ipairs(corners) do
        local want=state(mask,c)
        local raw=donor(source,mask,c,want)
        if not raw then
            raw=source[masks[index[mask|240]]] or base[mask&15]
            if want==0 or want==-1 then raw=corner(raw,c,want==-1) end
        end
        for y=c[4],c[4]+5 do
            local p=y*32+c[3]*4
            rows[y*2+c[3]//4+1]=raw:sub(p+1,p+16)
        end
    end
    return table.concat(rows)
end
local cache8=setmetatable({},{__mode='k'})
local function visible(raw)
    for i=4,384,4 do if raw:byte(i)~=0 then return true end end
end
function edges8(e)
    local m=e.motif
    local old=cache8[e]
    if old and old.motif==m and old.stamp==e.stamp then return old.set end
    local source,seed,score={},nil,-1
    local n=1
    if m then
        if m.w==8 and m.h==6 then n=47
        elseif m.w==4 and m.h==4 then n=16
        elseif m.w~=1 or m.h~=1 then return nil,'edge8_size' end
    end
    for i=1,n do
        local raw=e.stamp
        if m then raw=brush.pixels(m[i]) end
        if type(raw)~='string' or #raw~=384 then return nil,'edge8_size' end
        if visible(raw) then
            -- A four-way tile already has finished outer edges. Preserve
            -- it as the unnotched version of that cardinal combination.
            local mask=n==1 and 255 or n==16 and masks[index[(i-1)|240]] or masks[i]
            source[mask]=raw
            if weight[mask]>score then score,seed=weight[mask],raw end
        end
    end
    if not seed then return nil,'edge8_empty' end
    local atlas={w=8,h=6}
    local set={atlas=atlas,member={},filled=0}
    local base
    for i,mask in ipairs(masks) do
        local raw=source[mask]
        if not raw then
            base=base or derive(seed,true)
            raw=complete(source,mask,base)
            if not visible(raw) then raw=base[mask&15] end
            set.filled=set.filled+1
        end
        atlas[i]=brush.encode(raw)
        set.member[atlas[i]]=true
    end
    atlas[48]=brush.encode(('\0'):rep(384))
    for bits=0,255 do set[bits]=atlas[index[bits]] end
    cache8[e]={motif=m,stamp=e.stamp,set=set}
    return set
end
function png8(e)
    local set,why=edges8(e)
    if not set then return nil,why end
    local rows,cells={},{}
    for i,v in ipairs(set.atlas) do cells[i]=brush.pixels(v) end
    for row=0,5 do for y=0,11 do
        local chunks={'\0'}
        for x=1,8 do chunks[x+1]=cells[row*8+x]:sub(y*32+1,y*32+32) end
        rows[#rows+1]=table.concat(chunks)
    end end
    return brush.png(rows,64),set.filled
end
