-- Run at the title or on a paused QA_panels (or explicitly QA_A / QA_B)
-- copy in a portable installation with anvilweave-demo installed.
local guard,phase,side=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
if phase=='check' then
    assert(dfhack.isSiteLoaded() and df.global.pause_state and dfhack.gui.matchFocusString('dwarfmode/Default'))
    assert(side==nil or side=='A' or side=='B')
    assert(dfhack.getSavePath():gsub('\\','/')==root..'/save/QA_'..(side or 'panels'))
else
    assert(phase=='title' and not dfhack.isMapLoaded())
end
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and aw.COMPAT_API==1 and aw.HOST_API==1)
assert(aw.isFortressLoaded()==(phase=='check'))
local host=aw.probe{profile='fortress-lua'}
assert(host.ok and host.host.platform=='windows')
local current=dfhack.getDFHackVersion()
local supported={['53.17-r1']='53.17',['53.17-r2']='53.17',['53.18-r1']='53.18'}
local version=assert(supported[current],'Unexpected DFHack release')
assert(host.host.df==version and host.host.dfhack==current)
assert(aw.probe{profile='smooth-movement'}.ok)
if phase=='check' then
    local size=assert(aw.mapSize())
    local x,y,z=dfhack.maps.getTileSize()
    assert(size.x==x and size.y==y and size.z==z)
    local movement=assert(aw.smoothMovement())
    local raw,rc=dfhack.run_command_silent('smooth-movement')
    assert(rc==0 and type(raw)=='string')
    local function verify(label,value,on,off)
        assert(type(value)=='boolean')
        assert(raw:match(label..'%s*:%s*(%a+)')==(value and on or off),label)
    end
    verify('smooth%-movement',movement.enabled,'enabled','disabled')
    verify('sprite flipping',movement.flip,'on','off')
    verify('lower z%-level animation',movement.zlevel,'on','off')
else assert(not aw.mapSize()) end
-- r2 is only a comparison target on 53.18, never an accepted host above.
local r1,r2=version..'-r1',version..'-r2'
local other=current==r2 and r1 or r2
local id,blocked,child='qa_compat','qa_host_blocked','qa_host_child'
local initial=#aw.diagnose()
local baseline=aw.compatibility(nil,other)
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
    aw.register(id,{version='1.0.0',compatibility={df=version,dfhack='>='..r1..' <='..r2,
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
    assert(all.blocked==baseline.blocked+2 and #all.changes>=#baseline.changes+3)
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
        assert(aw.mod('anvilweave_demo'):canUse('dimensions'))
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
