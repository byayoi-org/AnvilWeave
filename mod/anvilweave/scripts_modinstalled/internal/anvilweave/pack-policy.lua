--@ module=true
-- Player choices belong to the fortress. Never resolve a title-screen scan
-- against the last site's choices, or persist changes on a failed write.
local data=reqscript('internal/anvilweave/data')
local site=reqscript('internal/anvilweave/host-site')
local path='anvilweave.packs/preferences'
local function defaults()
    return {version=1,disabled={},priority={},choices={}}
end
local title=defaults()
local current

local function id(s)
    return type(s)=='string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')
end

local function validate(p)
    assert(type(p)=='table' and p.version==1,'unknown pack preferences version')
    for k in pairs(p) do
        assert(k=='version' or k=='disabled' or k=='priority' or k=='choices','invalid preferences field')
    end
    for k,v in pairs(p.disabled) do assert(id(k) and v==true,'invalid disabled pack') end
    for k,v in pairs(p.priority) do
        assert(id(k) and type(v)=='number' and math.tointeger(v) and v>=0 and v<=999,
            'expected priority from 0 to 999')
    end
    for k,v in pairs(p.choices) do
        assert(type(k)=='string' and k:match('^[%w_.%-]+/[%a]+/[%w_./%-]+$') and id(v),
            'invalid resource choice')
    end
    return p
end

function entered_site(p)
    return p==title and site.loaded()
end

function shutdown()
    current=nil
end

function preferences()
    if not site.loaded() then return title end
    if not current then
        local ok,p=pcall(function() return validate(data.read(path,defaults())) end)
        current=ok and p or defaults()
        if not ok then current.problem=tostring(p) end
    end
    return current
end

-- Retain all equal leaders. The media and language resolvers can then apply
-- their own safe defaults (original asset or identical translated wording).
function leaders(p,key,target,sources)
    local forced=p.choices[key]
    if forced==target then return {} end
    local best,ids=-1,{}
    for _,source in ipairs(sources) do
        if not p.disabled[source] then
            if forced==source then return {source} end
            local n=p.priority[source] or 0
            if n>best then best,ids=n,{} end
            if n==best then ids[#ids+1]=source end
        end
    end
    return ids
end

function update(index,action,key,value)
    local p=preferences()
    assert(p~=title and p==index.prefs,'Reload the fortress and refresh Packs.')
    assert(not p.problem,'Unreadable pack preferences. Saved data was left unchanged.')
    local result=defaults()
    if action~='reset' then
        for _,field in ipairs{'disabled','priority','choices'} do
            for k,v in pairs(p[field]) do result[field][k]=v end
        end
        if action=='choose' then
            local slot=assert(index.slots[key],'unknown resource')
            assert(value==nil or value==slot.target or (slot.options[value] and not slot.options[value].invalid and not p.disabled[value]),
                'unknown or disabled resource provider')
            result.choices[key]=value
        else
            assert(index.providers[key],'unknown resource pack')
            if action=='enable' then result.disabled[key]=nil
            elseif action=='disable' then result.disabled[key]=true
            elseif action=='priority' then
                assert(type(value)=='number','expected a numeric priority')
                result.priority[key]=value~=0 and value or nil
            else error('unknown pack action') end
        end
    end
    data.write(path,validate(result))
    current=result
end
