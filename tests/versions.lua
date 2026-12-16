-- From the project root: lua tests/versions.lua (Lua 5.3).
local v = setmetatable({}, {__index=_G})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/versions.lua', 't', v))()

for _, version in ipairs({'0.0.0', '10.2.0', '9007199254740993.12.42'}) do
    assert(v.validate(version) == version)
    assert(v.matches(version, '*') and v.matches(version, version))
end
local function rejects(fn, ...)
    assert(not pcall(fn, ...), 'expected rejection')
end
for _, bad in ipairs({false, 1, '', 'v1.0.0', '1.0', '1.0.0.0', ' 1.0.0', '1.0.0 ',
                      '01.2.3', '1.02.3', '1.2.03', '1.2.3-rc.1', '1.2.3+build'}) do
    rejects(v.validate, bad)
    rejects(v.matches, bad, '*')
end
rejects(v.validate, nil)
rejects(v.check_range, nil)
for _, bad in ipairs({false, 3, '', '  ', '>=', '>= 1.2.3', '1.*', '^1.0', '~0.01.0',
                      '1.2.3 || 2.0.0', '>=1.0.0,<2.0.0', '>=1.0.0<2.0.0', '==1.2.3',
                      '!=1.2.3', '1.2.3+meta', '1.2.3-beta', '>9.9.9 invalid'}) do
    rejects(v.check_range, bad)
    rejects(v.matches, '0.0.0', bad)
end
for _, case in ipairs({
    {'1.0.0', '=1.0.0', true}, {'1.0.1', '1.0.0', false},
    {'1.10.0', '>1.9.99', true}, {'1.0.0', '>1.0.0', false},
    {'1.0.0', '>=1.0.0 <2.0.0', true}, {'2.0.0', '>=1.0.0 <2.0.0', false},
    {'0.5.0', '>=0.5.0 <2.0.0', true}, {'1.0.0', '>=0.5.0 <2.0.0', true},
    {'1.0.0', '>=0.5.0 <1.0.0', false}, {'1.0.0', '^0.5.0', false},
    {'0.5.9', '^1.0.0', false}, {'1.0.0', '^1.0.0', true}, {'1.0.0', '^1.0.1', false},
    {'1.0.1', '^1.0.1', true}, {'1.9.9', '^1.0.1', true}, {'2.0.0', '^1.0.0', false},
    {'1.0.0', '<=1.0.0', true}, {'1.0.1', '<=1.0.0', false},
    {'1.2.2', '^1.2.3', false}, {'1.99.99', '^1.2.3', true}, {'2.0.0', '^1.2.3', false},
    {'0.2.9', '^0.2.3', true}, {'0.3.0', '^0.2.3', false},
    {'0.0.5', '^0.0.5', true}, {'0.0.6', '^0.0.5', false}, {'0.0.1', '^0.0.0', false},
    {'1.2.5', '~1.2.4', true}, {'1.3.0', '~1.2.4', false},
    {'0.0.5', '~0.0.4', true}, {'0.0.3', '~0.0.4', false},
    {'9223372036854775809.0.0', '>9223372036854775808.0.0', true},
}) do
    local version, range, expected = table.unpack(case)
    assert(v.check_range(range) == range)
    assert(v.matches(version, range) == expected, version..' '..range)
end
print('AnvilWeave version tests passed')
