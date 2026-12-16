-- A deliberately different test host. Only the internal adapters are replaced.
-- No dfhack timers, storage, native events, map or unit API are available here.
local loaded,tick=false,0
local modules,handles,listeners,records,errors={},{},{},{},{}
local change
local function ready() return loaded end
local function denied(_,key) error('Unexpected host access: '..key,2) end
dfhack=setmetatable({printerr=function(s) errors[#errors+1]=s end},{__index=denied})
df=setmetatable({},{__index=denied})
local prefix='internal/anvilweave/'
local citizens={{id=42,identity=101},{id=68,identity=102}}
modules[prefix..'host-units']={
    figure_id=function(u) return u.identity end,
    birth_year=function() return 3 end,
    birth_time=function() return 20 end,
    current_job=function() return nil end,
}
modules[prefix..'host-time']={
    tick=function() return tick end,
    after=function(n,unit,fn)
        assert(n==5 and unit=='ticks')
        local token={}
        handles[token]=fn
        return token
    end,
    cancel=function(token) handles[token]=nil end,
}
modules[prefix..'host-site']={
    loaded=ready,
    read=function(key) return records[key] end,
    write=function(key,value) records[key]=value end,
    delete=function(key) records[key]=nil end,
}
modules[prefix..'host-events']={
    on_state=function(tag,fn) assert(tag=='anvilweave');change=fn end,
    subscribe=function(key,tag,fn)
        assert(tag=='anvilweave' and key=='unit.death' and not listeners[key])
        listeners[key]=fn
        return function() listeners[key]=nil end
    end,
}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        if key==prefix..'hosts' then
            env.info=function() return {platform='windows',df='53.17',df_raw='53.17',dfhack='53.17-r2'} end
            env.in_fortress=ready
            env.unit_name=function(u) return 'Resident '..u.identity end
            env.unit_position=function() return 11,12,13 end
            env.is_alive,env.is_active=ready,ready
            env.instance_stamp=function(u) return u.identity end
            env.release=function() return '53.17-r2' end
            env.plugin_inventory=function() return {sample={state='loaded',flag='enabled'}} end
            env.citizens=function() return citizens end
            env.find_unit=function(id) for _,u in ipairs(citizens) do if u.id==id then return u end end end
            env.dimensions=function() return 80,96,12 end
        elseif key==prefix..'components' then
            env.status=function() return 'absent' end
        end
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local function pulse()
    local env={dfhack_flags={module=true},pcall=pcall,type=type,reqscript=function(name)
        assert(name=='anvilweave')
        return aw
    end}
    assert(loadfile('tests/fixtures/fortress-pulse-1.30.0.lua','t',env))()
end
pulse()
assert(not aw.isFortressLoaded() and aw.check('fortress_pulse'))
assert(aw.pluginStatus('sample').ok and not aw.pluginStatus('absent').ok)
loaded=true
change('map_loaded')
assert(aw.lifecycle('fortress_pulse').mods[1].status=='running')
local m=aw.mod('alternate_host')
assert(aw.mapSize().z==12 and m:unit(42)==citizens[1] and not m:unit(99))
local ref=assert(m:objectRef('unit',42))
local resident=assert(m:resolveRef(ref))
assert(resident.pos.y==12 and resident.name=='Resident 101')
citizens[1]={id=42,identity=201}
local stale,why=m:resolveRef(ref)
assert(not stale and why=='replaced')
local ids=m:cachedCitizenIds()
assert(#ids==2 and #m:citizens()==2)
citizens[3]={id=101}
tick=tick+1
change('map.paused')
assert(#m:cachedCitizenIds()==3)
m:set('saved',{amount=21})
local value=m:get('saved')
value.amount=0
assert(m:get('saved').amount==21)
local seen={}
m:on('unit.death','one',function(id) seen[#seen+1]=id end)
m:on('unit.death','two',function(id) seen[#seen+1]=id end)
listeners['unit.death'](68)
assert(#seen==2 and seen[2]==68)
local calls=0
m:every('poll',5,'ticks',function() calls=calls+1 end)
local token,cb=next(handles)
handles[token]=nil
cb()
assert(calls==1 and next(handles))
local _,late=next(handles)
loaded=false
change('map_unloaded')
assert(not next(handles) and not next(listeners))
loaded=true
change('map_loaded')
late()
assert(calls==1 and not next(handles) and not pcall(m.get,m,'saved'))
m=aw.mod('alternate_host')
assert(m:get('saved').amount==21)
m:delete('saved')
assert(m:get('saved')==nil)
loaded=false
change('world_unloaded')
assert(not next(handles) and not next(listeners) and #errors==0,errors[1])
print('PASS alternate host, frozen client, state changes, timers, plugin states, storage and event sharing')
