-- Stable X.Y.Z releases and whitespace-separated version constraints.
--@ module=true

local function parts(version)
    assert(type(version) == 'string', 'expected a version string')
    local a, b, c = version:match('^(%d+)%.(%d+)%.(%d+)$')
    assert(a and not a:find('^0%d') and not b:find('^0%d') and not c:find('^0%d'),
        'invalid stable version: '..version)
    return {a, b, c}
end

function validate(version)
    parts(version)
    return version
end

-- Compare digit strings without losing precision or overflowing a Lua integer.
local function compare(a, b)
    for i=1,3 do
        if #a[i] ~= #b[i] then return #a[i] < #b[i] and -1 or 1 end
        if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
    end
    return 0
end

local function accepts(op, actual, wanted)
    local cmp = compare(actual, wanted)
    if op == '' or op == '=' then return cmp == 0 end
    if op == '>' then return cmp > 0 end
    if op == '>=' then return cmp >= 0 end
    if op == '<' then return cmp < 0 end
    if op == '<=' then return cmp <= 0 end
    assert(op == '^' or op == '~', 'invalid version operator: '..op)
    if cmp < 0 or actual[1] ~= wanted[1] then return false end
    if op == '~' then return actual[2] == wanted[2] end
    -- A caret locks through the first nonzero component.
    if wanted[1] ~= '0' then return true end
    if wanted[2] ~= '0' then return actual[2] == wanted[2] end
    return cmp == 0
end

function matches(version, range)
    local actual = parts(version)
    assert(type(range) == 'string' and range:find('%S'), 'expected a nonempty version range')
    if range:match('^%s*%*%s*$') then return true end
    local matches_all = true
    for term in range:gmatch('%S+') do
        local op, target = term:match('^(%D*)(%d.*)$')
        assert(target, 'invalid version constraint: '..term)
        -- Validate every term even if an earlier one failed to match.
        if not accepts(op, actual, parts(target)) then matches_all = false end
    end
    return matches_all
end

function check_range(range)
    matches('0.0.0', range)
    return range
end
