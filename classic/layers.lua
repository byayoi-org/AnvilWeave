--@ module=true
-- A project always exposes its flattened, visible tiles to format 10.
-- The original three-plane form is still used for uncustomized stacks.
local brush=reqscript('internal/anvilweave/ascii-v1/brush')
local blends={order={},tail=1}
local maximum=8
local modes={normal=true,multiply=true,screen=true,overlay=true}

-- Mask editing never mutates the source RGBA. In memory, one 8-bit sample
-- per pixel (8 x 12). Project strings are hex so JSON never sees raw bytes.
local white,black=('\255'):rep(96),('\0'):rep(96)
local hex,unhex,negative={},{},{}
for i=0,255 do
    local byte,code=string.char(i),('%02x'):format(i)
    hex[byte],unhex[code],negative[byte]=code,byte,string.char(255-i)
end
function mask_value(raw)
    if type(raw)=='number' and math.tointeger(raw) and raw>=0 and raw<=255 then
        return string.char(raw):rep(96)
    end
    if type(raw)=='string' then
        if #raw==96 then return raw end
        if #raw==384 then return (raw:gsub('...(.)','%1')) end
    end
    return nil,'invalid_mask'
end
function mask_decode(encoded)
    if type(encoded)=='string' and #encoded==192 and not encoded:find('[^0-9a-f]') then
        return (encoded:gsub('..',unhex))
    end
end
function mask_read(layer,key)
    if layer.mask_disabled then return white end
    local raw=layer.mask and layer.mask[key] or white
    if not layer.mask_inverted then return raw end
    if raw==white then return black end
    if raw==black then return white end
    return (raw:gsub('.',negative))
end
local function mask_key(k)
    if type(k)~='string' or #k>24 then return false end
    local face=k:match('^%d+:%d+:%d+x%d+:(%a+)$')
    return face=='wall' or face=='roof' or face=='floor'
end
local deferred=setmetatable({},{__mode='k'})
local function valid_mask(layer)
    if layer.mask_disabled~=nil and type(layer.mask_disabled)~='boolean' or
        layer.mask_inverted~=nil and type(layer.mask_inverted)~='boolean' then return false end
    if layer.mask==nil then return true end
    if type(layer.mask)~='table' then return false end
    local src=deferred[layer.mask]
    if src then
        -- Preserve validation without allocating a decoded copy of each
        -- immutable sample. Edits detach the rows or promote the entire map.
        if not src.verified then
            for _,v in ipairs(src.rows) do
                if not mask_key(v[1]) or type(v[2])~='string' or #v[2]~=192
                    or v[2]:find('[^0-9a-f]') then return false end
            end
            src.verified=true
        end
        return true
    end
    for k,value in pairs(layer.mask) do
        if not mask_key(k) or type(value)~='string' or #value~=96 then return false end
    end
    return true
end

-- Layer adjustments are immutable scalar settings. Keep the PNG/stamp bytes
-- in the layer so editing, undo and rebind always begin with the original.
local adjustments={'brightness','contrast','saturation','warmth','effect','strength','effects_disabled'}
local defaults={brightness=0,contrast=0,saturation=0,warmth=0,effect='none',strength=100,
    effects_disabled=false,clip=false,seam=0,rough=false,transition='off'}
local transitions={off=true,soft=true,grain=true,height=true}
local effects={none=true,outline=true,shadow=true,glow=true,emboss=true}
local function valid_setting(k,v)
    if k=='transition' then return transitions[v]==true end
    if k=='effect' then return effects[v]==true end
    if type(defaults[k])=='boolean' then return type(v)=='boolean' end
    return type(v)=='number' and math.tointeger(v)~=nil
        and v>=((k=='strength' or k=='seam') and 0 or -100) and v<=(k=='seam' and 3 or 100)
end
function copy_settings(target,source)
    for k in pairs(defaults) do target[k]=source[k] end
end
local function customized(l)
    for k,v in pairs(defaults) do
        if l[k]~=nil and l[k]~=v then return true end
    end
    return false
