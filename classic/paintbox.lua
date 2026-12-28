--@ module=true
-- The editor bakes strokes to ordinary 8x12 RGBA tiles. No runtime filters,
-- project extensions or dependency on the game's random number generator.
local brush=reqscript('internal/anvilweave/ascii-v1/brush')
local function noise(x,y,seed)
    local v=(x*19937+y*709+seed*3019)&0xffffffff
    v=((v~(v>>16))*0x45d9f3b)&0xffffffff
    v=((v~(v>>16))*0x45d9f3b)&0xffffffff
    return ((v~(v>>16))&255)/255
end
local function mix(a,b,t,opacity)
    t=math.min(1,math.max(0,t))
    -- Premultiplied interpolation keeps a fade to transparent free of dark rims.
    local u,v=a[4]*(1-t),b[4]*t
    local alpha=math.floor((u+v)*opacity/255+.5)
    if alpha<1 then return '\0\0\0\0' end
    local function channel(i) return math.floor((a[i]*u+b[i]*v)/(u+v)+.5) end
    return string.char(channel(1),channel(2),channel(3),alpha)
end
local tau=2*math.pi
local function sample(o,x,y,w,h)
    local style,seed=o.style,o.seed
    local u,v=x/(w-1),y/(h-1)
    if style=='east' then return u
    elseif style=='south' then return v
    elseif style=='diagonal' then return (u+v)/2
    elseif style=='radial' then
        local r=math.sqrt(((math.abs(2*x+1-w)-1)/(w-2))^2+((math.abs(2*y+1-h)-1)/(h-2))^2)
        return math.min(1,r)
    end
    -- Frequencies are whole periods across the requested motif. Continue
    -- over cell boundaries, only wrapping at the edge of the whole image.
    local f=o.density
    if style=='grain' then
        local bend=.22*math.sin(tau*x/w*2+seed)+.09*math.sin(tau*(x/w+y/h)+seed)
        return .47+.31*math.cos(tau*(y/h*f+bend))+.22*(noise(x,y,seed)-.5)
    elseif style=='weave' then
        local a,b=x*f/w*2,y*f/h*2
        local over=(math.floor(a)+math.floor(b))%2==0
        local l=over and a or b
        return (over and .12 or .55)+.30*math.sin(math.pi*(l%1))+.03*noise(x,y,seed)
    elseif style=='brick' then
        local j=y*f//h
        local k=((x+(j%2)*(w//f//2))%w)*f
        local dx,dy=k%w,y*f%h
        if dx<f or dy<f then return .98 end
        local relief=(dx<2*f or dy<2*f) and -.13 or (w-dx<=f or h-dy<=f) and .16 or 0
        return .21+.32*noise(k//w,j,seed)+.13*noise(x,y,seed)+relief
    end
    -- A periodic cellular texture. Sample nine jittered sites, including
    -- translated copies across the seam, and darken the joints.
    local a,b=x*f/w,y*f/h
    local d1,d2,t=10,10,0
    for j=math.floor(b)-1,math.floor(b)+1 do for i=math.floor(a)-1,math.floor(a)+1 do
        local px,py=i%f,j%f
        local dx=i+.18+.64*noise(px,py,seed)-a
        local dy=j+.18+.64*noise(py,px,seed+1)-b
        local d=dx*dx+dy*dy
        if d<d1 then d2,d1,t=d1,d,noise(px,py,seed+2)
        elseif d<d2 then d2=d end
    end end
    return d2-d1<.13 and .97 or .14+.51*t+.12*noise(x,y,seed)
end
-- Position both pixels on a join at the same point of a periodic lattice.
-- The first tile keeps exact source coordinates. On an odd-size grid the
-- return trip takes two tiles, so the far edges meet at the same source
-- sample without skipping any source pixels.
local function axis(p,stride,n)
    local pos=(p//stride)*(stride-1)+p%stride
    local count=(stride-1)*n
    local u=pos/(stride-1)
    local base=n==3 and u>1 and (3-u)/2 or 1-math.abs(1-u%2)
    local fade=math.min(1,math.max(0,math.min(u-1,n-u)*2))
    return (stride-1)*base, (pos%count)/(stride-1), fade*fade*(3-2*fade)
end
local function wave(u,v,n,seed)
    local i,j=math.floor(u),math.floor(v)
    local a,b=u-i,v-j
    a,b=a*a*(3-2*a),b*b*(3-2*b)
    local l,r,t,d=i%n,(i+1)%n,j%n,(j+1)%n
    return 2*((1-b)*((1-a)*noise(l,t,seed)+a*noise(r,t,seed))
        +b*((1-a)*noise(l,d,seed)+a*noise(r,d,seed)))-1
end
local function reflect(v,edge)
    return edge-math.abs(edge-math.floor(v+.5)%(2*edge))
end
-- Sample only existing RGBA pixels. No interpolation between a saturated
-- drawing and the RGB hidden under its transparent background.
local function extend(o,x,y)
    local n,amount=o.size,(o.variation or 65)/100
    if n==1 or amount==0 then return x%8,y%12 end
    local a,u,s=axis(x,8,n)
    local b,v,t=axis(y,12,n)
    local strength=amount*math.max(s,t)
    local function offset(k)
        return .72*wave(u+.37,v+.71,n,k)+.28*wave(2*u,2*v,2*n,k+1)
    end
    return reflect(a+strength*4*offset(o.seed),7),
           reflect(b+strength*6*offset(o.seed+67),11)
end
local function adjust(raw,o,coverage)
    local opacity,contrast,bias=o.opacity or 100,o.contrast or 100,o.bias or 0
    if opacity==100 and contrast==100 and bias==0 and coverage==255 then return raw end
    local function tone(c)
        local v=((2*c-255)*contrast+25500+510*bias+100)//200
        return math.min(255,math.max(0,v))
    end
    local r,g,b,a=raw:byte(1,4)
    return string.char(tone(r),tone(g),tone(b),(a*coverage*opacity+12750)//25500)
end
local function optional(v,low,high)
    return v==nil or math.type(v)=='integer' and v>=low and v<=high
end
local modes={east=true,south=true,diagonal=true,radial=true,brick=true,stone=true,grain=true,weave=true,extend=true}
local function validate(o)
    if type(o)~='table' or not modes[o.style] or math.type(o.size)~='integer' or o.size<1 or o.size>4
        or math.type(o.seed)~='integer' or o.seed<0 or o.seed>255
        or (o.density~=2 and o.density~=4 and o.density~=6) or math.type(o.density)~='integer'
        or type(o.first)~='string' or #o.first~=4 or type(o.last)~='string' or #o.last~=4
        or not optional(o.contrast,0,200) or not optional(o.opacity,0,100)
        or o.aperiodic~=nil and type(o.aperiodic)~='boolean'
        or o.aperiodic and (o.style~='extend' or o.size<2)
        or not optional(o.bias,-100,100) or not optional(o.variation,0,100)
        or o.source~=nil and (type(o.source)~='string' or #o.source~=384)
        or o.stencil and (type(o.stencil)~='string' or #o.stencil~=384) then return nil,'bad_brush' end
    if o.style=='extend' then
        if not o.source then return nil,'empty_source' end
        for i=4,384,4 do if o.source:byte(i)>0 then return true end end
        return nil,'empty_source'
    end
    return true
end
-- The finite motif is only a preview. For continuous painting each map
-- corner selects one point of a warped source plane. Neighbor tiles use
-- exactly the same two corners for their shared edge, regardless of click
-- order, brush footprint, or camera position. Work in fixed point so even
-- a half-pixel tie is sampled identically on the two sides of a join.
local scale=25600
local span=scale*7*11
local function corner(x,y,seed,amount)
    local u,v=7*x*scale,11*y*scale
    -- Preserve the artist's source in the first cell of the preview.
    if amount==0 or x>=0 and y>=0 and x<=1 and y<=1 then return u,v end
    local h=(x*19937+y*709+seed*3019)&0xffffffff
    h=((h~(h>>16))*0x45d9f3b)&0xffffffff
    h=((h~(h>>16))*0x45d9f3b)&0xffffffff
    h=h~(h>>16)
    -- Gentle shear breaks up regular mirror axes. The displacement at
    -- each corner is unwrapped: it never restarts at the preview width.
    local dx=103*x+291*y+((h&65535)*1536>>16)-768
    local dy=-397*x-157*y+((h>>16)*2304>>16)-1152
    return u+amount*dx,v+amount*dy
end
local function texture_at(t,x,y)
    local a,b=corner(x,y,t.seed,t.amount)
    local c,d=corner(x+1,y,t.seed,t.amount)
    local e,f=corner(x,y+1,t.seed,t.amount)
    local g,h=corner(x+1,y+1,t.seed,t.amount)
    local tile={}
    for j=0,11 do
        local p,q=11-j,j
        local u,v=p*a+q*e,p*b+q*f
        local du,dv=p*c+q*g-u,p*d+q*h-v
        u,v=u*7+span//2,v*7+span//2
        for i=0,7 do
            local r,s=(u//span)%14,(v//span)%22
            if r>7 then r=14-r end
            if s>11 then s=22-s end
            tile[8*j+i+1]=t.pixels[8*s+r+1]
            u,v=u+du,v+dv
        end
    end
    return brush.encode(table.concat(tile))
end
-- A bounded, single-active-motif cache. Brushes retained by undo history
-- do not each retain 512 generated cells. A cache miss changes no bytes.
local cache={}
function at(m,x,y)
    if not m.aperiodic then return m[1+x%m.w+(y%m.h)*m.w] end
    local t=m.field
    if cache.field~=t then cache={field=t,keys={},cells={},next=1} end
    local k=string.pack('<i8i8',x,y)
    local cell=cache.cells[k]
    if cell then return cell end
    local n=cache.next
    if cache.keys[n] then cache.cells[cache.keys[n]]=nil end
    cell=texture_at(t,x,y)
    cache.keys[n],cache.cells[k],cache.next=k,cell,n%512+1
    return cell
end
local function texture(o)
    -- Snapshot color-adjusted source pixels once. Editing the recipe
    -- later must not affect a brush already chosen in the paint window.
    local t={seed=o.seed,amount=o.variation or 65,pixels={}}
    for i=1,96 do
        t.pixels[i]=adjust(o.source:sub(i*4-3,i*4),o,o.stencil and o.stencil:byte(4*i) or 255)
    end
    local m={w=o.size,h=o.size,aperiodic=true,field=t}
    for j=0,m.h-1 do for i=0,m.w-1 do
        m[#m+1]=texture_at(t,i,j)
    end end
    return m
end
function generate(o)
    local valid,why=validate(o)
    if not valid then return nil,why end
    if o.aperiodic then return texture(o) end
    local n=o.size
    local a,b={o.first:byte(1,4)},{o.last:byte(1,4)}
    local result={w=n,h=n}
    for j=0,n-1 do for i=0,n-1 do
        local tile={}
        for y=0,11 do for x=0,7 do
            local alpha=o.stencil and o.stencil:byte(4*(8*y+x+1)) or 255
            if o.style=='extend' then
                local u,v=extend(o,x+8*i,y+12*j)
                local p=(v*8+u)*4
                tile[#tile+1]=adjust(o.source:sub(p+1,p+4),o,alpha)
            else
                tile[#tile+1]=adjust(mix(a,b,sample(o,x+8*i,y+12*j,n*8,n*12),alpha),o,255)
            end
        end end
        result[#result+1]=brush.encode(table.concat(tile))
    end end
    return result
end
function png(m)
    local rows={}
    for j=0,m.h-1 do
        local cells={}
        for i=1,m.w do cells[i]=brush.pixels(m[j*m.w+i]) end
        for y=0,11 do
            local row={'\0'}
            for _,cell in ipairs(cells) do row[#row+1]=cell:sub(32*y+1,32*y+32) end
            rows[#rows+1]=table.concat(row)
        end
    end
    return brush.png(rows,8*m.w)
end
-- Display the exact preview pixels through the editor's cached patch atlas.
function preview(raw)
    if type(raw)~='string' or #raw~=96*96*4 then return end
    local m={w=12,h=8}
    for j=0,7 do for i=0,11 do
        local rows={}
        for y=0,11 do
            local off=((j*12+y)*96+i*8)*4
            rows[#rows+1]=raw:sub(off+1,off+32)
        end
        m[#m+1]=brush.encode(table.concat(rows))
    end end
    return m
end

-- Local presets are small, standalone snapshots. The selected slot is
-- the only part of the path supplied by the UI. A missing or damaged
-- entry must not make the rest of the brush shelf unavailable.
local format='aw-brush-preset-1'
local slot_count,limit=12,4096
local issued=setmetatable({},{__mode='k'})
local function path_for(i)
    if math.type(i)~='integer' or i<1 or i>slot_count then return end
    return dfhack.getDFPath()..('/dfhack-config/aw-brush-preset-%02d.json'):format(i)
end
local function read(path)
    if not dfhack.filesystem.exists(path) then return nil,'missing' end
    local f=io.open(path,'rb')
    if not f then return nil,'invalid_preset' end
    local ok,data=pcall(f.read,f,limit+1)
    f:close()
    if not ok or not data or #data>limit then return nil,'invalid_preset' end
    return data
end
local function label(name)
    if type(name)~='string' or #name>96 or not utf8.len(name) or utf8.len(name)>24
        or name:find('[%c]') or not name:find('%S') then return false end
    for _,c in utf8.codes(name) do
        if c>=0xd800 and c<=0xdfff or c>=0x7f and c<=0x9f
            or c>=0x200b and c<=0x200f or c>=0x2028 and c<=0x202e
            or c>=0x2060 and c<=0x206f or c==0xfeff then return false end
    end
    return true
end
local params={style=true,seed=true,density=true,size=true,contrast=true,opacity=true,
              variation=true,aperiodic=true,bias=true,first=true,last=true,source=true,stencil=true}
local function to_disk(o)
    local out={}
    for k in pairs(params) do out[k]=o[k] end
    if o.style~='extend' then out.source=nil end
    for _,k in ipairs{'first','last'} do out[k]=('%08x'):format((string.unpack('>I4',o[k]))) end
    for _,k in ipairs{'source','stencil'} do out[k]=out[k] and brush.encode(out[k]) or nil end
    return out
end
local function unpack_recipe(raw)
    if type(raw)~='table' then return end
    local o={}
    for k,v in pairs(raw) do
        if not params[k] then return end
        if k=='first' or k=='last' then
            if type(v)~='string' or #v~=8 or v:find('[^%x]') then return end
            o[k]=string.pack('>I4',tonumber(v,16))
        elseif k=='stencil' or k=='source' then
            o[k]=brush.pixels(v)
            if not o[k] then return end
        else o[k]=v end
    end
    if o.source and o.style~='extend' then return end
    if validate(o) then return o end
end
local function parse(data)
    local ok,doc=pcall(require('json').decode,data)
    if not ok or type(doc)~='table' or doc.format~=format or not label(doc.name) then return end
    for k in pairs(doc) do
        if k~='format' and k~='name' and k~='recipe' then return end
    end
    local recipe=unpack_recipe(doc.recipe)
    if recipe then return recipe,doc.name end
end
function presets()
    local result={}
    for i=1,slot_count do
        local row={slot=i}
        local path=path_for(i)
        local data,why=read(path)
        if data then
            row.recipe,row.name=parse(data)
            if row.recipe then issued[row]={slot=i,data=data}
            else row.error='invalid_preset' end
        elseif why~='missing' or dfhack.filesystem.exists(path..'.awtmp') then
            row.error='invalid_preset'
        end
        result[i]=row
    end
    return result
end
function save_preset(i,o,name)
    local path=path_for(i)
    if not path then return nil,'invalid_preset' end
    local valid,why=validate(o)
    if not valid then return nil,why end
    if name==nil or name=='' then name=('Brush %02d'):format(i) end
    if not label(name) then return nil,'invalid_preset' end
    local doc={format=format,name=name,recipe=to_disk(o)}
    local ok,bytes=pcall(require('json').encode,doc,{pretty=false})
    if not ok or type(bytes)~='string' or #bytes>limit or not parse(bytes) then
        return nil,'invalid_preset'
    end
    local tmp=path..'.awtmp'
    local exists=dfhack.filesystem.exists
    if exists(path) or exists(tmp) then return nil,'preset_exists' end
    local f=io.open(tmp,'wb')
    if not f then return nil,'write_failed' end
    local wrote=f:write(bytes)
    local closed=f:close()
    if not wrote or not closed or read(tmp)~=bytes then os.remove(tmp);return nil,'write_failed' end
    if exists(path) then os.remove(tmp);return nil,'preset_exists' end
    if not os.rename(tmp,path) then os.remove(tmp);return nil,'write_failed' end
    return true
end
local function current(row)
    local old=issued[row]
    if not old or old.slot~=row.slot then return nil,'invalid_preset' end
    local path=path_for(old.slot)
    if read(path)~=old.data then return nil,'preset_changed' end
    return path,old.data
end
function recipe(row)
    local path,data=current(row)
    if not path then return nil,data end
    local copy=parse(data)
    return copy
end
function remove_preset(row)
    local path,why=current(row)
    if not path then return nil,why end
    if not os.remove(path) then return nil,'write_failed' end
    issued[row]=nil
    return true
end
