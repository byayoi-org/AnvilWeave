-- Temporary SDK mock data, not DFHack save files. AWCS v1 stores A then B.
-- All lengths/counts are little-endian uint32. Tables are copied by value.
local MAGIC, LIMIT, DEPTH = 'AWCS\1', 4*1024*1024, 64

local function finite(n)
    assert(n > -math.huge and n < math.huge, 'non-finite client state number')
    return n
end

-- Lua's string comparison depends on the process locale.
local function before(a,b)
    if type(a)~=type(b) then return type(a)=='number' end
    if type(a)=='number' then return a<b end
    for i=1,math.min(#a,#b) do
        local x,y=a:byte(i),b:byte(i)
        if x~=y then return x<y end
    end
    return #a<#b
end

local function check_sites(sites)
    assert(type(sites)=='table' and getmetatable(sites)==nil and
        type(sites.A)=='table' and type(sites.B)=='table', 'expected client sites A and B')
    for k in next,sites do assert(k=='A' or k=='B', 'unknown client site') end
end

local function encode(sites)
    check_sites(sites)
    local parts,active,left={MAGIC},{},LIMIT-#MAGIC
    local function spend(n)
        left=left-n
        assert(left>=0, 'client state exceeds 4 MiB')
    end
    local function scalar(v)
        if type(v)=='string' then
            spend(5+#v)
            return 's'..string.pack('<s4',v)
        end
        assert(type(v)=='number', 'expected string or number in client state')
        spend(9)
        if math.type(v)=='integer' then return 'i'..string.pack('<i8',v) end
        return 'd'..string.pack('<d',finite(v))
    end
    local function write(v,depth)
        if type(v)=='boolean' then
            spend(1)
            parts[#parts+1]=v and 'T' or 'F'
        elseif type(v)=='table' then
            assert(depth<=DEPTH, 'client state nested too deeply')
            assert(getmetatable(v)==nil and not active[v], 'expected plain acyclic client state')
            active[v]=true
            spend(5)
            local keys,encoded={},{}
            for k in next,v do
                encoded[k]=scalar(k)
                keys[#keys+1]=k
            end
            table.sort(keys,before)
            parts[#parts+1]='m'..string.pack('<I4',#keys)
            for _,k in ipairs(keys) do
                parts[#parts+1]=encoded[k]
                write(v[k],depth+1)
            end
            active[v]=nil
        else
            parts[#parts+1]=scalar(v)
        end
    end
    write(sites.A,1)
    write(sites.B,1)
    return table.concat(parts)
end

local function decode(bytes)
    assert(type(bytes)=='string' and #bytes<=LIMIT, 'expected client state up to 4 MiB')
    assert(bytes:sub(1,#MAGIC)==MAGIC, 'invalid client state header')
    local pos=#MAGIC+1
    local function take(fmt)
        local value
        value,pos=string.unpack(fmt,bytes,pos)
        return value
    end
    local function read(depth,key)
        local tag=bytes:sub(pos,pos)
        pos=pos+1
        if tag=='s' then return take('<s4') end
        if tag=='i' then return take('<i8') end
        if tag=='d' then return finite(take('<d')) end
        assert(not key, 'invalid client state key')
        if tag=='T' or tag=='F' then return tag=='T' end
        assert(tag=='m', 'invalid client state tag')
        assert(depth<=DEPTH, 'client state nested too deeply')
        local count,values=take('<I4'),{}
        assert(count<=(#bytes-pos+1)//6, 'truncated client state table')
        for i=1,count do
            local k=read(depth,true)
            assert(values[k]==nil, 'duplicate client state key')
            values[k]=read(depth+1)
        end
        return values
    end
    local sites={A=read(1), B=read(1)}
    assert(pos==#bytes+1, 'trailing client state data')
    check_sites(sites)
    return sites
end

return {encode=encode,decode=decode}
