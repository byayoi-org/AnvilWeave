-- Snapshot public AW declarations after registration, before the first
-- lifecycle check or external probe. Log strings never drive attribution.
local aw, clients, order, version, stage = ...
local report=aw.audit()
local host=report.compatibility.host
assert(host.platform=='windows' and host.dfhack==version and host.df==version:match('^[^-]+'),
    'Inconsistent simulated host')
local policy=aw.probe{profile='fortress-lua'}
local mods={}
for _,m in ipairs(report.compatibility.mods) do mods[m.id]=m end
-- Compare the declared contract, not dynamic availability or the profile's
-- host list (which is expected to change when updating AW).
local registry={}
local registered=aw.diagnose()
for _,row in ipairs(registered) do registry[row.id]=row end
local edges={}
if stage=='declarations' then
    assert(#registered==#clients+1 and registry.anvilweave, 'Unexpected registered owner')
    for _,edge in ipairs(aw.diagnostics().dependencies) do
        local list=edges[edge.owner] or {}
        list[#list+1]=table.concat({edge.optional and 'optional' or 'requires',
            edge.target,edge.range,edge.state,edge.found or '-'},':')
        edges[edge.owner]=list
    end
end
local function contract(id,m)
    local declarations={}
    local function add(...)
        local fields={...}
        for i=1,#fields do
            fields[i]=tostring(fields[i])
            assert(not fields[i]:find('[%c|;:]'),'Invalid declaration token')
        end
        declarations[#declarations+1]=table.concat(fields,':')
    end
    local row=registry[id]
    if not row then return '-' end
    for _,kind in ipairs{'requires','optional','conflicts'} do
        for other,range in pairs(row[kind] or {}) do add(kind,other,range) end
    end
    for _,resource in ipairs(row.exclusive or {}) do add('exclusive',resource) end
    for _,feature in ipairs(m and m.features or {}) do
        add('feature',feature.key)
        for _,c in ipairs(feature.checks) do
            add('check',feature.key,c.kind,c.name,c.kind=='profile' and '-' or c.expected)
        end
    end
    for _,p in ipairs(report.plugins) do
        if p.owner==id then add('plugin',p.name,p.optional and 'optional' or 'required',p.expected) end
    end
    table.sort(declarations)
    return #declarations==0 and '-' or table.concat(declarations,';')
end
local issues={}
for _,v in ipairs(report.issues) do
    if v.severity=='error' or v.code=='optional_version' or v.code=='optional_blocked' then
        for _,id in ipairs(v.affected) do
            issues[id]=issues[id] or {}
            table.insert(issues[id],v)
        end
    end
end
local rows={}
local function emit(...)
    local values={...}
    for i=1,select('#',...) do
        local value=tostring(values[i] or '-')
        assert(#value<=4096 and not value:find('[%c|]'),'Malformed update evidence')
        values[i]=value
    end
    rows[#rows+1]=table.concat(values,'|')
end
emit(aw.VERSION,version,stage,order,policy.ok and 'supported' or 'unknown')
for _,client in ipairs(clients) do
    local id=client.id
    local m=mods[id]
    local match=m and m.version==client.version
    local codes,flags={},{}
    local function flag(code)
        if not flags[code] then codes[#codes+1]=code; flags[code]=true end
    end
    local profile,df,hack,target
    if not match then flag('registration') end
    for _,p in ipairs(report.plugins) do
        if p.owner==id and p.optional and not p.ok then flag('fallback') end
    end
    for _,check in ipairs(m and m.checks or {}) do
        if check.kind=='profile' then profile=check.name
        elseif check.kind=='df' then df=check.expected
        elseif check.kind=='dfhack' then hack=check.expected end
        if not check.ok then
            if check.kind=='df' or check.kind=='dfhack' then flag(check.kind)
            elseif check.kind=='profile' and check.code=='host_version' then flag('profile')
            else flag('unknown') end
        end
    end
    for _,v in ipairs(issues[id] or {}) do
        if v.code=='optional_version' or v.code=='optional_blocked' then
            flag('fallback')
        elseif v.code=='host_version' then
            if not (flags.df or flags.dfhack or flags.profile) then flag('unknown') end
        elseif v.code=='blocked' then
            flag('blocked')
            target=target or v.target
        elseif v.code=='missing' or v.code=='version' or v.code=='cycle' or v.code=='conflict'
            or v.code=='exclusive' or v.code=='duplicate_id' then
            flag(v.code)
            target=target or v.target
        else flag('unknown') end
    end
    if m and m.status=='blocked' and #codes==0 then flag('unknown') end
    table.sort(codes)
    local fields={id,client.version,match and m.status or 'unknown',profile,
        #codes>0 and table.concat(codes,',') or 'none',df,hack,target,contract(id,m)}
    local width=9
    if stage=='declarations' then
        local row=registry[id]
        assert(match and row and row.version==client.version and #row.sources==1,'Missing or ambiguous owner')
        fields[10]=row.ok and 'ready' or 'blocked'
        fields[11]=edges[id] and table.concat(edges[id],';') or '-'
        width=11
    end
    emit(table.unpack(fields,1,width))
end
local f=assert(io.open('update-'..order..'.txt','wb'))
assert(f:write(table.concat(rows,'\n'),'\n'))
assert(f:close())
