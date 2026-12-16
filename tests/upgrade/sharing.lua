-- The same two API 1 clients run before and after the core update.
local boot,baseline,target,copy=...
local old=boot(baseline)
if old.aw.INTEROP_API~=1 then return end

local function install(h)
    local sessions={}
    local function provider(version)
        h.aw.register('supply',{version=version,requires={anvilweave='^1.42.0'},
            config={goal={default=20,integer=true,min=0,max=100},secret={default=false}},
            lifecycle={start=function(m)
                m:shareConfig('goal','1.0.0')
                m:shareData('stock',{counts={4}},'1.0.0')
            end}})
    end
    provider('2.0.0')
    h.aw.register('viewer',{version='1.0.0',requires={anvilweave='^1.42.0'},
        optional={supply='^2.0.0'},lifecycle={start=function(m)
            local events={}
            sessions[#sessions+1]=events
            m:onShared('supply','goal','display',function(e) events[#events+1]=e end,'^1.0.0')
        end}})
    local function enter(site,goal)
        local writes,count=h.writes,#sessions
        h.enter(site)
        local events=sessions[count+1]
        assert(#sessions==count+1 and #events==1 and events[1].value==goal,table.concat(h.errors,'\n'))
        assert(events[1].kind=='config' and events[1].version=='1.0.0' and h.writes==writes)
        return h.aw.mod('supply',1),h.aw.mod('viewer',1),events
    end
    return enter,provider
end

local saved={}
local original=install(old)
local producer,_,initial=original(saved,20)
producer:configure{goal=0,secret=true}
assert(#initial==2 and initial[2].value==0 and old.writes==1)
old.leave()

local h,site=boot(target),copy(saved)
local enter,provider=install(h)
local supply,viewer,events=enter(site,0)
assert(supply:config('secret') and not viewer:readShared('supply','secret'))
local function stock()
    local ok,value,version=viewer:readShared('supply','stock','^1.0.0')
    assert(ok and version=='1.0.0')
    return value
end
stock().counts[1]=99
assert(stock().counts[1]==4)
h.fail=true
local ok,result=pcall(supply.configure,supply,{goal=7})
h.fail=false
assert((not ok or result==false) and #events==1 and supply:config('goal')==0)
supply:configure{goal=9}
assert(#events==2 and events[2].value==9 and h.writes==1)

-- An incompatible interface and an optional mod downgrade are distinct.
supply:shareConfig('goal','2.0.0')
assert(#events==3 and not events[3].available and events[3].reason=='interface_version')
supply:shareConfig('goal','1.1.0')
assert(#events==4 and events[4].value==9)
provider('1.9.0')
local shared,reason=viewer:readShared('supply','goal')
assert(not shared and reason=='mod_version' and #events==5 and not events[5].available)
provider('2.1.0')
assert(#events==6 and events[6].value==9)
assert(not pcall(supply.configure,supply,{goal=80}))
local retired=h.aw.mod('supply',1)
h.leave()

local fresh,_,next_events=enter({},20)
assert(not pcall(retired.configure,retired,{goal=80}))
assert(not pcall(viewer.readShared,viewer,'supply','goal'))
fresh:configure{goal=12}
assert(#events==6 and #next_events==2 and next_events[2].value==12)
h.leave()
enter(site,9)
assert(#events==6 and #next_events==2)
h.leave()

-- An unchanged configuration schema remains readable on the old core.
local fallback=boot(baseline)
local reopen=install(fallback)
assert(reopen(copy(site),9):config('secret'))
fallback.leave()
print('PASS shared config 20 -> 0 -> 9, rollback read, optional version fallback, listener and handle isolation')
