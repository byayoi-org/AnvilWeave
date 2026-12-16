-- Run at the title or on the paused QA_panels copy in a portable installation.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
if phase=='check' then
    assert(dfhack.isSiteLoaded() and df.global.pause_state and dfhack.gui.matchFocusString('dwarfmode/Default'))
    assert(dfhack.getSavePath():gsub('\\','/')==root..'/save/QA_panels')
else
    assert(phase=='title' and not dfhack.isMapLoaded())
end
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and aw.COMPAT_API==1 and aw.HOST_API==1)
assert(aw.isFortressLoaded()==(phase=='check'))
local host=aw.probe{profile='fortress-lua'}
assert(host.ok and host.host.platform=='windows')
assert(aw.probe{profile='smooth-movement'}.ok)
if phase=='check' then
    local size=assert(aw.mapSize())
    local x,y,z=dfhack.maps.getTileSize()
    assert(size.x==x and size.y==y and size.z==z)
else assert(not aw.mapSize()) end
local r1,r2='53.17-r1','53.17-r2'
local current=dfhack.getDFHackVersion()
assert(current==r1 or current==r2)
local other=current==r2 and r1 or r2
local id,blocked,child='qa_compat','qa_host_blocked','qa_host_child'
local initial=#aw.diagnose()
for _,key in ipairs{id,blocked,child} do assert(#aw.compatibility(key).mods==0) end
local function inspect()
    local view=assert(manager.view)
    local w=view.subviews.manager
    assert(w.pages[w.page].id=='compat' and w.item.id=='summary')
    view:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id=='summary')
    view:onInput{LEAVESCREEN=true}
end
local function check()
    aw.register(id,{version='1.0.0',compatibility={df='53.17',dfhack='>=53.17-r1 <53.18-r1',
        features={map={lua={'dfhack.maps.getTileSize'}},missing={lua={'dfhack.noSuchAWFunction'}},
            native_r1={plugins={eventful={dfhack=r1}}},native_r2={plugins={eventful={dfhack=r2}}}}}})
    aw.register(blocked,{version='1.0.0',compatibility={dfhack=other}})
    aw.register(child,{version='1.0.0',requires={[blocked]='^1.0.0'}})
    assert(aw.check(id) and not aw.check(blocked) and not aw.check(child))
    assert(aw.diagnostics(blocked).issues[1].code=='host_version')
    local r=aw.compatibility(id,other)
    assert(r.degraded==1 and r.unavailable==2 and #r.changes==2)
    assert(r.changes[1].after==(current==r1) and r.changes[2].after==(current==r2))
    assert(aw.audit(id).compatibility.unavailable==2)
    local all=aw.compatibility(nil,other)
    assert(all.blocked==2 and #all.changes>=3)
    aw.show('compat',id)
    inspect()
    if phase=='check' then
        local m=aw.mod(id)
        assert(not aw.tryMod(child) and m:canUse('native_'..current:sub(-2)))
        assert(not m:canUse('native_'..other:sub(-2)))
        local x,y,z=m:withFeature('map',function() return dfhack.maps.getTileSize() end,error)
        assert(x>0 and y>0 and z>0)
        assert(m:withFeature('missing',error,function(c,reason)
            return c==m and reason:find('noSuchAWFunction',1,true)~=nil
        end))
        assert(dfhack.run_command('anvilweave-demo compat')==0)
        inspect()
        assert(df.global.pause_state)
    end
end
local ok,err=xpcall(check,debug.traceback)
if manager.view then manager.view:onInput{LEAVESCREEN=true} end
for _,key in ipairs{child,blocked,id} do aw.unregister(key) end
assert(ok,err)
assert(#aw.diagnose()==initial)
print(('PASS AW %s DFHack %s %s, optional map and native checks, hard dependency, UI and cleanup'):format(
    aw.VERSION,current,phase))
