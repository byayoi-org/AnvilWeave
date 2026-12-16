--@ module=true
-- Match declarations by script origin. A DF package ID alone is never a
-- provider, a running client, a grant of authority or a compatibility verdict.
local host=reqscript('internal/anvilweave/host-discovery')
local registry=reqscript('internal/anvilweave/registry')
local runtime=reqscript('internal/anvilweave/runtime')
local builtin=debug.getinfo(1,'S').source

local function label(s)
    return type(s)=='string' and #s<=255 and s:find('%S') and not s:find('[/\\:%c]') and s or nil
end

local function partial(out)
    out.partial=true
    out.reason=out.reason or 'invalid_metadata'
end

local function declare(roots,by_id)
    local names={}
    for _,d in ipairs(registry.diagnose()) do
        names[d.id]=true
        local matched={}
        for _,origin in ipairs(d.sources) do
            if d.id=='anvilweave' and origin=='builtin' then origin=builtin end
            local path=origin:sub(1,1)=='@' and host.normalize(origin)
            -- An entry can call register from internal/ rather than its command.
            local root=path and (path:match('^(.+/scripts_modinstalled)/') or
                                  path:match('^(.+/scripts_modactive)/'))
            local row=roots[root]
            if row and not matched[row] then
                matched[row]=true
                table.insert(row.declarations,{id=d.id,ok=d.ok,version=d.version})
            end
        end
    end
    for _,dep in ipairs(registry.findings().dependencies) do
        if dep.state=='missing' and by_id[dep.target] then
            for _,row in ipairs(by_id[dep.target]) do
                table.insert(row.needed_by,dep.owner)
            end
        end
    end
    return names
end

local function less(a,b)
    if a.name~=b.name then return a.name<b.name end
    return a.scope<b.scope
end

