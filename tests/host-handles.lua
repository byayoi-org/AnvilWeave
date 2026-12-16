-- Force timer ID reuse, delayed deliveries and partial Eventful registration.
local log={}
local function reported(message) log[#log+1]=message end
local function module(key,env)
    local path='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'..key..'.lua'
    assert(loadfile(path,'t',setmetatable(env,{__index=_G})))()
    return env
end
local fired,pending,cancels=0,nil,0
local host={printerr=reported,timeout=function(delay,unit,cb)
    assert(delay==2 and unit=='ticks')
    pending=cb
    return 7
end,timeout_active=function(id,cb)
    assert(id==7 and cb==nil)
    cancels=cancels+1
    error('already unloaded')
end}
local time=module('host-time',{dfhack=host})
local function record() fired=fired+1 end
local a=time.after(2,'ticks',record)
local stale=pending
assert(not time.cancel(a) and #log==1)
local b=time.after(2,'ticks',record)
stale()
assert(not time.cancel(a) and cancels==1 and fired==0)
pending()
pending()
assert(fired==1 and not time.cancel(b) and cancels==1)
host.timeout=function(_,_,cb) pending=cb end
assert(not time.after(2,'ticks',record))
pending()
assert(fired==1)
host.timeout=function(_,_,cb) pending=cb;error('no timers') end
assert(not pcall(time.after,2,'ticks',record))
pending()
assert(fired==1)

local other=function() end
local plugin={onReactionCompleting={other=other},onReactionComplete={other=other},
    onUnitDeath={other=other},eventType={UNIT_DEATH=1},enableEvent=function() return false end}
local api=module('host-events',{dfhack=host,require=function(key)
    assert(key=='plugins.eventful')
    return plugin
end})
assert(not pcall(api.subscribe,'unit.death','aw',record))
assert(not plugin.onUnitDeath.aw and plugin.onUnitDeath.other==other)
plugin.enableEvent=function(kind,delay) assert(kind==1 and delay==1) end
local stop=api.subscribe('unit.death','aw',record)
local last=plugin.onUnitDeath.aw
last(12)
stop()
local cleanup=api.subscribe('unit.death','aw',record)
stop()
last(15)
assert(fired==2 and plugin.onUnitDeath.other==other)
plugin.onUnitDeath.aw(13)
cleanup()
assert(fired==3 and not plugin.onUnitDeath.aw)

setmetatable(plugin.onReactionComplete,{__newindex=function() error('hook unavailable') end})
assert(not pcall(api.subscribe,'reaction.product','aw',record))
assert(not plugin.onReactionCompleting.aw and plugin.onReactionCompleting.other==other)
setmetatable(plugin.onReactionComplete,nil)
local counts={}
stop=api.subscribe('reaction.product','aw',function(count,arg)
    assert(arg=='product')
    counts[#counts+1]=count
end)
plugin.onReactionCompleting.aw(nil,nil,nil,nil,nil,{1,2})
local after=plugin.onReactionComplete.aw
after('product')
after('product')
stop()
after('product')
assert(table.concat(counts,',')=='2,0' and not plugin.onReactionCompleting.aw and not plugin.onReactionComplete.aw)
assert(plugin.onReactionCompleting.other==other and plugin.onReactionComplete.other==other)
print('PASS timer identity, duplicate callbacks, cancellation errors and Eventful rollback')
