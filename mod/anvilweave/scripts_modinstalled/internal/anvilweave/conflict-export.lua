--@ module=true
-- AWCS1 is a projection of one full in-game inventory. Do not include
-- arguments, paths, provider messages, world names or offline observations.
local host=reqscript('internal/anvilweave/host-conflict-export')
local hosts=reqscript('internal/anvilweave/hosts')
local function version(v)
    return type(v)=='string' and #v<=64 and v:match('^[A-Za-z0-9_.+%-]+$') or '?'
end
local function build(v)
    return type(v)=='number' and math.tointeger(v) and v>=0 and v<=2147483647
        and tostring(math.tointeger(v)) or '?'
end
local function id(s)
    return type(s)=='string' and #s<=128 and s:match('^[A-Za-z0-9_.%-]+$')
end
local function ids(values,known)
    if not values or #values==0 then return '?' end
    if #values>64 then return end
    local seen={}
    for _,v in ipairs(values) do
        if not id(v) or seen[v] or known and not known[v] then return end
        seen[v]=true
    end
    return table.concat(values,',')
end
local function field(s)
    if s==nil then return '?' end
    if type(s)=='string' and #s>0 and #s<=255 and s~='?' and not s:find('[^ -~]')
            and not s:find('[\\/]') then return s end
end

local function row(f,known)
    local packages,detail,focus=f.packages,f.range,nil
    if f.code=='hotkey_overlap' then
        -- Enumeration order is host-dependent. Keep each command attached
        -- to the corresponding package. A reversed winner, by contrast,
        -- is a different entry_shadowed observation.
        local a,b=f.entry,f.peer_entry
        if #packages==2 and packages[2]<packages[1] then
            packages={packages[2],packages[1]}
            a,b=b,a
        end
        if not id(a) or not id(b) then return end
        detail=a..' / '..b
        focus=f.context
        if type(focus)~='string' or #focus>255 or not focus:match('^[A-Za-z0-9_./*%-]+$')
                or focus:sub(1,1)=='/' or focus:find('..',1,true) then return end
    elseif f.scope then
        detail=f.scope..(f.peer_scope and ' > '..f.peer_scope or '')
    end
    -- A build mismatch has a display-only slash between two numbers.
    -- Keep it in the snapshot without relaxing path rejection for free text.
    local subject=f.subject
    if f.code=='active_version_mismatch' then
        local world,disk=subject:match('^world #(%d+) / disk #(%d+)$')
        if not world then return end
        subject='world #'..world..' vs disk #'..disk
    end
    local pkg,owners=ids(packages,known),ids(f.owners)
    subject=field(subject)
    if f.code~='hotkey_overlap' then detail=field(detail) end
    if not pkg or not owners or not subject or not detail or #detail>255 then return end
    return table.concat({'F',f.source,f.code,f.classification,f.action,pkg,owners,subject,detail,focus or '?'},'\t')
end

local function project(report,inventory,utc,aw_version,info,targets)
    local partial=not inventory.available or inventory.partial or report.truncated
    local bytes,packages,findings,known=512,{},{},{}
    for _,p in ipairs(inventory.packages) do
        if #packages>=1024 then partial=true;break end
        if id(p.id) then
            local line=table.concat({'P',p.id,build(p.numeric_version),p.active and '1' or '0',
                p.active and build(p.active_numeric_version) or '?'},'\t')
            packages[#packages+1]=line
            known[p.id]=true
            bytes=bytes+#line+1
        else partial=true end
    end
    for _,f in ipairs(report.issues) do
        if f.source=='aw' or f.source=='live' then
            local line=row(f,known)
            if line and #findings<384 and bytes+#line+1<=524288 then
                if targets and f.source=='aw' then
                    -- Only unambiguous, in-memory registry findings may navigate.
                    if targets[line]==nil then targets[line]=f else targets[line]=false end
                end
                findings[#findings+1]=line
                bytes=bytes+#line+1
            else partial=true end
        end
    end
    table.sort(packages)
    table.sort(findings)
    local lines={table.concat({'AWCS1',utc,version(aw_version),version(info.df),version(info.dfhack),
        inventory.world and 'world' or 'title',partial and '1' or '0',inventory.shortcuts.status,
        #packages,#findings},'\t')}
    for _,line in ipairs(packages) do lines[#lines+1]=line end
    for _,line in ipairs(findings) do lines[#lines+1]=line end
    -- AWCS1 keeps the inventory and shortcut coverage flags separate.
    -- The confirmation describes the actual rows that survived projection.
    local shortcuts=inventory.shortcuts.status
    return table.concat(lines,'\n')..'\n',{packages=#packages,findings=#findings,
        partial=partial or shortcuts~='observed',shortcuts=shortcuts}
end

function encode(report,inventory,utc,aw_version,info)
    local text=project(report,inventory,utc,aw_version,info)
    return text
end

-- Freeze only the bounded, shareable bytes. Confirming never rescans mods
-- or obtains a different inventory from the one described by the dialog.
function capture(report,inventory,aw_version)
    local targets={}
    local text=project(report,inventory,host.timestamp(),aw_version,hosts.info(),targets)
    return text,targets
end

function prepare(report,inventory,aw_version)
    local utc=host.timestamp()
    local text,summary=project(report,inventory,utc,aw_version,hosts.info())
    function summary.save()
        local payload=assert(text,'Conflict snapshot already used')
        text=nil -- also consume failed or reentrant attempts
        return host.write(utc,payload)
    end
    return summary
end

function save(report,inventory,aw_version)
    return prepare(report,inventory,aw_version).save()
end
