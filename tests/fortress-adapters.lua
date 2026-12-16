-- Start in a paused disposable QA fortress. Unpause for 15 ticks, then check.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local id='aw_host_probe'
local m=aw.mod(id)
local sources={'unit.death','building.changed','item.created','job.completed','reaction.product','job.created'}
if phase=='check' then
    local ok,r=m:call(id,'result')
    assert(ok and r.done and r.repeats==3 and r.once==1 and r.stale==0)
    assert(not m:cancel('once') and not m:cancel('repeat'))
    for _,key in ipairs(sources) do
        assert(m:isListening(key,'first') and m:off(key,'first'))
        assert(not m:isListening(key,'first'))
    end
    assert(aw.jobStatus().observing==r.observing)
    local data=m:get('probe')
    assert(data.nested.value==17)
    m:delete('probe')
    assert(not m:get('probe'))
    m:clear()
    print(('PASS %s timers, storage, %d Eventful sources and cleanup'):format(aw.VERSION,#sources))
    return
end
assert(phase=='start' and m:get('probe')==nil)
local ids=m:cachedCitizenIds()
assert(#ids>0 and #ids==#m:citizens() and m:unit(ids[1]).id==ids[1])
assert(aw.pluginStatus('eventful',dfhack.getDFHackVersion()).ok)
assert(aw.world().site_id==df.global.plotinfo.site_id)
local w,h,z=dfhack.maps.getTileSize()
local size=assert(aw.mapSize())
assert(size.x==w and size.y==h and size.z==z)
local r={once=0,repeats=0,stale=0,observing=aw.jobStatus().observing}
m:provide('result',function() return r end)
local noop=function() end
for _,key in ipairs(sources) do
    m:on(key,'first',noop)
    m:on(key,'second',noop)
    assert(m:off(key,'second') and m:isListening(key,'first'))
end
assert(aw.jobStatus().observing)
m:set('probe',{nested={value=17}})
m:get('probe').nested.value=0
m:after('once',1,'ticks',function() r.stale=r.stale+1 end)
m:after('once',4,'ticks',function() r.once=r.once+1 end)
m:every('repeat',3,'ticks',function()
    r.repeats=r.repeats+1
    if r.repeats==3 then assert(m:cancel('repeat')) end
end)
-- Independent watchdog so an AW timer failure cannot leave the QA copy running.
assert(dfhack.timeout(15,'ticks',function()
    if not dfhack.isSiteLoaded() or dfhack.getSavePath()~=save then return end
    df.global.pause_state=true
    r.done=true
end))
print(('Ready %s for 15 ticks, %d citizens, %d x %d x %d'):format(aw.VERSION,#ids,w,h,z))