end
local function valid_settings(l,index)
    if index==1 and l.clip then return false end
    for k in pairs(defaults) do
        if l[k]~=nil and not valid_setting(k,l[k]) then return false end
    end
    return true
end

-- Group visibility is a single switch, stored on the members so that an
-- undo record is still just a replacement list. Individual eyes are kept.
function valid_stack(planes)
    local groups={}
    for i,l in ipairs(planes) do
        if not valid_settings(l,i) or not valid_mask(l) then return false end
        if l.blend~=nil and not modes[l.blend] then return false end
        local g=l.group
        if g==nil then
            if l.group_hidden~=nil then return false end
        else
            if type(g)~='number' or not math.tointeger(g) or g<1 or g>4 then return false end
            if l.group_hidden~=nil and type(l.group_hidden)~='boolean' then return false end
            local hidden=l.group_hidden==true
            if groups[g]~=nil and groups[g]~=hidden then return false end
            groups[g]=hidden
        end
    end
    return true
end

-- Labels are display text only. Do not allow invisible controls or
-- bidirectional overrides to rearrange the editor's buttons.
function valid_name(name)
    if type(name)~='string' or #name>64 or not name:find('%S') then return false end
    local length=utf8.len(name)
    if not length or length>16 then return false end
    local visible=false
    for _,cp in utf8.codes(name) do
        if cp<32 or cp>=127 and cp<=159 or cp>=0xd800 and cp<=0xdfff
            or cp>0x10ffff or cp>=0x200b and cp<=0x200f or cp>=0x2028 and cp<=0x202e
            or cp>=0x2060 and cp<=0x206f or cp==0xfeff then return false end
        if cp~=32 and cp~=0xa0 and cp~=0x3000 and (cp<0x2000 or cp>0x200a) then visible=true end
    end
    return visible
end

-- rebind has already validated the saved geometry and the flattened view.
-- Make fresh maps, so an edit never mutates the last saved snapshot.
-- Editable maps are private. Iterate verified rows for counts without
-- building indexes or decoding all masks when the editor first appears.
-- Promote the same table in place, keeping references in undo rows valid.
local function realize(t)
    local src=deferred[t]
    if not src then return t end
    deferred[t]=nil
    setmetatable(t,nil)
    for _,p in ipairs(src.rows) do
        t[p[1]]=src.mask and assert(mask_decode(p[2])) or p[2]
    end
    return t
end
-- A read at a seam must not expand an entire mask plane. The source rows
-- are private and validated. Keep only an index of the encoded strings and
-- a small FIFO of decoded 8x12 masks. Keep the proxy table stable so
-- existing undo references remain valid.
local function maskIndex(src)
    if not src.byKey then
        local byKey={}
        for _,row in ipairs(src.rows) do byKey[row[1]]=row[2] end
        src.byKey,src.recent,src.ring,src.cursor=byKey,{},{},1
    end
    return src.byKey
