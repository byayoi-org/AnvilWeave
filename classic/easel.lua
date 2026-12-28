--@ module=true
-- Editor-only presentation. A frame is submitted once, never from a timer.
-- Use the bundled glyphs and the same RGBA sheets as exported packs.
local root='internal/anvilweave/ascii-v1/'
local brush=reqscript(root..'brush')
local face=reqscript(root..'brush-atlas').sheets
local dir=debug.getinfo(1,'S').source:match('^@(.*)[/\\][^/\\]+$')
local font
local function bitmap(cp)
    if not font then
        local file=assert(io.open(dir..'/../unifont-16.0.04.hex','rb'))
        font=file:read(4194304)
        file:close()
    end
    local lo,hi=1,#font+1
    while lo<hi do
        local pos=(font:find('\n',(lo+hi)//2,true) or hi)+1
        if pos>=hi then pos=lo end
        local n=tonumber(font:sub(pos,pos+3),16)
        if not n then break end
        if n>cp then hi=pos
        else
            local stop=font:find('\n',pos,true) or #font+1
            if n==cp then return font:sub(pos+5,stop-1) end
            lo=stop+1
        end
    end
    return 'ff8181818181818181818181818181ff'
end
local function rgba(color) return string.pack('>I4',color*256+255) end
-- Numeric entries hold decoded pixels. Their keys point back to zero-based
-- indices. Pin each entry once per frame, even when it is drawn many times.
local function begin(items,limit,max)
    if not items or not items.generation or items.max~=max or #items>max then
        items={limit=limit,max=max,generation=0}
    end
    items.used,items.generation=0,items.generation+1
    return items
end
local function pin(t,index)
    local entry=t[index+1]
    if entry.generation~=t.generation then
        if t.used>=t.max then error('capacity') end
        t.used=t.used+1
        entry.generation=t.generation
    end
    return index
end
local function add(t,id,pixels)
    local n=#t
    pixels.key=id
    t[n+1]=pixels
    t[id]=n
    return pin(t,n)
end
local function glyph(t,cp,color)
    local id=(cp<<24)|color
    local k='t'..id
    if t[k] then return pin(t,t[k]) end
    local bits=bitmap(cp)
    local ink,off=rgba(color),'\0\0\0\0'
    local step=#bits//16
    local rows={}
    for y=0,15 do
        local mask=tonumber(bits:sub(1+y*step,step+y*step),16)
        local row={}
        for x=0,15 do
            local shift=step==2 and 7-x//2 or 15-x
            row[#row+1]=mask&(1<<shift)~=0 and ink or off
        end
        rows[y+1]=table.concat(row)
    end
    return add(t,k,rows)
end
local function solid(t,color)
    local key='s'..color
    if t[key] then return pin(t,t[key]) end
    local row=rgba(color):rep(16)
    local pixels={}
    for y=1,16 do pixels[y]=row end
    return add(t,key,pixels)
end
local function upload(driver,slot,rows,w,h,cols,items)
    if items then
        local blank=('\0'):rep(4*w)
        for start=1,#items,cols do
            for y=1,h do
                local row={'\0'}
                for i=start,start+cols-1 do row[#row+1]=items[i] and items[i][y] or blank end
                rows[#rows+1]=table.concat(row)
            end
        end
    end
    local err=driver.atlas(slot,brush.png(rows,cols*w),w,h)
    if err then error(err) end
end
local themes={vault=0,ember=48,frost=96,grove=144}
local function base(cols)
    local out={}
    for _,name in ipairs{'vault','ember','frost','grove'} do
        local sheet=face[name]
        local palette={}
        for i,c in ipairs(sheet.colors) do palette[('%x'):format(i-1)]=string.pack('>I4',c) end
        for row in sheet.pixels:gmatch('%x+') do out[#out+1]='\0'..row:gsub('%x',palette) end
    end
    -- Two adjacent groups of sixteen stamps share each twelve-row band.
    -- Linear indices (including the four built-in themes) stay unchanged.
    if cols==32 then
        local wide={}
        for i=1,#out,24 do
            for y=i,i+11 do wide[#wide+1]=out[y]..out[y+12]:sub(2) end
        end
        return wide
    end
    return out
end
local function patches(data,key)
    if data[key] then return pin(data,data[key]) end
    local raw=assert(brush.pixels(key))
    local rows={}
    for y=0,11 do rows[y+1]=raw:sub(y*32+1,y*32+32) end
    return add(data,key,rows)
end
local function round(x) return math.floor(x+.5) end
local Canvas={}
Canvas.__index=Canvas
local function emit(self,x,y,w,h,id,slot,opacity)
    local s=self.scale
    local x1,y1=round(x*s),round(y*s)
    local x2,y2=round((x+w)*s),round((y+h)*s)
    if x1<0 or y1<0 or x2>self.w or y2>self.h or x1>=x2 or y1>=y2 then return end
    local a=self.data
    local i=self.size+1
    self.size=i
    local command=string.pack('<I2I2I2I2I2BB',x1,y1,x2-x1,y2-y1,id,self.slots[slot],opacity or 255)
    if a[i]~=command then a[i],self.changed=command,true end
end
function Canvas:box(x,y,w,h,c,a)
    emit(self,x,y,w,h,solid(self.letters,c),1,a)
end
function Canvas:rim(x,y,w,h,c,d)
    d=d or 1
    self:box(x,y,w,d,c);self:box(x,y+h-d,w,d,c)
    self:box(x,y,d,h,c);self:box(x+w-d,y,d,h,c)
end
function Canvas:width(text)
    local size=0
    for _,c in utf8.codes(text) do size=size+(c<128 and 8 or 16) end
    return size
end
function Canvas:text(x,y,str,color,max)
    local left=x
    for _,cp in utf8.codes(str) do
        local w=cp<128 and 8 or 16
        if max and x+w>left+max then break end
        if cp~=32 then emit(self,x,y,w,16,glyph(self.letters,cp,color),1) end
        x=x+w
    end
end
function Canvas:feature(x,y,w,h,theme,id,over,opacity)
    local index=over and 192+patches(self.patches,over) or themes[theme]+id
    emit(self,x,y,w,h,index,2,opacity)
end
function Canvas:ink(x,y,w,h)
    emit(self,x,y,w,h,0,3)
end
-- Recycle only after drawing. A late command can still reference an old
-- entry. Move pinned overflow cells into cold holes, then fix those commands
-- before submit. No second draw callback or bitmap decoding is required.
local function recycle(items,c,id,state)
    local n,old,limit=#items,items.sent or 0,items.limit
    local first,last=old+1,n
    if n<=limit then return first,last end
    if old>limit and n==old and items.used>limit then return end
    -- Preserve the one-frame PNG bridge when a large append jumps across
    -- the streaming capacity. Subsequent rotations stay on the row path.
    if old>0 and old<limit and not items.rotated and n<=items.max then
        return first,last
    end
    local keep=old>limit and items.used or math.max(items.used,limit)
    if keep==n then return first,last end
    local offset=id==2 and 192 or 0
    local moved,hole={},1
    last=keep>old and keep or 0
    for i=keep+1,n do
        local cell=items[i]
        if cell.generation==items.generation then
            while items[hole].generation==items.generation do hole=hole+1 end
            items[items[hole].key]=nil
            items[hole],items[cell.key]=cell,hole-1
            moved[i-1+offset]=hole-1+offset
            first,last=math.min(first,hole),math.max(last,hole)
            hole=hole+1
        else items[cell.key]=nil end
        items[i]=nil
    end
    if next(moved) then
        c.changed=true
        for i,cmd in ipairs(c.data) do
            local index,slot=string.unpack('<I2B',cmd,9)
            if slot==c.slots[id] and moved[index] then
                c.data[i]=cmd:sub(1,8)..string.pack('<I2',moved[index])..cmd:sub(11)
            end
        end
    end
    items.rotated=true
    state.recycles=state.recycles+1
    return first,last
end
-- Copy complete rows, including neighbours of recycled cells.
local function stream(slot,d,id,items,first,last,w,h,cols,state)
    local start=first and (first-1)//cols*cols or 0
    local top=start//cols*h+(id==2 and (192//cols)*h or 0)
    local data={}
    if not first and id==2 then
        for i,line in ipairs(base(cols)) do data[i]=line:sub(2) end
        top=0
    end
    local blank=('\0'):rep(w*4)
    for row=start+1,last,cols do
        for y=1,h do
            for i=row,row+cols-1 do data[#data+1]=items[i] and items[i][y] or blank end
        end
    end
    local raw=table.concat(data)
    local send=id==2 and cols==32 and d.editor_rows_wide or d.editor_rows
    local err=send(slot,raw,top,w)
    if err=='uninitialized' and top>0 then
        state.retries=state.retries+1
        return stream(slot,d,id,items,nil,#items,w,h,cols,state)
    end
    if err then return false end
    state.bytes=state.bytes+#raw
    if top>0 then state.partial=state.partial+1 else state.full=state.full+1 end
    return true
end
local function sync(c,d,id,items,w,h,cols,state)
    local first,last=recycle(items,c,id,state)
    if items.sent==#items and (not first or first>last) then return end
    if id==1 and #items==0 then items.sent=nil;return end
    -- A failed upload must not leave the current generation marked clean.
    -- A PNG replaces the native dynamic surface for this slot only.
    if not items.streamed or not items.sent then first,last=nil,#items end
    items.sent=nil
    items.streamed=d.editor_rows and (id~=2 or cols~=32 or d.editor_rows_wide) and #items<=items.limit and
        stream(c.slots[id],d,id,items,first,last,w,h,cols,state)
    if not items.streamed then
        upload(d,c.slots[id],id==2 and base(cols) or {},w,h,cols,items)
        state.png=state.png+1
    end
    items.sent=#items
end
local function invalidate(t)
    t.letters.sent,t.patches.sent,t.stamp=nil,nil,nil
end
local function flush(t,c,d,stamp,state)
    for attempt=1,2 do
        sync(c,d,1,c.letters,16,16,32,state)
        sync(c,d,2,c.patches,8,12,c.patches.max==4608 and 32 or 16,state)
        t.ng,t.np=#c.letters,#c.patches
        state.letters,state.patches=t.ng,t.np
        if stamp and t.stamp~=stamp then
            local rows={}
            for y=0,11 do rows[y+1]='\0'..stamp:sub(y*32+1,y*32+32) end
            upload(d,t.slots[3],rows,8,12,1)
            t.stamp=stamp
        end
        -- Reuse only the command bytes. Every frame still pins and syncs
        -- all required atlas entries, and is submitted at current dimensions.
        if c.changed or not t.batch then
            t.batch=table.concat(c.data)
            state.builds=(state.builds or 0)+1
        else state.reuses=(state.reuses or 0)+1 end
        local err=d.submit(t.batch,c.w,c.h)
        if not err then return end
        if err~='tile' or attempt==2 then error(err) end
        -- The native batch was rejected, e.g. after clear(). Restore all
        -- three slots once and resubmit without replaying UI side effects.
        invalidate(t)
        state.retries=state.retries+1
    end
end
function frame(t,d,p,draw)
    -- Row limits match editor_rows(). PNG limits follow MAX_SIDE=2048,
    -- with 192 built-in tiles reserved at the front of the patch sheet.
    t.letters=begin(t.letters,3072,4096)
    -- The wide editor streams 4,096 positions plus 512 transient entries.
    -- 192 built-ins + 4,608 custom entries fit a 256 x 1,800 surface.
    local wide=t.screen.capacity==4096
    t.patches=begin(t.patches,wide and 4608 or t.screen.capacity==2048 and 2528 or 832,wide and 4608 or 2528)
    if t.driver~=d or t.gslot~=t.slots[1] or t.pslot~=t.slots[2] or t.sslot~=t.slots[3] then
        invalidate(t)
        t.driver,t.gslot,t.pslot,t.sslot=d,t.slots[1],t.slots[2],t.slots[3]
    end
    local state=t.screen.atlasStats or {full=0,partial=0,bytes=0}
    state.png,state.recycles,state.retries=state.png or 0,state.recycles or 0,state.retries or 0
    t.screen.atlasStats=state
    local w,h=p.screen_pixel_x,p.screen_pixel_y
    local scale=math.min(w/1152,h/752)
    if scale>=1 and scale<1.55 then scale=1 end
    -- Only this screen's last visible frame is retained. Never reuse
    -- a partial frame after an exception in draw, upload or submit.
    local data=t.commands or {}
    t.commands=nil
    local c=setmetatable({w=w,h=h,W=math.floor(w/scale),H=math.floor(h/scale),scale=scale,
        slots=t.slots,letters=t.letters,patches=t.patches,data=data,size=0,changed=not t.batch or #data==0},Canvas)
    draw(c)
    if #data>c.size then
        for j=#data,c.size+1,-1 do data[j]=nil end
        c.changed=true
    end
    flush(t,c,d,t.screen.stamp,state)
    t.commands=data
    return true
end
