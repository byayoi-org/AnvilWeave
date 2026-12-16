--@ module=true
-- Per-client bindings own references. Only this pool may retire dynamic handles.
local ui=reqscript('internal/anvilweave/host-ui')
local time=reqscript('internal/anvilweave/host-time')
local png=reqscript('internal/anvilweave/png')
local sha=reqscript('internal/anvilweave/sha256')
local Pool={}
Pool.__index=Pool
local MAX_BYTES,MAX_EDGE,MAX_CELLS=512*1024,1024,256
local MAX_TILES,MAX_PIXELS=4096,4*1024*1024
local MAX_FADE_PIXELS=65536 -- cap transient Lua upload and host copy per sheet

function new(name)
    local lifetime=ui.texture_lifetime()
    -- DFHack can reload the runtime while the process still owns textures.
    -- Reuse the pool and its quotas across those reloads, including idle bands.
    if lifetime=='process' and rawget(_ENV,'process_pool') then
        process_pool.name=name
        return setmetatable(process_pool,Pool)
    end
    local p=setmetatable({name=name,owners={},sheets={},tiles=0,pixels=0,uploads=0,
        reuses=0,released=0,release_errors=0,retired=0,lifetime=lifetime},Pool)
    if lifetime=='process' then process_pool=p end
    return p
end

local media=reqscript('internal/anvilweave/media-files')

-- Check dimensions before hashing, decoding or allocating pixel buffers.
local function dimensions(bytes)
    if bytes:sub(1,16)~='\137PNG\r\n\26\n\0\0\0\13IHDR' or #bytes<57 then
        return nil,'invalid_png'
    end
    local w,h=string.unpack('>I4I4',bytes,17)
    if w==0 or h==0 then return nil,'invalid_png' end
    if w>MAX_EDGE or h>MAX_EDGE then return nil,'too_large' end
    return w,h
end

local function discard(self,s)
    if self.lifetime=='dynamic' and ui.release_sheet(s.handles) then
        self.tiles,self.pixels=self.tiles-#s.handles,self.pixels-s.pixels
        self.released=self.released+1
    else
        -- The host may have freed a partial batch. Never retry or reuse it.
        -- Reserve its quota so repeated failures cannot leak without bound.
        self.release_errors=self.release_errors+1
    end
end

