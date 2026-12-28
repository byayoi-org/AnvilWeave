--@ module=true
-- 8x12 RGBA, same project bytes as the offline maker. No native encoder,
-- path from a project, external utility, or temporary PNG is needed.
local root='internal/anvilweave/ascii-v1/'
local alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local code,decode={},{}
for i=0,63 do
    code[i]=alphabet:sub(i+1,i+1)
    decode[alphabet:byte(i+1)]=i
end
-- Two symbols at a time. Most pixel-art materials contain flat swatches;
-- 16 Base64 symbols represent three aligned RGBA pixels. Only collapse an
-- exactly repeated run, and still reject invalid bytes in its first block.
local pairs64={}
for i=0,4095 do pairs64[i]=code[i>>6]..code[i&63] end
local bytes,char=string.byte,string.char
function encode(pixels)
    assert(#pixels==384)
    local out={}
    local n=0
    local size=pixels:sub(1,380)==pixels:sub(5) and 12 or 384
    for i=1,size,3 do
        local a,b,c=bytes(pixels,i,i+2)
        out[n+1],out[n+2]=pairs64[(a<<4)|(b>>4)],pairs64[((b&15)<<8)|c]
        n=n+2
    end
    local s=table.concat(out)
    if size==12 then return s:rep(32) end
    return s
end
function pixels(s)
    if type(s)~='string' or #s~=512 then return end
    local out={}
    local size=s:sub(1,496)==s:sub(17) and 16 or 512
    local n=0
    for i=1,size,4 do
        local a,b,c,d=bytes(s,i,i+3)
        a,b,c,d=decode[a],decode[b],decode[c],decode[d]
        if not (a and b and c and d) then return end
        n=n+1
        out[n]=char((a<<2)|(b>>4),((b&15)<<4)|(c>>2),((c&3)<<6)|d)
    end
    local raw=table.concat(out)
    if size==16 then return raw:rep(32) end
    return raw
end
local crc={}
for i=0,255 do
    local n=i
    for _=1,8 do n=(n>>1)~((n&1)==1 and 0xedb88320 or 0) end
    crc[i]=n
end
local function chunk(tag,data,checkpoint)
    local s=tag..data
    local n=0xffffffff
    for offset=1,#s,16384 do
        if checkpoint then checkpoint() end
        for i=offset,math.min(#s,offset+16383) do n=(n>>8)~crc[(n~s:byte(i))&255] end
    end
    return string.pack('>I4',#data)..s..string.pack('>I4',n~0xffffffff)
end
function png(rows,width,checkpoint)
    local raw=table.concat(rows)
    local a,b=1,0
    for offset=1,#raw,16384 do
        if checkpoint then checkpoint() end
        for i=offset,math.min(#raw,offset+16383) do a=(a+raw:byte(i))%65521;b=(b+a)%65521 end
    end
    local z={'\120\001'}
    for i=1,#raw,65535 do
        local piece=raw:sub(i,i+65534)
        z[#z+1]=string.pack('<BI2I2',i+#piece>#raw and 1 or 0,#piece,65535-#piece)..piece
    end
    z[#z+1]=string.pack('>I4',(b<<16)|a)
    return '\137PNG\r\n\26\n'..chunk('IHDR',string.pack('>I4I4BBBBB',width or 128,#rows,8,6,0,0,0))
        ..chunk('IDAT',table.concat(z),checkpoint)..chunk('IEND','')
end
local function sheet(out,title,lines,index)
    local data=reqscript(root..'brush-atlas').sheets[title]
    local palette={}
    for i,color in ipairs(data.colors) do palette[('%x'):format(i-1)]=string.pack('>I4',color) end
    local base=#out//12*16
    for row in data.pixels:gmatch('%x+') do out[#out+1]='\0'..row:gsub('%x',palette) end
    local suffix=index and ',style:'..index or ''
    local function rule(part,value)
        lines[#lines+1]='keep[kind:ward,part:'..part..suffix..'] = '..value
    end
    for _,part in ipairs{'wall','roof'} do
        for mask=0,15 do rule(part..',mask:'..mask,base+mask) end
        base=base+16
    end
    rule('floor',base)
    for _,wind in ipairs{'east','west'} do
        rule('flag,wind:'..wind,table.concat({base+1,base+2,base+3,base+4},',')..'@3')
        base=base+4
    end
    rule('flag,wind:still',base+1)
end
themes={'ember','frost','grove','vault'}
suggest={Bedroom='grove',DiningHall='vault',Dormitory='grove',Office='frost',Tomb='frost',
    Barracks='ember',MeetingArea='vault',Hospital='frost',Tavern='vault',Temple='vault',
    Library='grove',Guildhall='vault',Workshop='ember',Furnace='ember',Stockpile='grove'}
function compile(doc,checkpoint)
    if #doc.tiles>4096 or #doc.zones>2048 then return nil,'rule_limit' end
    local rows,lines,styles={},{'format = 10','id = aw_studio','name = Fortress Studio','tile = 8x12'},{}
    sheet(rows,'vault',lines)
    for _,pair in ipairs(doc.zones) do styles[pair[2]]=true end
    local n=0
    for _,theme in ipairs(themes) do
        if styles[theme] then
            n=n+1
            styles[theme]=n
            sheet(rows,theme,lines,n)
        end
    end
    local function pin(i,k)
        return doc.layout.buildings[i+1].pins[k+1]
    end
    local seen={}
    for j,pair in ipairs(doc.zones) do
        if checkpoint and j%32==0 then checkpoint() end
        if seen[pair[1]] then return nil,'rule_limit' end
        seen[pair[1]]=true
        local i,k=pair[1]:match('^(%d+):(%d+)$')
        lines[#lines+1]=('keep[kind:ward,part:zone,pin:%s,style:%d] = 0'):format(pin(i,k),styles[pair[2]])
    end
    local indices,tiles={},{}
    for k,pair in ipairs(doc.tiles) do
        if checkpoint and k%16==0 then checkpoint() end
        if seen[pair[1]] then return nil,'rule_limit' end
        seen[pair[1]]=true
        local i,k,at,face=pair[1]:match('^(%d+):(%d+):(%d+x%d+):(%a+)$')
        local id=indices[pair[2]]
        if not id then
            id=(1+n)*48+#tiles
            tiles[#tiles+1]=assert(pixels(pair[2]))
            indices[pair[2]]=id
        end
        lines[#lines+1]=('keep[kind:ward,part:tile,pin:%s,at:%s,face:%s] = %d'):format(pin(i,k),at,face,id)
    end
    local text=table.concat(lines,'\n')..'\n'
    if #lines>6656+4 or #text>589824 then return nil,'rule_limit' end
    for start=1,#tiles,16 do
        if checkpoint then checkpoint() end
        for y=0,11 do
            local row={'\0'}
            for j=start,start+15 do
                row[#row+1]=tiles[j] and tiles[j]:sub(32*y+1,32*y+32) or string.rep('\0',32)
            end
            rows[#rows+1]=table.concat(row)
        end
    end
    -- The theme banks and custom swatches are packed into strips of 16.
    -- Join consecutive strips without changing any tile numbers. Retain
    -- the old layout for small atlases, even when many pins share a tile.
    if #tiles<=2048 then return text,png(rows,nil,checkpoint) end
    local wide,blank={},string.rep('\0',512)
    for start=1,#rows,24 do
        if checkpoint then checkpoint() end
        for y=start,start+11 do
            local second=rows[y+12]
            wide[#wide+1]=rows[y]..(second and second:sub(2) or blank)
        end
    end
    return text,png(wide,256,checkpoint)
end
