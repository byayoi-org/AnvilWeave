-- Observe entry into API functions, including rejected calls. This is neither
-- statement coverage nor evidence of native DFHack behaviour. Stock Lua only.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local h=boot('mod/anvilweave')
h.enter({})
local lines,all={},{}
local function location(info)
    local file=info.source:match('[/\\]([^/\\]+%.lua)$')
    if file=='runtime.lua' or file=='anvilweave.lua' then
        return file..':'..info.linedefined
    end
end
local function collect(prefix,object)
    for name,fn in pairs(object) do
        if type(fn)=='function' then
            local key=assert(location(debug.getinfo(fn,'S')),name)
            local list=lines[key] or {}
            lines[key]=list
            list[#list+1]={name=name,label=prefix..name}
            all[#all+1]=prefix..name
        end
    end
end
collect('aw.',h.aw)
collect('m:',getmetatable(h.aw.mod('audit_probe',1)))
h.leave()
if not arg[1] then
    table.sort(all)
    for _,name in ipairs(all) do print(name) end
    return
end

local visited,seen=setmetatable({},{__mode='k'}),{}
local function observe()
    local fn=debug.getinfo(2,'f').func
    if visited[fn] then return end
    visited[fn]=true
    local list=lines[location(debug.getinfo(2,'S'))]
    if not list then return end
    if #list==1 then
        seen[list[1].label]=true
        return
    end
    -- Several generated forwarding methods share a source line. Resolve
    -- the exact closure on the running client instead of counting them all.
    local _,self=debug.getlocal(2,1)
    local mt=getmetatable(self)
    if type(mt)=='table' then
        for _,entry in ipairs(list) do
            if rawget(mt,entry.name)==fn then seen[entry.label]=true end
        end
    end
end
arg[0],arg[1]=arg[1],nil
local test=assert(loadfile(arg[0]))
debug.sethook(observe,'c')
test()
debug.sethook()
for name in pairs(seen) do print('AW_ENTRY '..name) end
