--@ module=true
-- Per-channel lookup. Only the data-pack adapter can request logical indices.
-- Native textures always see validated physical indices.
local function variation(t,seed,n)
    local h=seed
    local id=t.variant_id or t.id
    if id then
        -- A moving marker keeps its variant even after leaving the viewport.
        for i=1,#id do h=(h*33+id:byte(i))&0xffffffff end
    else
        h=h ~ (t.x*73856093) ~ (t.y*19349663) ~ (t.z*83492791)
    end
    h=(h ~ (h>>16))*0x45d9f3b & 0xffffffff
    h=(h ~ (h>>16))*0x45d9f3b & 0xffffffff
    return ((h ~ (h>>16))%n)+1
end

local function remap(data,lut)
    if type(data)~='string' or #data%12~=0 or #data>32768*12 then return end
    local parts={}
    for p=1,#data,12 do
        local pos=string.unpack('<I2',data,p+8)*2+1
        if pos>#lut then return end
        parts[#parts+1]=data:sub(p,p+7)..lut:sub(pos,pos+1)..data:sub(p+10,p+11)
    end
    return table.concat(parts)
end

-- Reuse the already projected commands. A frame change touches only the
-- atlas index, never the visibility mask, clipping or spatial cache.
local function timeline(slots,clocks)
    local last,source,drawn,lut
    local clock=reqscript('internal/anvilweave/host-time').tick
    local track={size=#slots,changes=0}
    function track.apply(scene,native)
        local tick=clock()
        local dirty=false
        if tick~=last then
            for _,entry in ipairs(clocks) do
                local tile=entry.frames[(tick//entry.ticks)%#entry.frames+1]
                if entry.rect then
                    -- One clock for the entire footprint, including clipped
                    -- rows. Only materialize cells on a frame transition.
                    if entry.current~=tile then
                        local pos=entry.pos
                        for y=0,entry.rect.h-1 do
                            for x=0,entry.rect.w-1 do
                                slots[pos]=string.pack('<I2',tile+y*entry.columns+x)
                                pos=pos+1
                            end
                        end
                        entry.current=tile
                        dirty=true
                    end
                elseif slots[entry.pos]~=tile then
                    slots[entry.pos]=tile
                    dirty=true
                end
            end
            last=tick
        end
        if not lut or dirty then
            lut=table.concat(slots)
            track.changes=track.changes+1
        end
        if source~=scene.layers or dirty or not drawn then
            local next_layers={}
            for layer,data in pairs(scene.layers) do
                local pixels=(native or remap)(data,lut)
                if not pixels then source=nil;return nil,'animation_index' end
                next_layers[layer]=pixels
            end
            scene.output=nil
            source,drawn=scene.layers,next_layers
        end
        return drawn
    end
    return track
end

-- Use a compact palette only for animated channels. For a variants-only
-- channel the region or marker resolves directly to a physical tile once.
function prepare(spec,rules)
    local moving,varied=false,false
    for name in pairs(rules) do
        local effect=spec.effects[name]
        if effect then
            if effect.ticks then moving=true else varied=true end
        end
    end
    if not moving and not varied then return rules end
    local selectors,variants,clocks,slots,constants={},{},{},{},{}
    local rectangles=false
    local frames,animated=0,{}
    local function insert(tile)
        slots[#slots+1]=string.pack('<I2',tile)
        return #slots-1
    end
    local function constant(tile)
        if not moving then return tile end
        if not constants[tile] then constants[tile]=insert(tile) end
        return constants[tile]
    end
    for key,n in pairs(rules) do
        local effect=spec.effects[key]
        local size=spec.rectangles and spec.rectangles[key]
        local track=spec.tracks and spec.tracks[key]
        if track and moving then
            -- A per-actor track can be on different frames for two units.
            -- Reserve each physical cell once, preserving the atlas stride.
            rectangles=true
            selectors[key]=131072+n
            local w,h=size and size.w or 1,size and size.h or 1
            -- A single-cell track can compile before the PNG header is
            -- read. It has no row offset and needs no atlas stride.
            local stride=size and spec.columns or 1
            frames=frames+w*h*#track.frames
            if frames>1048576 then return nil,'animation_capacity' end
            for _,tile in ipairs(track.frames) do
                for y=0,h-1 do
                    for x=0,w-1 do constant(tile+y*stride+x) end
                end
            end
        elseif size and effect then
            if (spec.format or 1)<5 or not effect.ticks then return nil,'invalid_sequence' end
            local cells=size.w*size.h
            if #slots+cells>65536 then return nil,'palette_capacity' end
            frames=frames+cells*#effect.frames
            if frames>1048576 then return nil,'animation_capacity' end
            rectangles=true
            -- Keep logical keys distinct for animations sharing a first
            -- frame. The source stride stays intact until provider output.
            local block={first=#slots,w=size.w,columns=spec.columns}
            animated[#animated+1]=block
            selectors[key]=131072+#animated*65536
            clocks[#clocks+1]={pos=#slots+1,rect=size,columns=spec.columns,
                ticks=effect.ticks,current=n,frames=effect.frames}
            for y=0,size.h-1 do
                for x=0,size.w-1 do insert(n+y*spec.columns+x) end
            end
        elseif moving and size then
            -- Preserve the original atlas stride, even when a compact palette
            -- contains only a small rectangle from a large source image.
            rectangles=true
            selectors[key]=131072+n
            for y=0,size.h-1 do
                for x=0,size.w-1 do constant(n+y*spec.columns+x) end
            end
        elseif not effect then selectors[key]=constant(n)
        elseif effect.ticks then
            local pos=insert(n)
            selectors[key]=pos
            local frames={}
            for i,f in ipairs(effect.frames) do frames[i]=string.pack('<I2',f) end
            clocks[#clocks+1]={pos=pos+1,ticks=effect.ticks,frames=frames}
        else
            local choices={}
            for i,f in ipairs(effect.frames) do choices[i]=constant(f) end
            variants[#variants+1]=choices
            -- Private tokens are resolved before AW validates provider output.
            selectors[key]=65535+#variants
        end
    end
    if #slots>65536 then return nil,'palette_capacity' end
    local function wrap(provider)
        if not varied and not rectangles then return provider end
        local seed=0
        for i=1,#spec.id do seed=(seed*33+spec.id:byte(i))&0xffffffff end
        return function(view)
            local rows,removed=provider(view)
            if rows then
                for _,t in ipairs(rows) do
                    local choices=variants[t.index-65535]
                    if choices then t.index=choices[variation(t,seed,#choices)] end
                    if t.index>=196608 then
                        local n=t.index-131072
                        local block=assert(animated[n//65536])
                        local offset=n%65536
                        t.index=block.first+(offset//block.columns)*block.w+offset%block.columns
                    elseif t.index>=131072 then t.index=assert(constants[t.index-131072]) end
                end
            end
            return rows,removed
        end
    end
    return selectors,wrap,moving and timeline(slots,clocks) or nil
end
