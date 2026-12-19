--@ module=true
-- Stable X.Y.Z constraints from versions.lua. Intervals are [low, high)
-- with nil as positive infinity. A boundary says nothing about availability
-- of a published build.
local zero={'0','0','0'}

local function less(a,b)
    if not a then return false end
    if not b then return true end
    for i=1,3 do
        if #a[i]~=#b[i] then return #a[i]<#b[i] end
        if a[i]~=b[i] then return a[i]<b[i] end
    end
    return false
end

-- Increment a single decimal component without converting it to a Lua number.
local function increment(s)
    local i=#s
    while i>0 and s:byte(i)==57 do i=i-1 end
    local head=i==0 and '1' or s:sub(1,i-1)..string.char(s:byte(i)+1)
    return head..string.rep('0',#s-i)
end

local function successor(v)
    return {v[1],v[2],increment(v[3])}
end

local function bounds(range,low,high)
    if range:match('^%s*%*%s*$') then return low,high end
    for term in range:gmatch('%S+') do
        local op,a,b,c=term:match('^(%D*)(%d+)%.(%d+)%.(%d+)$')
        local v={a,b,c}
        local left,right
        if op=='<' then right=v
        elseif op=='<=' then right=successor(v)
        elseif op=='>' then left=successor(v)
        elseif op=='>=' then left=v
        elseif op=='' or op=='=' then left,right=v,successor(v)
        elseif op=='^' or op=='~' then
            left=v
            if op=='^' and a~='0' then right={increment(a),'0','0'}
            elseif op=='~' or b~='0' then right={a,increment(b),'0'}
            else right=successor(v) end
        else error('invalid version constraint: '..term) end
        if left and less(low,left) then low=left end
        if less(right,high) then high=right end
    end
    return low,high
end

local function format(low,high)
    local first=table.concat(low,'.')
    if high and low[1]==high[1] and low[2]==high[2] and increment(low[3])==high[3] then
        return '='..first
    end
    if not less(zero,low) then return high and '<'..table.concat(high,'.') or '*' end
    return '>='..first..(high and ' <'..table.concat(high,'.') or '')
end

-- Inputs are arrays of validated ranges. Intersect all requirements, then
-- subtract the union of conflicts in one sweep, including overlapping bans.
function intersect(required,excluded)
    local low,high=zero,nil
    for _,range in ipairs(required) do
        low,high=bounds(range,low,high)
        if not less(low,high) then return {} end
    end
    local bans,out={},{}
    for _,range in ipairs(excluded) do
        local a,b=bounds(range,zero,nil)
        if less(a,b) and less(a,high) and less(low,b) then
            bans[#bans+1]={a,b}
        end
    end
    table.sort(bans,function(a,b) return less(a[1],b[1]) end)
    for _,span in ipairs(bans) do
        if less(low,span[1]) then out[#out+1]=format(low,span[1]) end
        if less(low,span[2]) then low=span[2] end
        if not less(low,high) then return out end
    end
    out[#out+1]=format(low,high)
    return out
end
