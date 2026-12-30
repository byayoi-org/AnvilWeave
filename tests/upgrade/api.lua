-- Compare the two extracted runtimes independently of the current SDK.
-- Existing clients can depend on methods generated at runtime as well.
local boot,baseline,target=...
local original,candidate=boot(baseline),boot(target)
original.enter({})
candidate.enter({})
local old,new=original.aw,candidate.aw
-- Guard against accidentally running the comparison on an incomplete host.
local known={
    ['1.29.0']={core=41,methods=195,flags=42},
    ['1.41.0']={core=54,methods=226,flags=56},
    ['1.42.0']={core=54,methods=233,flags=57},
    ['1.43.0']={core=55,methods=243,flags=58},
    ['1.44.0']={core=55,methods=243,flags=58},
    ['1.45.0']={core=55,methods=261,flags=60},
    ['1.46.0']={core=56,methods=261,flags=61},
    ['1.47.0']={core=56,methods=269,flags=62},
    ['1.48.0']={core=57,methods=269,flags=63},
    ['1.48.1']={core=57,methods=269,flags=63},
    ['1.49.0']={core=57,methods=269,flags=63},
    ['1.49.1']={core=57,methods=269,flags=63},
    ['1.51.0']={core=57,methods=272,flags=64},
    ['1.52.0']={core=57,methods=273,flags=64},
    ['1.53.0']={core=57,methods=273,flags=64},
    ['1.54.0']={core=57,methods=274,flags=64},
    ['1.54.1']={core=57,methods=274,flags=64},
    ['1.54.2']={core=57,methods=274,flags=64},
    ['1.54.3']={core=57,methods=274,flags=64},
    ['1.54.4']={core=57,methods=274,flags=64},
    ['1.54.5']={core=57,methods=274,flags=64},
    ['1.54.6']={core=57,methods=274,flags=64},
    ['1.54.7']={core=57,methods=274,flags=64},
    ['1.54.8']={core=58,methods=274,flags=65},
    ['1.54.9']={core=58,methods=274,flags=65},
    ['1.54.10']={core=59,methods=274,flags=66},
    ['1.54.11']={core=59,methods=274,flags=66},
    ['1.54.12']={core=60,methods=274,flags=67},
    ['1.54.13']={core=61,methods=274,flags=68},
    ['1.54.14']={core=62,methods=274,flags=69},
    ['1.54.15']={core=62,methods=274,flags=69},
    ['1.54.16']={core=62,methods=274,flags=69},
    ['1.54.17']={core=62,methods=274,flags=69},
    ['1.54.18']={core=62,methods=274,flags=69},
    ['1.54.19']={core=62,methods=274,flags=69},
    ['1.54.20']={core=62,methods=274,flags=69},
    ['1.54.21']={core=62,methods=274,flags=69},
    ['1.54.22']={core=62,methods=274,flags=69},
    ['1.54.23']={core=62,methods=274,flags=69},
    ['1.54.24']={core=62,methods=386,flags=70},
    ['1.54.25']={core=62,methods=386,flags=70},
}
local expected=assert(old.API==1 and known[old.VERSION],'Expected a frozen AW baseline')
local upgrade=('AW %s -> %s'):format(old.VERSION,tostring(new.VERSION))
local errors={}
local function fail(message)
    errors[#errors+1]=message
end

local flags=0
for key,value in pairs(old) do
    if key=='API' or key:match('_API$') then
        flags=flags+1
        local current=rawget(new,key)
        if current~=value then
            fail(('aw.%s expected %s, got %s'):format(key,value,tostring(current)))
        end
    end
end

-- Lua permits appended optional parameters (e.g. Client:t's provider).
-- Losing a fixed argument or the variadic tail requires explicit review.
local function compare(prefix,source,target,method)
    local args=method and 1 or 0
    local before=method and getmetatable(source) or source
    local after=method and getmetatable(target) or target
    local previous,current=0,0
    for name,fn in pairs(before) do
        if type(fn)=='function' then
            previous=previous+1
            local path=prefix..name
            local replacement=rawget(target,name)
            if method then replacement=target[name] end
            if type(replacement)~='function' then
                fail(path..' expected function, got '..type(replacement))
            else
                local a,b=debug.getinfo(fn,'u'),debug.getinfo(replacement,'u')
                if a.isvararg and not b.isvararg then
                    fail(path..' lost variadic arguments')
                elseif not b.isvararg and b.nparams<a.nparams then
                    fail(('%s parameter count dropped from %d to %d'):format(
                        path,a.nparams-args,b.nparams-args))
                end
            end
        end
    end
    for _,fn in pairs(after) do
        if type(fn)=='function' then current=current+1 end
    end
    assert(previous>0,'Empty baseline for '..prefix)
    return previous,current
end

-- Frozen AW.Event union (including its six named aliases), SDK 0.4.8.
-- Test name acceptance without starting a sampling loop or loading plugins.
local events=[[
time.hour time.day time.month time.season time.year time.dawn time.dusk weather.change
weather.rain.start weather.rain.stop weather.snow.start weather.snow.stop item.moved
item.container item.stack item.wear item.rotten item.consumed item.destroyed building.created
building.completed building.removed workshop.start workshop.stop workshop.idle workshop.queue
workshop.state job.created job.assigned job.started job.waiting job.suspended job.resumed
job.stalled job.finished job.cancelled job.ended haul.started haul.delivered crop.sown
crop.growth crop.mature crop.harvested crop.removed farm.changed map.paused map.unpaused
unit.death item.created building.changed job.completed production.completed reaction.product
interaction.start interaction.end unit.move.start unit.move.step unit.move.stop unit.move.turn
unit.move.zchange unit.job.change unit.work.start unit.work.change unit.work.stop
unit.work.complete unit.eat.start unit.eat.stop unit.drink.start unit.drink.stop
unit.sleep.start unit.sleep.stop unit.rest.start unit.rest.stop unit.talk.start unit.talk.stop
unit.social.start unit.social.stop unit.social.change unit.stress.change unit.stress.category
unit.emotion.new unit.skill.levelup unit.profession.change
]]
local function check_events(instance,version)
    local count,seen=0,{}
    for event in events:gmatch('%S+') do
        assert(not seen[event],'Duplicate baseline event '..event)
        seen[event]=true
        local ok,result=pcall(instance.isListening,instance,event,'probe')
        if not ok or result~=false then fail(version..' rejected event '..event) end
        count=count+1
    end
    assert(count==83,'Incomplete SDK 0.4.8 event baseline')
    if pcall(instance.isListening,instance,'aw.missing.event','probe') then
        fail(version..' accepted an unknown event')
    end
end

local core,total_core=compare('aw.',old,new)
local client=old.mod('upgrade_api',old.API)
local ok,next_client=pcall(new.mod,'upgrade_api',old.API)
local methods,total_methods
if ok and type(next_client)=='table' then
    methods,total_methods=compare('client:',client,next_client,true)
    assert(core==expected.core and methods==expected.methods and flags==expected.flags,
        ('Incomplete AW %s baseline (%d core, %d methods, %d flags)'):format(old.VERSION,core,methods,flags))
    check_events(client,old.VERSION)
    check_events(next_client,new.VERSION)
else
    fail('aw.mod failed for API 1: '..tostring(next_client))
end
if #errors>0 then
    table.sort(errors)
    error(upgrade..' API regressions:\n  '..table.concat(errors,'\n  '),0)
end
assert(new.check('anvilweave','^'..old.VERSION),upgrade..' rejected the baseline dependency range')
print(('PASS %s: core functions %d -> %d, client methods %d -> %d, %d API constants unchanged, 83 event names retained')
    :format(upgrade,core,total_core,methods,total_methods,flags))

original.leave()
candidate.leave()