-- Keep the decoded small sheets packed (four bytes per pixel). Starting
-- an animation must never reread a mod file, including after hot reload.
local block=('<I4'):rep(64)
local function packed(pixels)
    if #pixels>MAX_FADE_PIXELS then return end
    local chunks={}
    for i=1,#pixels,64 do
        local n=math.min(64,#pixels-i+1)
        chunks[#chunks+1]=string.pack(n==64 and block or ('<I4'):rep(n),table.unpack(pixels,i,i+n-1))
    end
    return table.concat(chunks)
end

-- One extra upload, in seven row-major bands. Endpoints use the original
-- sheet or no draw. All bindings for the same source share the bands.
local function prepare(self,s)
    if not s or s.fade then return true end
    local n=#s.handles*7
    if not s.rgba then return false,'fade_too_large' end
    if self.tiles+n>MAX_TILES or self.pixels+s.pixels*7>MAX_PIXELS then
        return false,'limit'
    end
    local pixels={}
    for i=1,s.pixels do
        local p=string.unpack('<I4',s.rgba,(i-1)*4+1)
        local rgb,alpha=p&0xffffff,p>>24
        for level=1,7 do
            pixels[i+(level-1)*s.pixels]=rgb|(((alpha*level+4)//8)<<24)
        end
    end
    local handles,why=ui.create_sheet(pixels,s.w,s.h*7,s.tw,s.th)
    if not handles then return false,why end
    local band={handles=handles,pixels=s.pixels*7}
    self.tiles,self.pixels=self.tiles+#handles,self.pixels+band.pixels
    if #handles~=n then
        discard(self,band)
        return false,'decode_failed'
    end
    self.uploads=self.uploads+1
    s.fade,s.rgba=band,nil
    return true
end

function Pool:prepare_fade(owner,key)
    local r=self.owners[owner] and self.owners[owner][key]
    return prepare(self,r and r.sheet)
end

local function drop(self,s)
    if not s then return end
    s.refs=s.refs-1
    if s.refs>0 then return end
    -- Let the last committed GUI frame drain, including on paused maps.
    -- A re-registration during the grace period takes back ownership.
    local function retire()
        if s.refs==0 and self.sheets[s.id]==s then
            s.timer=nil
            self.retired=self.retired+1
            if self.lifetime=='process' then
                s.idle=true
                return
            end
            self.sheets[s.id]=nil
            if s.fade then discard(self,s.fade) end
            discard(self,s)
        end
    end
    local ok,timer=pcall(time.after,2,'frames',retire)
    if ok and timer then s.timer=timer
    elseif self.lifetime=='process' then retire()
    else
        self.sheets[s.id]=nil
        self.release_errors=self.release_errors+1
    end
end

local function acquire(self,origin,r,tw,th,tiles)
    local bytes,err=media.read_file(origin,r.path,MAX_BYTES,'invalid_png')
    if not bytes then return nil,err end
    local w,h=dimensions(bytes)
    if not w then return nil,h end
    tw,th=tw or w,th or h
    if w%tw~=0 or h%th~=0 then return nil,'grid_mismatch' end
    local cols,rows=w//tw,h//th
    local n=cols*rows
    if tiles and n~=tiles then return nil,'tile_count' end
    if n>MAX_CELLS then return nil,'too_many_tiles' end
    if not ui.graphics() then return nil,'graphics_off' end
    local id=sha.digest(bytes)..':'..tw..':'..th
    local s=self.sheets[id]
    if s then
        if s.timer then time.cancel(s.timer) s.timer=nil end
        s.idle=nil
        self.reuses=self.reuses+1
    else
        if self.tiles+n>MAX_TILES or self.pixels+w*h>MAX_PIXELS then return nil,'limit' end
        local pixels=png.decode(bytes,w,h)
        if not pixels then return nil,'invalid_png' end
        local handles,why=ui.create_sheet(pixels,w,h,tw,th)
        if not handles then return nil,why end
        s={id=id,handles=handles,pixels=w*h,refs=0,cols=cols,rows=rows}
        self.tiles,self.pixels=self.tiles+#handles,self.pixels+s.pixels
        if #handles~=n then
            discard(self,s)
            return nil,'decode_failed'
        end
        s.w,s.h,s.tw,s.th,s.rgba=w,h,tw,th,packed(pixels)
        self.sheets[id]=s
        self.uploads=self.uploads+1
    end
    s.refs=s.refs+1
    return s
end

local function size(v)
    return type(v)=='number' and math.tointeger(v) and v>=1 and v<=MAX_EDGE
end

function image_options(opts)
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain image options')
    for k in pairs(opts) do
        assert(k=='tile_width' or k=='tile_height' or k=='fallback','unknown image option')
    end
    local tw,th=opts.tile_width,opts.tile_height
    assert((tw==nil and th==nil) or (size(tw) and size(th)),'expected both tile sizes in 1..1024')
    local fallback=opts.fallback
    if fallback==nil then fallback='?' end
    assert(type(fallback)=='string' and #fallback>=1 and #fallback<=32
        and not fallback:find('[^ -~]'),'expected 1..32 printable ASCII characters')
    return math.tointeger(tw),math.tointeger(th),fallback
end

function Pool:binding(owner,key)
    return self.owners[owner] and self.owners[owner][key]
end

function Pool:register(owner,origin,key,path,opts,fade,tiles)
    self.name(key)
    path=media.relative(path,'.png')
    local tw,th,fallback=image_options(opts)
    local bindings=self.owners[owner] or {}
    local old=bindings[key]
    local r={path=path,key=key,fallback=fallback,draws=0,fallbacks=0}
    r.sheet,r.reason=acquire(self,origin,r,tw,th,tiles)
    if fade and r.sheet then
        local ok,why=prepare(self,r.sheet)
        if not ok then
            drop(self,r.sheet)
            r.sheet,r.reason=nil,why
        end
    end
    if not r.sheet and old and old.sheet then
        old.reload_error=r.reason
        return false,r.reason
    end
    self.owners[owner]=bindings
    bindings[key]=r
    if old then drop(self,old.sheet) end
    return r.sheet~=nil,r.reason
end

function Pool:remove(owner,key)
    self.name(key)
    local bindings=self.owners[owner]
    if not bindings or not bindings[key] then return false end
    drop(self,bindings[key].sheet)
    bindings[key]=nil
    if not next(bindings) then self.owners[owner]=nil end
    return true
end

function Pool:clear(owner)
    for _,r in pairs(self.owners[owner] or {}) do drop(self,r.sheet) end
    self.owners[owner]=nil
end

function Pool:command(owner,key,index)
    self.name(key)
    assert(index==nil or (size(index) and index<=MAX_CELLS),'expected a tile index in 1..256')
    local bindings=self.owners[owner]
    local r=bindings and bindings[key]
    local count=r and r.sheet and not index and #r.sheet.handles or 1
    return {binding=r,index=index},math.max(count,r and #r.fallback or 1)
end

-- Re-resolve every handle each frame. Never partially paint a sheet or let
-- a missing tile disable the rest of a mod's render layer.
function resolve(cmd,graphics)
    local r=cmd.binding
    if not r then return nil,'?' end
    r.draws=r.draws+1
    local s,index=r.sheet,cmd.index
    if not s then r.last_fallback=r.reason
    elseif not graphics then r.last_fallback='graphics_off'
    elseif index and index>#s.handles then r.last_fallback='index_out_of_range'
    else
        local cells,handles,offset={},s.handles,0
        if cmd.level and cmd.level<8 and s.fade then
            handles,offset=s.fade.handles,(cmd.level-1)*#s.handles
        end
        for i=index or 1,index or #s.handles do
            local pos=ui.texpos(handles[offset+i])
            if not pos then break end
            cells[#cells+1]=pos
        end
        if #cells==(index and 1 or #s.handles) then
            r.last_fallback=nil
            return cells,index and 1 or s.cols,index and 1 or s.rows
        end
        r.last_fallback='texture_unavailable'
    end
    r.fallbacks=r.fallbacks+1
    return nil,r.fallback
end

function Pool:report(id)
    local entries={}
    local cache={tiles=self.tiles,pixels=self.pixels,uploads=self.uploads,reuses=self.reuses,
        released=self.released,release_errors=self.release_errors,sheets=0,retiring=0,
        lifetime=self.lifetime,retired=self.retired,retained_sheets=0,retained_tiles=0,retained_pixels=0}
    for _,s in pairs(self.sheets) do
        if s.idle then
            cache.retained_sheets=cache.retained_sheets+1
            cache.retained_tiles=cache.retained_tiles+#s.handles+(s.fade and #s.fade.handles or 0)
            cache.retained_pixels=cache.retained_pixels+s.pixels+(s.fade and s.fade.pixels or 0)
        else
            cache.sheets=cache.sheets+1
            if s.refs==0 then cache.retiring=cache.retiring+1 end
        end
    end
    -- Idle textures remain charged against the shared capacity.
    cache.tiles,cache.pixels=self.tiles-cache.retained_tiles,self.pixels-cache.retained_pixels
    for owner,bindings in pairs(self.owners) do
        if not id or owner.id==id then
            for key,r in pairs(bindings) do
                local s=r.sheet
                entries[#entries+1]={owner=owner.id,key=key,path=r.path,state=s and 'ready' or 'fallback',
                    reason=r.reason,reload_error=r.reload_error,last_fallback=r.last_fallback,
                    columns=s and s.cols or 0,rows=s and s.rows or 0,refs=s and s.refs or 0,
                    fade_ready=not not (s and s.fade),
                    draws=r.draws,fallbacks=r.fallbacks}
            end
        end
    end
    table.sort(entries,function(a,b)
        if a.owner~=b.owner then return a.owner<b.owner end
        return a.key<b.key
    end)
    return {entries=entries,cache=cache}
end
