-- Render UTF-8 notices through DFHack's texture API. No renderer hooks.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local host_time=reqscript('internal/anvilweave/host-time')
local dir=debug.getinfo(1,'S').source:match('^@(.*)[/\\][^/\\]+$')
local font
-- Handles survive map changes. Never delete a texture still on screen.
glyph_cache=glyph_cache or {size=0}
local cache=glyph_cache

local function load_font()
    if font~=nil then return font end
    font=false
    if not dir then return end
    local f=io.open(dir..'/unifont-16.0.04.hex','rb')
    if not f then return end
    local bytes=f:read(4194304)
    f:close()
    if not bytes then return end
    font=bytes
    return font
end

-- The unmodified font is sorted by codepoint with variable-length lines.
-- Search its bytes without parsing all 57,086 glyphs on the first message.
local function bitmap(code)
    local lo,hi=1,#font+1
    while lo<hi do
        local at=(font:find('\n',(lo+hi)//2,true) or hi)+1
        if at>=hi then at=lo end
        local id=tonumber(font:sub(at,at+3),16)
        if not id then return end
        if id>code then hi=at
        else
            local stop=font:find('\n',at,true) or #font+1
            if id==code then
                local bits=font:sub(at+5,stop-1)
                if (#bits==32 or #bits==64) and bits:match('^%x+$') then return bits end
                return
            end
            lo=stop+1
        end
    end
end

-- Match the game's dark stone surface. Keep the original notice glyphs
-- isolated so a themed menu never changes an existing notification or panel.
local inks={normal=0xffdff1f6,gold=0xff58d1ff,muted=0xffa7b5be,
    tab=0xffffffff,subactive=0xff443612,alert=0xff768bff,good=0xffb3d78e}
local over={fg=COLOR_WHITE,keep_lower=true}
local function glyph(code,style)
    local pool=cache
    if inks[style] then
        cache.styles=cache.styles or {}
        cache.styles[style]=cache.styles[style] or {}
        pool=cache.styles[style]
    end
    if pool[code] then return pool[code] end
    local bits=bitmap(code)
    if not bits or cache.size>=2048 then return end
    local width=#bits//4
    local digits=width//4
    local ink=inks[style] or 0xffffffff
    local paper=inks[style] and 0 or 0xff000000
    local bold=style=='tab' or style=='subactive'
    local pixels={}
    for y=0,23 do
        local start=(y-4)*digits+1
        local mask=y>=4 and y<20 and tonumber(bits:sub(start,start+digits-1),16) or 0
        if bold then mask=mask | (mask >> 1) end
        for x=width-1,0,-1 do
            pixels[#pixels+1]=mask & (1<<x)~=0 and ink or paper
        end
    end
    local tiles=host_ui.create_tiles(pixels,width)
    if not tiles or #tiles~=width//4 then return end
    pool[code]={width=width//8,tiles=tiles,overlay=inks[style]~=nil}
    cache.size=cache.size+1
    return pool[code]
end

function prepare(text,style)
    if not host_ui.has_tiles() or not load_font() then return end
    local line={}
    for _,code in utf8.codes(text) do
        local g=glyph(code,style)
        if not g then return end
        line[#line+1]=g
    end
    return line
end

function height(line,w)
    local width,rows=0,2
    for _,g in ipairs(line) do
        if width+g.width>w then width,rows=0,rows+2 end
        width=width+g.width
    end
    return rows
end

-- Native DFHack labels accept tile tokens as well as ordinary strings.
-- Keep the original dialog's scroll, focus and dismissal behavior.
function tokens(text,width)
    local out,top,bottom,cells={},{},{},0
    local function flush()
        for _,t in ipairs(top) do out[#out+1]=t end
        out[#out+1]=NEWLINE
        for _,t in ipairs(bottom) do out[#out+1]=t end
        top,bottom,cells={},{},0
    end
    for part in (text..'\n'):gmatch('([^\n]*)\n') do
        if #out>0 then out[#out+1]=NEWLINE end
        local line=prepare(part)
        if not line then return end
        for _,g in ipairs(line) do
            if cells+g.width>width then flush();out[#out+1]=NEWLINE end
            for i,handle in ipairs(g.tiles) do
                local pos=host_ui.texpos(handle)
                if not pos or pos<=0 then return end
                local row=i<=g.width and top or bottom
                row[#row+1]={tile={ch=32,tile=pos,fg=COLOR_WHITE}}
            end
            cells=cells+g.width
        end
        flush()
    end
    return out
end

function draw(dc,line,x,y,w,h)
    local cx,cy=0,0
    for _,g in ipairs(line) do
        if cx+g.width>w then cx,cy=0,cy+2 end
        if cy+2>h then
            dc:seek(x+w-3,y+h-1):string('...',COLOR_YELLOW)
            return h
        end
        for i,handle in ipairs(g.tiles) do
            local texpos=host_ui.texpos(handle)
            if texpos and texpos>0 then
                dc:seek(x+cx+(i-1)%g.width,y+cy+(i-1)//g.width):tile(32,texpos,g.overlay and over or COLOR_WHITE)
            end
        end
        cx=cx+g.width
    end
    return cy+2
end

local banner
function show(r,other)
    local line=prepare(r.text)
    if not line then return end
    local count=r.count>1 and '  x'..r.count or ''
    if other>0 then count=count..'  +'..other end
    banner={line=line,owner=r.owner,caption=(r.owner..' / '..r.category):sub(1,32)..count,
        until_ms=host_time.milliseconds()+6000}
end

function visible()
    if banner and host_time.milliseconds()>=banner.until_ms then banner=nil end
    return banner~=nil
end

function clear(owner)
    if not owner or (banner and banner.owner==owner) then banner=nil end
end

function paint_banner(dc)
    if not visible() then return end
    dc:fill(0,0,47,4,{ch=32,fg=COLOR_BLACK,bg=COLOR_BLACK})
    dc:seek(1,0):string(banner.caption:sub(1,46),COLOR_LIGHTCYAN)
    draw(dc,banner.line,1,1,46,4)
end