end
local methods={
    __index=function(t,k)
        local src=deferred[t]
        if not src.mask or #src.rows<=512 then return realize(t)[k] end
        local code=maskIndex(src)[k]
        if not code then return end
        local raw=src.recent[code]
        if not raw then
            raw=assert(mask_decode(code))
            local pos=src.cursor
            local old=src.ring[pos]
            if old then src.recent[old]=nil end
            src.recent[code],src.ring[pos],src.cursor=raw,code,pos%256+1
        end
        return raw
    end,
    __newindex=function(t,k,v)
        local src=deferred[t]
        if not src.mask or #src.rows<=512 or not mask_key(k) or
            (v~=nil and (type(v)~='string' or #v~=96)) then
            realize(t)[k]=v
            return
        end
        -- A one-cell edit must not decode the other 4095 samples.
        -- Copy references on the first edit, never modify an original pair.
        local byKey=maskIndex(src)
        local code=v and v:gsub('.',hex)
        if code==byKey[k] then return end
        if not src.at then
            local rows,at={},{}
            for i,p in ipairs(src.rows) do rows[i],at[p[1]]=p,i end
            src.rows,src.at=rows,at
        end
        local rows,at=src.rows,src.at
        local i=at[k]
        if code then
            i=i or #rows+1
            rows[i],at[k]={k,code},i
        else
            local last=rows[#rows]
            rows[i],at[last[1]]=last,i
            rows[#rows],at[k]=nil,nil
        end
        byKey[k]=code
    end,
    __pairs=function(t)
        local src=deferred[t]
        local i=0
        return function()
            i=i+1
            local p=src.rows[i]
            if p then return p[1],src.mask and assert(mask_decode(p[2])) or p[2] end
        end
    end,
}
local function lazyMap(rows,mask)
    if not rows or #rows==0 then return {} end
    local t=setmetatable({},methods)
    deferred[t]={rows=rows,mask=mask}
    return t
end
local function populated(t) return deferred[t]~=nil or next(t)~=nil end
function deferredCount(planes)
    local n=0
    for _,layer in ipairs(planes) do
        if deferred[layer.tiles] or deferred[layer.mask] then n=n+1 end
    end
    return n
end
function maskCount(layer)
    local src=deferred[layer.mask]
    if src then return #src.rows end
    local n=0
    for _ in pairs(layer.mask or {}) do n=n+1 end
    return n
end
local function prepareMasks(planes,check)
    for _,layer in ipairs(planes) do
        local t=layer.mask
        local src=deferred[t]
        if src then
            local result={}
            for i,p in ipairs(src.rows) do
                result[p[1]]=assert(mask_decode(p[2]))
                if i%16==0 then check() end
            end
            if deferred[t]==src then
                deferred[t]=nil
                setmetatable(t,nil)
                for k,v in pairs(result) do t[k]=v end
            end
        end
    end
end
-- Prepare deferred mask maps before a multi-plane edit. The first
-- lookup in the final non-yielding transaction must not decode 8 x 4096 masks.
function prepare_edit(planes,check)
    if check then prepareMasks(planes,check) end
end
function activate(layer) realize(layer.tiles) end
function open(doc,lazy)
    local planes={}
    local source=doc.stack or doc.layers
    for i=1,source and #source or 3 do
        local prior=source and source[i]
        local layer={tiles={},mask={},visible=true,opacity=100,locked=false,blend='normal'}
        if prior then
            copy_settings(layer,prior)
            layer.visible,layer.opacity=prior.visible,prior.opacity
            layer.name,layer.locked=prior.name,prior.locked or false
            layer.group,layer.group_hidden=prior.group,prior.group_hidden
            layer.blend=prior.blend or 'normal'
            layer.mask_inverted,layer.mask_disabled=prior.mask_inverted,prior.mask_disabled
            if lazy then layer.mask=lazyMap(prior.mask,true)
            else for _,pair in ipairs(prior.mask or {}) do
                layer.mask[pair[1]]=assert(mask_decode(pair[2]))
            end end
        end
        local rows=prior and prior.tiles or i==1 and doc.tiles or {}
        if lazy then layer.tiles=lazyMap(rows)
        else for _,p in ipairs(rows) do layer.tiles[p[1]]=p[2] end end
        planes[i]=layer
    end
    return planes
end

local function attributes(layer)
    local copy={}
    for k,v in pairs(layer) do copy[k]=v end
    return copy
end

-- Return a replacement list and its selection for a single undo record.
-- Unchanged planes keep their identity. Duplicates get a fresh tile map,
-- sharing only immutable stamp strings with the original.
function edit(e,op,value)
    local source,i=e.layers,e.layer
    if type(source)~='table' or #source<1 or #source>maximum or not source[i] then
        return nil,'invalid_layer'
    end
    local out={table.unpack(source)}
    local layer=out[i]
    if op=='add' or op=='duplicate' then
        if #out>=maximum then return nil,'layer_limit' end
        local new={tiles={},mask={},visible=true,opacity=100,locked=false,blend='normal'}
        if op=='duplicate' then
            copy_settings(new,layer)
            new.visible,new.opacity=layer.visible,layer.opacity
            new.group,new.group_hidden,new.blend=layer.group,layer.group_hidden,layer.blend
            new.mask_inverted,new.mask_disabled=layer.mask_inverted,layer.mask_disabled
            new.mask=attributes(layer.mask or {})
            if layer.name then
                new.name=layer.name:sub(1,(utf8.offset(layer.name,15) or #layer.name+1)-1)..' 2'
            end
            for key,v in pairs(layer.tiles) do new.tiles[key]=v end
        end
        i=i+1
        table.insert(out,i,new)
    elseif op=='group_visible' then
        if not layer.group then return nil,'no_group' end
        if type(value)~='boolean' then return nil,'invalid_layer' end
        if (not layer.group_hidden)==value then return nil,'unchanged' end
        for j,member in ipairs(source) do
            if member.group==layer.group then
                out[j]=attributes(member)
                out[j].group_hidden=not value or nil
            end
        end
    elseif layer.locked then return nil,'locked_layer'
    elseif op=='effects_reset' then
        local changed=false
        out[i]=attributes(layer)
        for _,k in ipairs(adjustments) do
            if layer[k]~=nil then changed=true end
            out[i][k]=nil
        end
        if not changed then return nil,'unchanged' end
    elseif op=='effects_enabled' or defaults[op]~=nil then
        if op=='effects_enabled' then
            if type(value)~='boolean' then return nil,'invalid_effect' end
            op,value='effects_disabled',not value
        end
        if not valid_setting(op,value) then return nil,'invalid_effect' end
        local old=layer[op]
        if old==nil then old=defaults[op] end
        if old==value then return nil,'unchanged' end
        out[i]=attributes(layer)
        if value==defaults[op] then value=nil end
        out[i][op]=value
    elseif op=='mask_enabled' then
        if type(value)~='boolean' then return nil,'invalid_mask' end
        if (not layer.mask_disabled)==value then return nil,'unchanged' end
        out[i]=attributes(layer)
        out[i].mask_disabled=not value or nil
    elseif op=='mask_invert' then
        out[i]=attributes(layer)
        out[i].mask_inverted=not layer.mask_inverted or nil
    elseif op=='mask_clear' then
        if not populated(layer.mask or {}) and not layer.mask_inverted and not layer.mask_disabled then return nil,'unchanged' end
        out[i]=attributes(layer)
        out[i].mask,out[i].mask_disabled,out[i].mask_inverted={},nil,nil
    elseif op=='mask' then
        if layer.mask_disabled then return nil,'mask_disabled' end
        if layer.group_hidden or not layer.visible or layer.opacity==0 then return nil,'hidden_layer' end
        if type(value)~='table' or not mask_key(value.key) then return nil,'invalid_mask' end
        local alpha
        if value.value~=nil then
            alpha=mask_value(value.value)
            if not alpha then return nil,'invalid_mask' end
        end
        if alpha==white then alpha=nil end
        if alpha==(layer.mask and layer.mask[value.key]) then return nil,'unchanged' end
        out[i]=attributes(layer)
        out[i].mask=attributes(layer.mask or {})
        out[i].mask[value.key]=alpha
        if count({layers=out})>(e.capacity==4096 and 4096 or e.capacity==2048 and 2048 or 512) then return nil,'too_many_tiles' end
    elseif op=='group' then
        if type(value)~='number' or not math.tointeger(value) or value<0 or value>4 then
            return nil,'invalid_layer'
        end
        if value==(layer.group or 0) then return nil,'unchanged' end
        local group=value>0 and math.tointeger(value) or nil
        out[i]=attributes(layer)
        out[i].group,out[i].group_hidden=group,nil
        if group then
            for _,member in ipairs(source) do
                if member.group==group then out[i].group_hidden=member.group_hidden;break end
            end
        end
    elseif op=='blend' then
        if not modes[value] then return nil,'invalid_layer' end
        if value==(layer.blend or 'normal') then return nil,'unchanged' end
        out[i]=attributes(layer)
        out[i].blend=value
    elseif op=='delete' then
        if #out==1 then return nil,'last_layer' end
        table.remove(out,i)
        i=math.min(i,#out)
    elseif op=='up' or op=='down' then
        local j=i+(op=='up' and 1 or -1)
        if not out[j] then return nil,'layer_edge' end
        out[i],out[j]=out[j],out[i]
        i=j
    elseif op=='rename' then
        if not valid_name(value) then return nil,'invalid_name' end
        if value==layer.name then return nil,'unchanged' end
        out[i]=attributes(layer)
        out[i].name=value
    else return nil,'invalid_layer' end
    if out[1].clip then return nil,'clip_base' end
    return out,i
end

local function clamp(v) return math.max(0,math.min(255,v)) end
local function tone(raw,p)
    local bright,contrast=p.brightness or 0,p.contrast or 0
    local saturation,warmth=p.saturation or 0,p.warmth or 0
    if bright==0 and contrast==0 and saturation==0 and warmth==0 then return raw end
    local out={}
    local function adjust(v,y,temp)
        -- All terms expressed in 1/10000 intensity units. One round at
        -- the end keeps color changes stable across client platforms.
        local delta=(v-128)*100+(v-y)*saturation
        return clamp(128+(delta*(100+contrast)+bright*25500+temp*6400+5000)//10000)
    end
    for i=1,384,4 do
        local r,g,b,a=raw:byte(i,i+3)
        local y=(r*54+g*183+b*19+128)//256
        out[#out+1]=string.char(adjust(r,y,warmth),adjust(g,y,0),adjust(b,y,-warmth),a)
    end
    return table.concat(out)
end

local function filter(raw,mode,strength)
    if mode=='none' or strength==0 then return raw end
    local out={}
    local function index(x,y)
        if x>=0 and x<8 and y>=0 and y<12 then return (y*8+x)*4+1 end
    end
    local function alpha(x,y)
        local j=index(x,y)
        return j and raw:byte(j+3) or 0
    end
    local function height(x,y)
        local j=index(x,y)
        if not j then return 0 end
        local r,g,b,a=raw:byte(j,j+3)
        return ((r*54+g*183+b*19)*a+32640)//65280
    end
    for y=0,11 do for x=0,7 do
        local i=index(x,y)
        local r,g,b,a=raw:byte(i,i+3)
        if mode=='emboss' then
            local shift=((height(x+1,y+1)-height(x-1,y-1))*strength+100)//200
            r,g,b=clamp(r+shift),clamp(g+shift),clamp(b+shift)
        elseif a<255 then
            local coverage,rr,gg,bb=0,22,26,36
            if mode=='shadow' then
                coverage=(alpha(x-1,y-1)*3+2)//4
            elseif mode=='outline' then
                coverage=math.max(alpha(x-1,y),alpha(x+1,y),alpha(x,y-1),alpha(x,y+1))
            else
                rr,gg,bb=255,219,119
                local sum=0
                for v=-1,1 do for u=-1,1 do
                    if v~=0 or u~=0 then sum=sum+alpha(x+u,y+v)*(3-math.abs(v)-math.abs(u)) end
                end end
                coverage=(sum+6)//12
            end
            local extra=(coverage*strength*(255-a)+12750)//25500
            if extra>0 then
                local function behind(v,t) return (v*a+t*extra+(a+extra)//2)//(a+extra) end
                r,g,b,a=behind(r,rr),behind(g,gg),behind(b,bb),a+extra
            end
        end
        out[#out+1]=string.char(r,g,b,a)
    end end
    return table.concat(out)
end
-- Bound the decoded stamp working set independently of the project size.
-- Reuse decoded immutable pixels across style, adjacency and blending.
-- Lazy decoding also avoids re-reading a covered stack on every redraw.
local planeSize=maximum*512
local decoded,ring,tail={},{},1
local function remember(art,data)
    if ring[tail] then decoded[ring[tail]]=nil end
    ring[tail],tail=art,tail%(planeSize*2)+1
    local row={data=data}
    decoded[art]=row
    return row
end
local function unpackTile(art)
    if #art==384 then return art end
    local row=decoded[art] or remember(art,assert(brush.pixels(art)))
    return row.data
end
-- The public boundary uses canonical 512-byte Base64. Intermediates
-- stay in binary RGBA (384 bytes) through seams, tone and compositing.
local function identity(raw) return raw end
local encoded,outputs,nextSlot={},{},1
local function encodeTile(data)
    if not data or #data==512 then return data end
    if encoded[data] then return encoded[data] end
    local art=brush.encode(data)
    local old=outputs[nextSlot]
    if old then encoded[old]=nil end
    outputs[nextSlot],nextSlot=data,nextSlot%1024+1
    encoded[data]=art
    if not decoded[art] then remember(art,data) end
    return art
end
local function opaque(art)
    local row=decoded[art] or remember(art,assert(brush.pixels(art)))
    if row.opaque==nil then
        row.opaque=true
        for k=4,384,4 do
            if row.data:byte(k)~=255 then row.opaque=false;break end
        end
    end
    return row.opaque
end

local styleCache,styles,nextStyle={},{},1
local function styled(layer,encoded)
    if layer.effects_disabled then return encoded end
    local b,c,s,w=layer.brightness or 0,layer.contrast or 0,layer.saturation or 0,layer.warmth or 0
    local fx,amount=layer.effect or 'none',layer.strength or 100
    if b==0 and c==0 and s==0 and w==0 and (fx=='none' or amount==0) then return encoded end
    local key=string.char(b+100,c+100,s+100,w+100,amount)..fx
    local cache=styleCache[key]
    if cache and cache[encoded] then return cache[encoded] end
    local pixels=unpackTile(encoded)
    local art=filter(tone(pixels,layer),fx,amount)
    local old=styles[nextStyle]
    if old then
        local branch=styleCache[old[1]]
        branch[old[2]]=nil
        if not next(branch) then styleCache[old[1]]=nil end
    else old={} end
    old[1],old[2]=key,encoded
    styles[nextStyle],nextStyle=old,nextStyle%(planeSize+256)+1
    if not styleCache[key] then styleCache[key]={} end
    styleCache[key][encoded]=art
    return art
end

function preview(layer,encoded)
    return encodeTile(styled(layer,encoded))
end

-- Separable blend functions return 255 times the 8-bit channel result.
-- Only the overlapping coverage is blended. Keep the remaining components
-- in straight RGBA and round once, including semi-transparent backdrops.
local functions={
    multiply=function(b,s) return b*s end,
    screen=function(b,s) return 65025-(255-b)*(255-s) end,
    overlay=function(b,s)
        if b<128 then return 2*b*s end
        return 65025-2*(255-b)*(255-s)
    end,
}
local function channel(fn,b,s,top,base,overlap,sum)
    local value=(s*top+b*base)*255+fn(b,s)*overlap
    return (value+(sum*255)//2)//(sum*255)
end

-- Straight RGBA source-over. Round coverage once per layer. A single
-- unmodified source must also preserve the RGB of its transparent pixels.
local function blend(under,over,opacity,mode,mask,clip)
    local high=unpackTile(over)
    local low=under and unpackTile(under)
    local fn=functions[mode]
    local out={}
    for i=1,384,4 do
        local r,g,b,a=high:byte(i,i+3)
        if mask then
            a=(a*opacity*mask:byte((i+3)//4)+12750)//25500
        else a=(a*opacity+50)//100 end
        if low and (clip or a<255 or fn) then
            local x,y,z,w=low:byte(i,i+3)
            if clip or w==255 then
                -- Opaque destination and source-atop both keep destination
                -- coverage. Cancel its factor before the channel divisions.
                if w==0 or a==0 then
                    r,g,b=x,y,z
                elseif fn then
                    local q=255*(255-a)
                    r=(fn(x,r)*a+x*q+32512)//65025
                    g=(fn(y,g)*a+y*q+32512)//65025
                    b=(fn(z,b)*a+z*q+32512)//65025
                else
                    local q=255-a
                    r=(r*a+x*q+127)//255
                    g=(g*a+y*q+127)//255
                    b=(b*a+z*q+127)//255
                end
                a=w
            elseif a==0 then
                r,g,b,a=x,y,z,w
            else
                local top,base=a*255,w*(255-a)
                local sum=top+base
                if fn then
                    local overlap=a*w
                    top=top-overlap
                    r=channel(fn,x,r,top,base,overlap,sum)
                    g=channel(fn,y,g,top,base,overlap,sum)
                    b=channel(fn,z,b,top,base,overlap,sum)
                else
                    local half=sum//2
                    r=(r*top+x*base+half)//sum
                    g=(g*top+y*base+half)//sum
                    b=(b*top+z*base+half)//sum
                end
                a=(sum+127)//255
            end
        end
        out[#out+1]=string.char(r,g,b,a)
    end
    return table.concat(out)
end

-- Cache by immutable inputs, never by mutable map coordinates. Painting
-- one stamp over hundreds of identical cells then costs a single blend.
local function mix(under,over,opacity,mode,mask,clip)
    if mask==black then return under end
    if mask==white then mask=nil end
    if not under and opacity==100 and not mask then return over end
    -- One bounded, content-only cache across previews and reopened documents.
    local cache=blends
    local id=(clip and '*' or '')..(mode or 'normal')..opacity..(mask or '')
    local row=cache[id]
    local variants=row and row[over]
    local hit=variants and variants[under or false]
    if hit then return hit end
    hit=blend(under,over,opacity,mode,mask,clip)
    -- Retain a small edit margin beyond a full 8 x 512 drawing. Retire
    -- only the oldest entry, pruning empty branches on the way out.
    local old=cache.order[cache.tail]
    if old then
        local branch=cache[old[1]]
        local entries=branch[old[2]]
        entries[old[3]]=nil
        -- false denotes an empty underlay and is a valid surviving key.
        if next(entries)==nil then
            branch[old[2]]=nil
            if not next(branch) then cache[old[1]]=nil end
        end
        row=cache[id]
        variants=row and row[over]
    else old={} end
    old[1],old[2],old[3]=id,over,under or false
    cache.order[cache.tail],cache.tail=old,cache.tail%(planeSize+256)+1
    if not row then row={};cache[id]=row end
    if not variants then variants={};row[over]=variants end
    variants[under or false]=hit
    return hit
end

local seams
-- The Lua modules outlive a closed editor. Drop pixel caches, including
-- neighbouring seam samples, while preserving deferred maps in live callers.
function clearCaches()
    decoded,ring,tail={},{},1
    encoded,outputs,nextSlot={},{},1
    styleCache,styles,nextStyle={},{},1
    blends={order={},tail=1}
    if seams and seams.clearCache then seams.clearCache() end
end
local function paint(p,key,plane)
    if not p.visible or p.group_hidden or p.opacity==0 then return end
    local raw=p.tiles[key]
    if not raw then return end
    local neighbours
    if (p.seam or 0)>0 or (p.transition or 'off')~='off' then
        seams=seams or reqscript('internal/anvilweave/ascii-v1/seams')
        raw,neighbours=seams.tile(p,key,raw,unpackTile,identity,opaque,plane)
    end
    return styled(p,raw),neighbours
end
local function place(e,p,key,low,high,clip,neighbours)
    local mask=mask_read(p,key)
    local result=mix(low,high,p.opacity,p.blend,mask,clip)
    if low and result~=low and (p.transition or 'off')~='off' then
        return seams.transition(p,neighbours,low,result,mask,unpackTile,identity,opaque)
    end
    return result
end
-- Color adjustments, same-layer seams and clipping preserve a fully
-- opaque base. Only a normal, unmasked layer without an underlay effect
-- can safely occlude all earlier layers.
local function start(planes,key)
    for i=#planes,2,-1 do
        local p=planes[i]
        local stamp=not p.clip and p.visible and not p.group_hidden and p.opacity==100 and p.tiles[key]
        if stamp
            and (p.blend or 'normal')=='normal' and (p.transition or 'off')=='off'
            and mask_read(p,key)==white then
            if opaque(stamp) then return i end
        end
    end
    return 1
end
function composite(e,key,checkpoint)
    if not key then return end
    -- A run of clipped layers modifies the nearest unclipped base in
    -- isolation. Apply the base opacity, mask and blend mode only once.
    local art,i=nil,start(e.layers,key)
    while i<=#e.layers do
        local base=e.layers[i]
        local raw,near=paint(base,key,i)
        i=i+1
        while i<=#e.layers and e.layers[i].clip do
            local p=e.layers[i]
            if raw then
                local over,links=paint(p,key,i)
                if over then raw=place(e,p,key,raw,over,true,links) end
            end
            if checkpoint then checkpoint() end
            i=i+1
        end
        if raw then art=place(e,base,key,art,raw,false,near) end
        if checkpoint then checkpoint() end
    end
    return encodeTile(art)
end

local function occupied(e)
    local keys,n={},0
    for _,p in ipairs(e.layers) do
        for k in pairs(p.tiles) do
            if not keys[k] then keys[k]=true;n=n+1 end
        end
        local src=deferred[p.mask]
        if src then
            for _,v in ipairs(src.rows) do
                if not keys[v[1]] then keys[v[1]]=true;n=n+1 end
            end
        else
            for k in pairs(p.mask or {}) do
                if not keys[k] then keys[k]=true;n=n+1 end
            end
        end
    end
    return keys,n
end

function count(e)
    local _,n=occupied(e)
    return n
end

-- validatedFlat is internal only: a complete, already verified snapshot
-- for this exact set of immutable planes. Never use document input here.
function write(e,doc,checkpoint,validatedFlat)
    -- Untouched large masks can be written in their validated hex form.
    -- No promotion or decode/re-encode pass is needed for a flat snapshot.
    local originals={}
    if validatedFlat then
        for i,p in ipairs(e.layers) do
            local src=deferred[p.mask]
            if src and #src.rows>512 then originals[i]=maskIndex(src) end
        end
    elseif checkpoint then prepareMasks(e.layers,checkpoint) end
    if #e.layers<1 or #e.layers>maximum or not valid_stack(e.layers) then return nil,'invalid_layer' end
    local custom=#e.layers~=3
    for _,p in ipairs(e.layers) do
        if p.name~=nil and not valid_name(p.name) then return nil,'invalid_name' end
        if customized(p) or p.name~=nil or p.locked or p.group or (p.blend or 'normal')~='normal'
            or p.mask_inverted or p.mask_disabled or (p.mask and populated(p.mask)) then custom=true end
    end
    local keys,n=occupied(e)
    if n>(e.capacity==4096 and 4096 or e.capacity==2048 and 2048 or 512) then return nil,'too_many_tiles' end
    local extended,planes,flat,order=custom,{},{},{}
    for i,p in ipairs(e.layers) do
        if not p.visible or p.opacity~=100 or i>1 and populated(p.tiles) then extended=true end
        planes[i]={tiles={},visible=p.visible,opacity=p.opacity}
        if custom then
            copy_settings(planes[i],p)
            planes[i].name,planes[i].locked=p.name,p.locked==true
            planes[i].group,planes[i].group_hidden=p.group,p.group_hidden or nil
            if p.blend~='normal' then planes[i].blend=p.blend end
            planes[i].mask_disabled,planes[i].mask_inverted=p.mask_disabled or nil,p.mask_inverted or nil
            if p.mask and populated(p.mask) then planes[i].mask={} end
        end
    end
    for k in pairs(keys) do order[#order+1]=k end
    table.sort(order)
    for _,k in ipairs(order) do
        local art
        if validatedFlat then art=validatedFlat[k] else art=composite(e,k,checkpoint) end
        if art then flat[#flat+1]={k,art} end
        if extended then
            for i,p in ipairs(e.layers) do
                local out=planes[i].tiles
                if p.tiles[k] then out[#out+1]={k,p.tiles[k]} end
                local saved=originals[i]
                local value
                if saved then value=saved[k]
                elseif p.mask and p.mask[k] then value=p.mask[k]:gsub('.',hex) end
                if value then
                    local masks=planes[i].mask
                    masks[#masks+1]={k,value}
                end
            end
        end
        if checkpoint then checkpoint() end
    end
    doc.stack=custom and planes or nil
    doc.layers=not custom and extended and planes or nil
    doc.tiles=flat
    return doc
end
