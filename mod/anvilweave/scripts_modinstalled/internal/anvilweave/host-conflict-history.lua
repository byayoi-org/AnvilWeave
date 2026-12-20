--@ module=true
-- Only game-root exports, never a path supplied by a snapshot. No reads on load.
local MAX_FILES,MAX_BYTES=100,512*1024
local days={31,28,31,30,31,30,31,31,30,31,30,31}

-- Match the UTC names emitted by host-conflict-export, including its
-- numeric collision suffix. Do not interpret the timestamp in local time.
local function rank(name)
    if type(name)~='string' or #name>41 then return end
    local stamp,tail=name:match('^anvilweave%-review%-(%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d)(.-)%.tsv$')
    if not stamp then return end
    local seq=1
    if tail~='' then
        seq=tonumber(tail:match('^%-([1-9]%d?%d?)$') or '')
        if not seq or seq<2 or seq>100 then return end
    end
    local year,month,day=tonumber(stamp:sub(1,4)),tonumber(stamp:sub(5,6)),tonumber(stamp:sub(7,8))
    local leap=year%4==0 and (year%100~=0 or year%400==0)
    local last=month==2 and leap and 29 or days[month]
    if year==0 or not last or day==0 or day>last or tonumber(stamp:sub(10,11))>23
            or tonumber(stamp:sub(12,13))>59 or tonumber(stamp:sub(14,15))>59 then return end
    return stamp..('%03d'):format(seq)
end

-- Stock DFHack exposes isfile/isdir but no portable no-follow open.
-- Reject known links where the host supplies a link predicate. A trusted
-- local installation is still required, including its parent directories.
local function linked(fs,path)
    local check=fs.islink or fs.issymlink
    return check and check(path)~=false
end

local function directory()
    local fs,root=dfhack.filesystem,dfhack.getDFPath()
    assert(type(root)=='string' and not root:find('%c'))
    root=root:gsub('\\','/')
    local prefix=root:match('^[A-Za-z]:/') or root:match('^/')
    assert(prefix and not root:find('//',1,true) and not root:find(':',#prefix+1,true))
    for part in root:sub(#prefix+1):gmatch('[^/]+') do
        assert(part~='.' and part~='..')
        prefix=prefix..part
        assert(not linked(fs,prefix))
        prefix=prefix..'/'
    end
    assert(fs.isdir(root)==true)
    return fs,root,prefix
end

local function regular(fs,path)
    return not linked(fs,path) and fs.isfile(path)==true
end

local function enumerate()
    local fs,root,prefix=directory()
    local entries=fs.listdir(root)
    assert(type(entries)=='table')
    local names,keys,truncated={},{},false
    -- Keep only the newest 100 while walking the host's unsorted listing.
    for _,name in ipairs(entries) do
        assert(type(name)=='string')
        local key=rank(name)
        if key and regular(fs,prefix..name) then
            local lo,hi=1,#keys+1
            while lo<hi do
                local mid=(lo+hi)//2
                if keys[mid]>key then lo=mid+1 else hi=mid end
            end
            if keys[lo]~=key then
                table.insert(keys,lo,key)
                table.insert(names,lo,name)
                if #keys>MAX_FILES then
                    keys[MAX_FILES+1],names[MAX_FILES+1],truncated=nil,nil,true
                end
            end
        end
    end
    return names,truncated
end

function list()
    local ok,names,truncated=pcall(enumerate)
    if not ok then error('Conflict snapshot list unavailable',0) end
    return names,truncated
end

local function contents(file)
    local size=file:seek('end')
    assert(size and size>0 and size<=MAX_BYTES and file:seek('set',0)==0)
    local text=file:read(size)
    assert(text and #text==size and file:seek('end')==size)
    return text
end

local function load_snapshot(name)
    local fs,_,prefix=directory()
    local path=prefix..name
    assert(regular(fs,path))
    local file=assert(io.open(path,'rb'))
    local ok,text=pcall(contents,file)
    local closed=file:close()
    assert(ok and closed)
    return text
end

function read(name)
    if not rank(name) then error('Invalid conflict snapshot name',0) end
    local ok,text=pcall(load_snapshot,name)
    if not ok then error('Conflict snapshot read failed',0) end
    return text
end
