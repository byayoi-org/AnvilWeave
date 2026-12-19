--@ module=true
-- AWCR1 is optional offline evidence. Treat every field as untrusted data.
-- Matching a package build never establishes script ownership or execution.
local host=reqscript('internal/anvilweave/host-review')
local MAX_BUILD=2147483647

-- Preserve empty fields and reject surplus delimiters without allocating an
-- unbounded table. The whole file is capped by the host reader as well.
local function split(text,sep,limit)
    local fields,start={},1
    for i=1,limit do
        local at=text:find(sep,start,true)
        if not at then fields[i]=text:sub(start);return fields end
        fields[i]=text:sub(start,at-1)
        start=at+1
    end
    return {}
end

local function number(text,lo,hi)
    if #text>10 or not text:match('^[0-9]+$') then return end
    local n=tonumber(text)
    if n>=lo and n<=hi then return n end
end

local days={31,28,31,30,31,30,31,31,30,31,30,31}
local function timestamp(s)
    if not s:match('^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$') then return false end
    local y,m,d=tonumber(s:sub(1,4)),tonumber(s:sub(5,6)),tonumber(s:sub(7,8))
    local leap=m==2 and y%4==0 and (y%100~=0 or y%400==0)
    return y>0 and days[m] and d>=1 and d<=days[m]+(leap and 1 or 0)
        and tonumber(s:sub(10,11))<24 and tonumber(s:sub(12,13))<60 and tonumber(s:sub(14,15))<60
end

local function location(text,refs,raw)
    local ref,path,line=text:match('^([0-9]+):([a-zA-Z0-9_./%-]+):([0-9]+)$')
    if not ref or #path>200 or path:find('//',1,true) then return end
    ref,line=number(ref,1,64),number(line,1,1048576)
    if not refs[ref] or not line then return end
    if raw then
        if not path:match('^objects/.+%.txt$') then return end
    elseif not (path:match('^scripts_modinstalled/.+%.lua$') or path:match('^scripts_modactive/.+%.lua$')) then
        return
    end
    for part in path:gmatch('[^/]+') do
        if part=='.' or part=='..' then return end
    end
    return {ref=ref,path=path,line=line}
end

local function label(s)
    return #s<=200 and s:match('^[a-zA-Z0-9_./:*+@|%-]+$')
end

local function finding(line,packages)
    local f=split(line,'\t',6)
    if #f~=6 or f[1]~='F' or not label(f[3]) or not label(f[4]) then return end
    local code,subject,context=f[2],f[3],f[4]
    local raw=code=='raw_duplicate'
    if raw then
        if not subject:match('^[^:]+:[^:]+:[^:]+$') then return end
        if context~='same' and context~='different' and context~='unknown' then return end
    elseif code=='state_callback_collision' then
        if context~='-' then return end
    elseif code~='keybinding_overlap' then return end

    local refs,seen,locations={},{},{}
    for _,value in ipairs(split(f[5],',',64)) do
        local ref=number(value,1,64)
        if not packages[ref] or ref<=(refs[#refs] or 0) then return end
        refs[#refs+1],seen[ref]=ref,true
    end
    if #refs==0 then return end
    if f[6]~='-' then
        for _,value in ipairs(split(f[6],',',8)) do
            local loc=location(value,seen,raw)
            if not loc then return end
            locations[#locations+1]=loc
        end
        if #locations==0 then return end
    end
    return {code=code,subject=subject,context=context,refs=refs,locations=locations}
end

local function parse(text)
    if text:find('[^\t\r\n -~]') then return end
    text=text:gsub('\r\n','\n')
    if text:find('\r',1,true) then return end
    if text:sub(-1)=='\n' then text=text:sub(1,-2) end
    local lines=split(text,'\n',1+64+128)
    if not lines[1] then return end
    local h=split(lines[1],'\t',5)
    if #h~=5 or h[1]~='AWCR1' or not timestamp(h[2]) or not h[3]:match('^[01]$') then return end
    local np,nf=number(h[4],0,64),number(h[5],0,128)
    if not np or not nf or #lines~=1+np+nf then return end
    local out={status='loaded',utc=h[2],partial=h[3]=='1',packages={},findings={}}
    local refs={}
    for i=1,np do
        local p=split(lines[1+i],'\t',4)
        if #p~=4 or p[1]~='P' then return end
        local ref,id,build=number(p[2],1,64),p[3],number(p[4],0,MAX_BUILD)
        if not ref or refs[ref] or #id>128 or id=='.' or id=='..' or not id:match('^[a-zA-Z0-9_.%-]+$')
                or (not build and p[4]~='?') then return end
        refs[ref]=true
        out.packages[i]={ref=ref,id=id,numeric_version=build}
    end
    for i=1,nf do
        local f=finding(lines[1+np+i],refs)
        if not f then return end
        out.findings[i]=f
    end
    return out
end

local function build(n)
    return type(n)=='number' and n>=0 and n<=MAX_BUILD and math.tointeger(n) or nil
end

local function compare(out,inventory)
    local selected,seen={},{}
    local available=type(inventory)=='table' and inventory.available==true and type(inventory.packages)=='table'
    local incomplete=not available or inventory.partial or out.partial
    if available then
        for _,row in ipairs(inventory.packages) do
            if selected[row.id] or row.duplicate then selected[row.id]=true
            else selected[row.id]=row end
        end
    end
    for _,p in ipairs(out.packages) do
        seen[p.id]=(seen[p.id] or 0)+1
    end
    for _,p in ipairs(out.packages) do
        local row=selected[p.id]
        local v=p.numeric_version
        p.match='unknown'
        if seen[p.id]>1 or row==true then
            p.match='ambiguous'
        elseif not row then
            if not incomplete then p.match='missing' end
        else
            local disk=build(row.numeric_version)
            local world=row.active and build(row.active_numeric_version)
            if v and ((disk and v~=disk) or (world and v~=world)) then
                p.match='mismatch'
            elseif not incomplete and v and disk==v and (row.mounted or row.active)
                    and (not row.active or world==v) then
                p.match='matched'
            end
        end
    end
end

function snapshot(discovery)
    local text,status,reason=host.read()
    if text then
        local result=parse(text)
        if result then
            compare(result,discovery)
            return result
        end
        status,reason='invalid','invalid_format'
    end
    return {status=status,reason=reason,partial=status~='absent',packages={},findings={}}
end
