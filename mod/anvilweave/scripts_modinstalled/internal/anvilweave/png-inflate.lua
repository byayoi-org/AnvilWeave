--@ module=true
-- Bounded zlib stream decoder for PNG (RFC 1950/1951). Keep only a 32 KiB
-- history window and pass bytes directly to the PNG scanline filter.
local lengths={3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258}
local order={16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15}

-- Canonical codes. Store a leading 1 to distinguish different bit lengths.
local function tree(sizes,count,allow_empty)
    local counts,next_code,codes={},{},{}
    local max=0
    for i=0,count-1 do
        local n=sizes[i]
        if n>0 then
            counts[n]=(counts[n] or 0)+1
            max=math.max(max,n)
        end
    end
    local code=0
    for n=1,max do
        code=code*2
        next_code[n]=(1<<n)+code
        code=code+(counts[n] or 0)
        assert(code<=1<<n)
    end
    assert((max==0 and allow_empty) or (max==1 and code==1) or code==1<<max)
    for i=0,count-1 do
        local n=sizes[i]
        if n>0 then
            codes[next_code[n]]=i
            next_code[n]=next_code[n]+1
        end
    end
    return {max=max,codes=codes}
end

local function fixed()
    local lit,dist={},{}
    for i=0,287 do lit[i]=i<144 and 8 or i<256 and 9 or i<280 and 7 or 8 end
    for i=0,31 do dist[i]=5 end
    return tree(lit,288),tree(dist,32)
end
local fixed_lit,fixed_dist=fixed()

local function dynamic(bits,symbol)
    local nl,nd,nc=bits(5)+257,bits(5)+1,bits(4)+4
    assert(nl<=286)
    local sizes={}
    for i=1,19 do sizes[order[i]]=i<=nc and bits(3) or 0 end
    local codes=tree(sizes,19)
    local values,i={},0
    while i<nl+nd do
        local v=symbol(codes)
        local count=1
        if v==16 then count,v=bits(2)+3,assert(values[i-1])
        elseif v==17 then count,v=bits(3)+3,0
        elseif v==18 then count,v=bits(7)+11,0 end
        assert(i+count<=nl+nd)
        for j=i,i+count-1 do values[j]=v end
        i=i+count
    end
    assert(values[256]>0)
    local dist={}
    for j=0,nd-1 do dist[j]=values[nl+j] end
    return tree(values,nl),tree(dist,nd,true)
end

function decode(stream,expected,emit)
    local cmf,flags=stream:byte(1,2)
    assert(#stream>=8 and cmf&15==8 and cmf>>4<=7 and flags&32==0 and (cmf*256+flags)%31==0)
    local pos,last,buffer,available=3,#stream-4,0,0
    local function bits(n)
        while available<n do
            assert(pos<=last)
            buffer=buffer | (stream:byte(pos)<<available)
            pos,available=pos+1,available+8
        end
        local v=buffer&((1<<n)-1)
        buffer,available=buffer>>n,available-n
        return v
    end
    local function symbol(t)
        local code=1
        for i=1,t.max do
            code=(code<<1)|bits(1)
            local v=t.codes[code]
            if v then return v end
        end
        error('invalid Huffman code')
    end
    local window,limit={},1<<((cmf>>4)+8)
    local total,a,b=0,1,0
    local function output(byte)
        assert(total<expected)
        window[total&32767]=byte
        total=total+1
        a=(a+byte)%65521
        b=(b+a)%65521
        emit(byte)
    end
    local final
    repeat
        final=bits(1)
        local mode=bits(2)
        if mode==0 then
            buffer,available=0,0
            local n=bits(16)
            assert(bits(16)==65535-n)
            for i=1,n do output(bits(8)) end
        else
            assert(mode~=3)
            local lit,dist=fixed_lit,fixed_dist
            if mode==2 then lit,dist=dynamic(bits,symbol) end
            while true do
                local v=symbol(lit)
                if v<256 then output(v)
                elseif v==256 then break
                else
                    local length=assert(lengths[v-256])
                    if v>=265 and v<285 then length=length+bits((v-261)//4) end
                    local d=symbol(dist)
                    assert(d<30)
                    local extra=d//2-1
                    local back=d<4 and d+1 or ((2+(d&1))<<extra)+bits(extra)+1
                    assert(back<=total and back<=limit)
                    for i=1,length do output(window[(total-back)&32767]) end
                end
            end
        end
    until final==1
    assert(pos==last+1 and total==expected and ((b<<16)|a)==string.unpack('>I4',stream,last+1))
end
