--@ module=true
-- Decode the same bounded bytes that were hashed. No path cache, temporary
-- file, external process or platform codec is needed. Ignore color profiles.
local inflate=reqscript('internal/anvilweave/png-inflate')
local channels={[0]=1,[2]=3,[3]=1,[4]=2,[6]=4}
local adam7={{0,0,8,8},{4,0,8,8},{0,4,4,8},{2,0,4,4},{0,2,2,4},{1,0,2,2},{0,1,1,2}}
local crc={}
for i=0,255 do
    local v=i
    for j=1,8 do v=(v>>1)~(v&1==1 and 0xedb88320 or 0) end
    crc[i]=v
end

local function chunks(bytes)
    local at,data,plte,trns,ended=9,{}
    while at+11<=#bytes do
        local size,kind=string.unpack('>I4c4',bytes,at)
        local endpos=at+8+size
        assert(endpos+3<=#bytes)
        local sum=0xffffffff
        for i=at+4,endpos-1 do sum=(sum>>8)~crc[(sum~bytes:byte(i))&255] end
        assert((sum~0xffffffff)==string.unpack('>I4',bytes,endpos))
        if #data>0 and kind~='IDAT' then ended=true end
        if at==9 then assert(kind=='IHDR' and size==13)
        elseif kind=='IDAT' then
            assert(not ended)
            if size>0 then data[#data+1]=bytes:sub(at+8,endpos-1) end
        elseif kind=='PLTE' then
            assert(not plte and #data==0 and size>0 and size%3==0 and size<=768)
            plte=bytes:sub(at+8,endpos-1)
        elseif kind=='tRNS' then
            assert(not trns and #data==0 and size>0 and size<=256)
            trns=bytes:sub(at+8,endpos-1)
        elseif kind=='IEND' then
            assert(size==0 and endpos+3==#bytes and #data>0)
            return table.concat(data),plte,trns
        else
            -- Unknown critical chunks change how the image is interpreted.
            assert(kind:match('^[a-z]%a%a%a$'))
        end
        at=endpos+4
    end
    error('missing IEND')
end

local function paeth(a,b,c)
    local p=a+b-c
    local da,db,dc=math.abs(p-a),math.abs(p-b),math.abs(p-c)
    if da<=db and da<=dc then return a end
    if db<=dc then return b end
    return c
end

local function pack(r,g,b,a)
    -- DFHack's RGBA32 surface has red at the lowest memory address.
    return r | (g<<8) | (b<<16) | (a<<24)
end

local function unpacker(kind,depth,plte,trns)
    local palette={}
    local max=(1<<depth)-1
    local red,green,blue
    if kind==3 then
        assert(plte and #plte//3<=max+1 and (not trns or #trns<=#plte//3))
        for i=0,#plte//3-1 do
            local r,g,b=plte:byte(3*i+1,3*i+3)
            palette[i]=pack(r,g,b,trns and trns:byte(i+1) or 255)
        end
    elseif trns then
        if kind==0 then
            assert(#trns==2)
            red=string.unpack('>I2',trns)
        else
            assert(kind==2 and #trns==6)
            red,green,blue=string.unpack('>I2I2I2',trns)
        end
    end
    if kind==6 and depth==8 then
        return function(row,x)
            local i=4*x+1
            return pack(row[i],row[i+1],row[i+2],row[i+3])
        end
    end
    local function sample(row,i)
        if depth==8 then return row[i+1] end
        if depth==16 then return row[i*2+1]*256+row[i*2+2] end
        local shift=8-depth-(i*depth)%8
        return (row[(i*depth)//8+1]>>shift)&max
    end
    local function scale(v) return (v*255+max//2)//max end
    return function(row,x)
        local i=x*channels[kind]
        local r=sample(row,i)
        if kind==3 then return assert(palette[r]) end
        local g,b,a=r,r,max
        if kind==0 or kind==4 then
            if kind==4 then a=sample(row,i+1)
            elseif r==red then a=0 end
        else
            g,b=sample(row,i+1),sample(row,i+2)
            if kind==6 then a=sample(row,i+3)
            elseif r==red and g==green and b==blue then a=0 end
        end
        return pack(scale(r),scale(g),scale(b),scale(a))
    end
end

local function pixels(bytes,w,h)
    local width,height,depth,kind,method,filter,interlace=string.unpack('>I4I4BBBBB',bytes,17)
    assert(width==w and height==h)
    assert(method==0 and filter==0 and interlace<=1)
    assert(depth==8 or (depth==16 and kind~=3) or
        ((kind==0 or kind==3) and (depth==1 or depth==2 or depth==4)))
    local bits=depth*assert(channels[kind])
    local stream,plte,trns=chunks(bytes)
    local pixel=unpacker(kind,depth,plte,trns)
    local passes,expected={},0
    for _,p in ipairs(interlace==1 and adam7 or {{0,0,1,1}}) do
        local x,y,dx,dy=table.unpack(p)
        if x<w and y<h then
            local cols,rows=(w-x+dx-1)//dx,(h-y+dy-1)//dy
            local size=(cols*bits+7)//8
            passes[#passes+1]={x=x,y=y,dx=dx,dy=dy,cols=cols,size=size}
            expected=expected+rows*(size+1)
        end
    end
    local out,row,prev={},{},{}
    local stride,pass,idx,at,mode=(bits+7)//8,passes[1],1,0
    inflate.decode(stream,expected,function(v)
        if at==0 then
            assert(v<=4)
            mode,at=v,1
            return
        end
        local left,up,diag=row[at-stride] or 0,prev[at] or 0,prev[at-stride] or 0
        if mode==1 then v=v+left
        elseif mode==2 then v=v+up
        elseif mode==3 then v=v+(left+up)//2
        elseif mode==4 then v=v+paeth(left,up,diag) end
        row[at]=v&255
        if at<pass.size then at=at+1 return end
        local start=pass.y*w+pass.x+1
        for x=0,pass.cols-1 do out[start+x*pass.dx]=pixel(row,x) end
        at,row,prev=0,prev,row
        pass.y=pass.y+pass.dy
        if pass.y>=h then
            idx=idx+1
            pass,row,prev=passes[idx],{},{}
        end
    end)
    assert(not pass and #out==w*h)
    return out
end

function decode(bytes,w,h)
    if type(bytes)~='string' or #bytes>524288 or bytes:sub(1,8)~='\137PNG\r\n\26\n'
        or not (w>=1 and h>=1 and w<=1024 and h<=1024) then return end
    local ok,result=pcall(pixels,bytes,w,h)
    if ok then return result end
end
