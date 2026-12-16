-- Declarative data only. Native UI modules are loaded on demand.
--@ module=true

local function label(text)
    assert(type(text) == 'string' and text:find('%S') and not text:find('%c'),
        'expected a nonempty single-line UI label')
    return text
end

function button(text, action, help)
    assert(type(action) == 'function', 'expected a button action')
    assert(help == nil or type(help) == 'string', 'expected button help text')
    return {label=label(text), action=action, help=help}
end

function tab(key, spec)
    assert(type(key) == 'string' and key:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'), 'invalid tab key')
    assert(type(spec)=='table' and not getmetatable(spec), 'expected a UI tab definition')
    for k in pairs(spec) do
        assert(k=='title' or k=='body' or k=='buttons', 'unknown tab field: '..tostring(k))
    end
    assert(spec.body == nil or type(spec.body)=='string' or type(spec.body)=='function',
        'expected tab body text or a function')
    local result = {title=label(spec.title), body=spec.body, buttons={}}
    if spec.buttons == nil then return result end
    assert(type(spec.buttons)=='table', 'expected a button array')
    local n = 0
    for i, b in pairs(spec.buttons) do
        assert(math.type(i)=='integer' and i>0 and i<=#spec.buttons and type(b)=='table',
            'expected a dense button array')
        result.buttons[i] = button(b.label, b.action, b.help)
        n = n + 1
    end
    assert(n==#spec.buttons, 'missing button in array')
    return result
end

function validate(ui)
    if ui == nil then return end
    assert(type(ui)=='table', 'expected a map of tabs')
    for key, spec in pairs(ui) do tab(key, spec) end
end
