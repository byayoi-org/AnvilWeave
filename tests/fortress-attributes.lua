-- Run only on a disposable, paused test copy: lua -f <path> test-copy
assert((...) == 'test-copy' and df.global.pause_state, 'Use a paused disposable test copy')
local aw = reqscript('anvilweave')
local a, b = aw.mod('aw_test_a', 1), aw.mod('aw_test_b', 1)
local citizens = a:citizens()
local u = assert(citizens[1], 'Need at least one citizen')
local function check()
    local tested = 0
    for _, enum in ipairs({df.physical_attribute_type, df.mental_attribute_type}) do
        for _, key in ipairs(enum) do
            local s = a:stat(u, key)
            assert(#s.sources == 0 and s.value <= s.max and s.max > 0, 'Need unmodified '..key)
            local delta = s.value < s.max and 1 or -1
            local v = a:preview(u, key, 'check', {add=delta})
            assert(a:stat(u, key).value == s.value and v.value == s.value+delta)
            a:buff(u, key, 'check', {add=delta})
            assert(a:stat(u, key).value == v.value)
            assert(a:unbuff(u, key, 'check'))
            local f = a:stat(u, key)
            assert(f.value == s.value and f.max == s.max and f.effective == s.effective, key)
            tested = tested + 1
        end
    end
    local raw = u.body.physical_attrs.STRENGTH
    local base = raw.value
    assert(base + 6 < raw.max_value, 'Need at least 7 points of training headroom')
    a:buff(u, 'strength', 'same', {add=2})
    b:buff(u, 'strength', 'same', {mul=1.5, duration='1d'})
    local expected = math.min(raw.max_value, math.floor((base+2)*1.5+0.5))
    assert(raw.value == expected and #a:stat(u, 'strength').sources == 2)
    b:clearBuffs()
    assert(raw.value == base+2)
    a:clearBuffs()
    assert(raw.value == base)
    local previous = {}
    for _, unit in ipairs(citizens) do
        local s = a:stat(unit, 'strength')
        assert(#s.sources == 0 and s.base <= s.max, 'Need unmodified citizens')
        previous[unit.id] = s.base
    end
    local t = os.clock()
    assert(a:buffMany(citizens, 'strength', 'group', {add=1, duration='1d'}) == #citizens)
    local elapsed = os.clock() - t
    for id, value in pairs(previous) do
        local field = df.unit.find(id).body.physical_attrs.STRENGTH
        assert(field.value == math.min(field.max_value, value+1))
    end
    assert(a:clearBuffs() == #citizens)
    for id, value in pairs(previous) do assert(a:stat(id, 'strength').value == value) end
    print(('PASS: %d attributes, %d citizens, batch %.1f ms'):format(tested, #citizens, elapsed*1000))
end
local ok, err = xpcall(check, debug.traceback)
a:clearBuffs()
b:clearBuffs()
if not ok then error(err) end