local function collect(out,packages)
    local rows,roots,by_id,winners={},{},{},{}
    for _,pkg in ipairs(packages) do
        local id=label(pkg.id)
        if not id then
            partial(out)
        else
            local r={id=id,version=label(pkg.version),numeric_version=pkg.numeric_version,
                active=pkg.active,mounted=#pkg.roots>0,entries={},declarations={},needed_by={}}
            if pkg.version and not r.version then partial(out) end
            rows[#rows+1]=r
            by_id[id]=by_id[id] or {}
            table.insert(by_id[id],r)
            for _,dir in ipairs(pkg.roots) do
                local key=host.normalize(dir)
                if not key or roots[key]~=nil then
                    if key then roots[key]=false end
                    partial(out)
                else roots[key]=r end
            end
            for _,e in ipairs(pkg.entries) do
                local name=label(e.name)
                if not name then partial(out)
                else
                    table.insert(r.entries,{name=name,scope=e.scope,selected=e.selected})
                    if e.selected then
                        if winners[name]~=nil then winners[name]=false;partial(out)
                        else winners[name]=id end
                    end
                end
            end
            table.sort(r.entries,less)
        end
    end
    local names=declare(roots,by_id)
    for _,r in ipairs(rows) do
        r.duplicate=#by_id[r.id]>1
        local same=false
        for _,d in ipairs(r.declarations) do
            if d.id==r.id then same=true end
            if not d.ok then r.blocked=true end
        end
        r.other_source=names[r.id]==true and not same
        r.legacy=not names[r.id] and runtime.has_client(r.id)
        if #r.declarations>0 then r.state='registered'
        elseif r.other_source then r.state='unlinked'
        elseif not r.mounted then r.state='no_scripts'
        else r.state='external' end
        r.shadowed=0
        for _,e in ipairs(r.entries) do
            if e.selected==false then
                r.shadowed=r.shadowed+1
                e.resolved_by=winners[e.name] or nil
            end
        end
    end
    return rows
end

local function inventory(scope,request)
    assert(scope==nil or label(scope),'Expected one DF package ID')
    local ok,sample=pcall(host.snapshot)
    if not ok then sample={available=false,reason='inventory_unavailable'} end
    local out={available=sample.available,world=sample.world or false,partial=sample.partial or false,
        reason=sample.reason,packages={},registered=0,external=0,no_scripts=0,unlinked=0,shadowed=0}
    if not out.available then return out end
    if request then
        for _,pkg in ipairs(sample.packages) do
            if pkg.id==scope then
                for _,entry in ipairs(pkg.entries) do
                    if entry.name==request.name then request[#request+1]=entry end
                end
            end
        end
    end
    -- Resolve all entries before filtering so the winner can be outside the filter.
    for _,r in ipairs(collect(out,sample.packages)) do
        if not scope or r.id==scope then
            out.packages[#out.packages+1]=r
            out[r.state]=out[r.state]+1
            out.shadowed=out.shadowed+r.shadowed
        end
    end
    table.sort(out.packages,function(a,b) return a.id<b.id end)
    return out
end

function snapshot(scope)
    return inventory(scope)
end

-- This identifies one file on disk, never the identity of a running script.
function script_info(id,name)
    if not label(id) or not label(name) or id=='.' or id=='..' or name=='.' or name=='..' then
        return nil,'invalid_request'
    end
    local request={name=name}
    local out=inventory(id,request)
    if not out.available then return nil,'inventory_unavailable' end
    if out.partial then return nil,'incomplete' end
    local pkg=out.packages[1]
    if not pkg then return nil,'missing_package' end
    if pkg.duplicate then return nil,'ambiguous_package' end
    if #request==0 then return nil,'missing_entry' end
    if #request~=1 then return nil,'ambiguous_entry' end
    local entry=request[1]
    if entry.selected==false then return nil,'shadowed' end
    if entry.selected~=true then return nil,'incomplete' end
    local ok,hash,n=pcall(host.fingerprint,entry)
    if not ok then return nil,'read_failed' end
    if not hash then return nil,n end
    return {id=id,name=name,scope=entry.scope,world=out.world,active=pkg.active,
        version=pkg.version,numeric_version=pkg.numeric_version,state=pkg.state,
        legacy=pkg.legacy,other_source=pkg.other_source,sha256=hash,bytes=n}
end

local labels={registered='AW declaration',external='No AW declaration',
    no_scripts='No script mount',unlinked='ID only'}
local function summary(report)
    if not report.available then return 'Discovery unavailable  /  '..report.reason end
    return ('%s%d packages   %d linked   %d without link   %d shadowed'):format(
        report.partial and 'PARTIAL   ' or '',#report.packages,report.registered,
        #report.packages-report.registered,report.shadowed)
end

local function describe(r,world)
    local lines={'DF package  '..r.id..'  '..(r.version or '?'),
        ('%s   /   %s'):format(world and (r.active and 'World active' or 'Outside world list')
            or 'No world loaded',labels[r.state])}
    if r.duplicate then table.insert(lines,'Multiple packages share this ID. Check the installed versions.') end
    if r.other_source then table.insert(lines,'Same AW ID, source not matched. Check the registration script.') end
    if r.legacy then table.insert(lines,'A same-ID AW client is open without a declaration. Ownership unknown.') end
    if #r.needed_by>0 then
        table.insert(lines,'Missing AW dependency for '..table.concat(r.needed_by,', ')..'. The package ID alone cannot satisfy it.')
    end
    for _,d in ipairs(r.declarations) do
        table.insert(lines,('AW  %s  %s  %s'):format(d.id,d.version or '?',d.ok and 'declared' or 'blocked'))
    end
    for _,e in ipairs(r.entries) do
        local text='unresolved'
        if e.selected then text='selected'
        elseif e.selected==false then text='shadowed by '..(e.resolved_by or 'another script path') end
        table.insert(lines,('%s  /  %s  /  %s'):format(e.name,e.scope,text))
    end
    if r.shadowed>0 then table.insert(lines,'Check script search order. Ask the authors to use distinct names.')
    elseif r.state=='external' then table.insert(lines,'Check the author instructions or DFHack log. AW cannot infer runtime state.')
    elseif r.state=='no_scripts' then table.insert(lines,'Content-only packages and inactive world scripts may appear here.') end
    return table.concat(lines,'\n')
end

function content(scope)
    local report,items=snapshot(scope),{}
    for i,r in ipairs(report.packages) do
        local warning=r.other_source or r.duplicate or r.shadowed>0 or #r.needed_by>0
        local target=#r.declarations==1 and r.declarations[1].id or nil
        items[i]={id=r.duplicate and r.id..'/'..i or r.id,title=r.id,sub=labels[r.state]..(r.shadowed>0 and ' / shadowed' or ''),
            state=r.blocked and 'BLOCKED' or warning and 'WARNING' or nil,
            detail=(report.partial and 'Incomplete inventory  /  '..report.reason..'\n' or '')..describe(r,report.world),
            owner=target,action=target and 'Diagnose' or nil}
    end
    return items,summary(report),report.available and 'No matching DF package in this inventory.'
        or 'DFHack package inventory unavailable. Registered mods are still listed in Mods.'
end

function format(report)
    local lines={summary(report)}
    if report.partial then table.insert(lines,'Incomplete inventory  /  '..report.reason) end
    for _,r in ipairs(report.packages) do table.insert(lines,describe(r,report.world)) end
    return table.concat(lines,'\n')
end
