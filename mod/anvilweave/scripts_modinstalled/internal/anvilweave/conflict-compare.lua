--@ module=true
-- Pure AWCS1 comparison. Keep the wire grammar and the verdicts aligned
-- with sdk/Compare-Conflicts.ps1. No input ever supplies an executable action.
local function check(ok)
    if not ok then error('Invalid AWCS1 snapshot',0) end
end

-- Keep empty fields invalid and bound allocations even on delimiter floods.
local function split(s,sep,limit)
    local out,start={},1
    for i=1,limit do
        local stop=s:find(sep,start,true)
        check(stop~=start and start<=#s)
        out[i]=s:sub(start,stop and stop-1 or #s)
        if not stop then return out end
        start=stop+1
    end
    check(false)
end

local function number(s,max)
    check(#s<=10 and s:match('^[0-9]+$') and tonumber(s)<=max)
    return tonumber(s)
end

local function build(s)
    if s~='?' then return number(s,2147483647) end
end

local days={31,28,31,30,31,30,31,31,30,31,30,31}
local function timestamp(s)
    if #s~=16 or not s:match('^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$') then return false end
    local y,m,d=tonumber(s:sub(1,4)),tonumber(s:sub(5,6)),tonumber(s:sub(7,8))
    local leap=m==2 and y%4==0 and (y%100~=0 or y%400==0)
    return y>0 and days[m] and d>=1 and d<=days[m]+(leap and 1 or 0)
        and tonumber(s:sub(10,11))<24 and tonumber(s:sub(12,13))<60 and tonumber(s:sub(14,15))<60
end

local function id(s)
    return #s<=128 and s:match('^[A-Za-z0-9_.%-]+$')
end

local function ids(s,known)
    if s=='?' then return {} end
    local list,seen=split(s,',',64),{}
    for _,v in ipairs(list) do
        check(id(v) and not seen[v] and (not known or known[v]))
        seen[v]=true
    end
    return list
end

local function label(s)
    return #s<=48 and s:match('^[a-z][a-z0-9_]*$')
end

local classes={blocked=true,observed=true,potential=true,informational=true,unknown=true}
local entries={entry_shadowed=true,entry_unresolved=true,resolution_changed=true,scope_override=true}
local function finding(out,line)
    local f=split(line,'\t',10)
    check(#f==10 and f[1]=='F' and (f[2]=='aw' or f[2]=='live') and label(f[3])
        and classes[f[4]] and label(f[5]) and #f[8]<=255 and #f[9]<=255 and #f[10]<=255)
    -- Order matters for script shadowing. Tab cannot occur inside a field.
    local key=table.concat({f[2],f[3],f[6],f[7],f[8],f[9],f[10]},'\t')
    local g=out.groups[key]
    if not g then
        g={source=f[2],code=f[3],packages=ids(f[6],out.packages),owners=ids(f[7]),
            subject=f[8],detail=f[9],focus=f[10],states={}}
        out.groups[key]=g
        if g.source=='live' and g.packages[1] and entries[g.code] then
            -- A lost winner keeps the losing script and its local scope.
            -- This witness may weaken a verdict but never pairs two rows.
            local at=g.detail:find(' > ',1,true)
            local scope=at and g.detail:sub(1,at-1) or g.detail
            g.entry=table.concat({g.packages[1],g.subject,scope},'\t')
        end
    end
    if g.entry and (f[4]=='unknown' or g.code=='entry_unresolved' or g.code=='resolution_changed') then
        out.unresolved[g.entry]=true
    end
    g.states[#g.states+1]=f[4]..'\t'..f[5]
end

function parse(text)
    check(type(text)=='string' and #text<=524288 and text:sub(-1)=='\n')
    if text:find('\r',1,true) then
        check(text:sub(1,1)~='\n' and not text:find('[^\r]\n'))
        text=text:gsub('\r\n','\n')
    end
    check(not text:find('[^\t\n -~]'))
    local lines=split(text:sub(1,-2),'\n',1+1024+384)
    local h=split(lines[1],'\t',10)
    check(#h==10 and h[1]=='AWCS1' and timestamp(h[2]) and (h[6]=='title' or h[6]=='world')
        and (h[7]=='0' or h[7]=='1') and (h[8]=='observed' or h[8]=='partial' or h[8]=='unavailable'))
    for i=3,5 do check(h[i]=='?' or #h[i]<=64 and h[i]:match('^[A-Za-z0-9_.+%-]+$')) end
    local np,nf=number(h[9],1024),number(h[10],384)
    check(#lines==1+np+nf)
    local out={header={utc=h[2],aw=h[3],df=h[4],dfhack=h[5],scope=h[6],partial=h[7]=='1',
        shortcuts=h[8],packages=np,findings=nf},packages={},groups={},unresolved={}}
    for i=2,np+1 do
        local p=split(lines[i],'\t',5)
        check(#p==5 and p[1]=='P' and id(p[2]) and (p[4]=='1' or p[4]=='0' and p[5]=='?'))
        local list=out.packages[p[2]] or {}
        list[#list+1]={disk=build(p[3]),active=p[4]=='1',world=build(p[5])}
        out.packages[p[2]]=list
    end
    for i=np+2,#lines do finding(out,lines[i]) end
    return out
end

-- Lua string ordering can follow the process locale. The SDK sorts ASCII
-- keys, IDs and states by code unit even in a non-English game.
local function ordinal(a,b)
    for i=1,math.min(#a,#b) do
        local x,y=a:byte(i),b:byte(i)
        if x~=y then return x<y end
    end
    return #a<#b
end

local function union(a,b)
    local keys={}
    for k in pairs(a) do keys[#keys+1]=k end
    for k in pairs(b) do if not a[k] then keys[#keys+1]=k end end
    table.sort(keys,ordinal)
    return keys
end

local function add(list,reason)
    list[#list+1]=reason
end

local function known(rows)
    for _,p in ipairs(rows) do
        if not p.disk or p.active and not p.world then return false end
    end
    return true
end

local function package_diff(report,left,right,common)
    local differences,partial={},false
    for _,id in ipairs(union(left,right)) do
        local old,new=left[id] or {},right[id] or {}
        local why={}
        local repeated=#old>1 or #new>1
        local incomplete=not known(old) or not known(new)
        if #old==0 then add(why,'package_added') end
        if #new==0 then add(why,'package_removed') end
        if repeated then add(why,'duplicate_id') end
        if incomplete then add(why,'build_unknown') end
        if #old==1 and #new==1 then
            local a,b=old[1],new[1]
            if a.disk and b.disk and a.disk~=b.disk then add(why,'disk_changed') end
            if a.active~=b.active then add(why,'active_changed') end
            if a.world and b.world and a.world~=b.world then add(why,'world_changed') end
        end
        if #why>0 then
            differences[id]=why
            local status=(#common>0 or repeated or incomplete) and 'uncertain'
                or #old==0 and 'added' or #new==0 and 'removed' or 'changed'
            if status=='uncertain' then partial=true end
            local reasons={table.unpack(common)}
            for _,reason in ipairs(why) do add(reasons,reason) end
            add(report.packageChanges,{id=id,status=status,before=old,after=new,reasons=reasons})
        end
    end
    return differences,partial
end

local function state(s)
    if s then
        local kind,action=s:match('^([^\t]+)\t(.+)$')
        return {classification=kind,action=action}
    end
end

local function compare_group(report,g,old,new,gaps,left,right)
    local function emit(a,b)
        local reasons={table.unpack(gaps)}
        if g.entry and (not b and right.unresolved[g.entry] or not a and left.unresolved[g.entry]) then
            add(reasons,'entry_unresolved')
        end
        local before,after=state(a),state(b)
        if before and before.classification=='unknown' or after and after.classification=='unknown' then
            add(reasons,'classification_unknown')
        end
        local status=#reasons>0 and 'uncertain' or not a and 'added' or not b and 'disappeared'
            or a==b and 'persistent' or 'changed'
        report.counts[status]=report.counts[status]+1
        add(report.items,{source=g.source,code=g.code,packages=g.packages,owners=g.owners,
            subject=g.subject,detail=g.detail,focus=g.focus,before=before,after=after,
            status=status,reasons=reasons})
    end

    -- Consume identical copies before pairing the remaining states in order.
    -- Each side of each observation is emitted exactly once.
    table.sort(old,ordinal)
    table.sort(new,ordinal)
    local unmatched,remaining={},{}
    local i,j=1,1
    while i<=#old or j<=#new do
        if old[i]==new[j] then
            emit(old[i],new[j])
            i,j=i+1,j+1
        elseif not new[j] or old[i] and ordinal(old[i],new[j]) then
            add(unmatched,old[i])
            i=i+1
        else
            add(remaining,new[j])
            j=j+1
        end
    end
    for k=1,math.max(#unmatched,#remaining) do emit(unmatched[k],remaining[k]) end
end

function compare(beforeText,afterText)
    local left,right=parse(beforeText),parse(afterText)
    local a,b=left.header,right.header
    local common={}
    if a.partial or b.partial then add(common,'snapshot_partial') end
    if a.scope~=b.scope then add(common,'scope_changed') end
    if a.aw=='?' or a.df=='?' or a.dfhack=='?' or b.aw=='?' or b.df=='?' or b.dfhack=='?' then
        add(common,'host_unknown')
    end
    local keys_incomplete=a.shortcuts~='observed' or b.shortcuts~='observed'
    local report={format='aw-conflict-compare/1',before=a,after=b,packageChanges={},items={},
        counts={added=0,disappeared=0,changed=0,persistent=0,uncertain=0}}
    local differences,partial=package_diff(report,left.packages,right.packages,common)
    for _,key in ipairs(union(left.groups,right.groups)) do
        local prior,later=left.groups[key],right.groups[key]
        local g=prior or later
        local reasons={}
        for _,reason in ipairs(common) do reasons[reason]=true end
        if #g.packages==0 then reasons.unmapped=true end
        for _,id in ipairs(g.packages) do
            if differences[id] then
                for _,reason in ipairs(differences[id]) do reasons[reason]=true end
            end
        end
        if keys_incomplete and g.code=='hotkey_overlap' then reasons.shortcuts_incomplete=true end
        compare_group(report,g,prior and prior.states or {},later and later.states or {},
            union(reasons,{}),left,right)
    end
    if keys_incomplete then add(common,'shortcuts_incomplete') end
    if partial then add(common,'package_incomplete') end
    if report.counts.uncertain>0 then add(common,'finding_incomplete') end
    report.partial,report.reasons=#common>0,common
    return report
end
