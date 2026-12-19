-- Real registry, discovery, advice and AWCS1 encoder with an in-memory host.
local modules,bindings,unexpected={}, {},0
local function deny() unexpected=unexpected+1;error('unexpected I/O or dispatch') end
local function off() return false end
dfhack={onStateChange={},isMapLoaded=off,isSiteLoaded=off,world={isFortressMode=off},
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() return '53.18-r1' end,
    hotkey={listAllKeybinds=function() return bindings end,addKeybind=deny,removeKeybind=deny},
    printerr=error,run_command=deny,getDFPath=deny,persistent={saveSiteData=deny}}
function reqscript(name)
    if name~='anvilweave' and not name:match('^internal/anvilweave/[%w_-]+$') then return deny() end
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true},io={open=deny},dofile=deny},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local host=reqscript('internal/anvilweave/host-discovery')
local writer=reqscript('internal/anvilweave/host-conflict-export')
local center=reqscript('internal/anvilweave/conflict-center')
local function pkg(id,command)
    return {id=id,numeric_version=4,active=false,roots={'/private/'..id..'/scripts_modinstalled'},
        entries=command and {{name=command,scope='installed',selected=true}} or {}}
end
local a,b=pkg('alpha','mill'),pkg('beta','press')
local rows={b,a}
host.snapshot=function() return {available=true,world=true,packages=rows} end
host.fingerprint=deny
reqscript('internal/anvilweave/host-review').read=function() return nil,'absent','not_found' end
writer.timestamp=function() return '20261219T120300Z' end
writer.write=function(_,text) return text end
local function export()
    local text=center.export(aw.VERSION)
    assert(text:find('\tworld\t0\tobserved\t',1,true) and not text:find('private',1,true),text)
    return text
end

-- The human-readable slash is not a path. Keep the original UI text and
-- encode the two numeric builds in the snapshot without loosening its filter.
b.active,b.active_numeric_version=true,3
local r=aw.conflicts()
assert(#r.issues==1 and r.issues[1].subject=='world #3 / disk #4')
local drift=export()
assert(drift:find('F\tlive\tactive_version_mismatch\tobserved\tcompare_builds\tbeta\t?\tworld #3 vs disk #4\t',1,true),drift)
b.active_numeric_version=4

-- Either common focus is valid. Reversing host enumeration must not replace
-- an unchanged observation with a disappearance and an addition.
local function binding(name,focus)
    return {spec='Ctrl-P'..(focus and '@'..focus or ''),command=name..' --private'}
end
local function stable(list,allowed)
    local reversed={}
    for i=#list,1,-1 do reversed[#reversed+1]=list[i] end
    bindings=list
    local before=export()
    local function focus()
        local result=aw.conflicts()
        assert(#result.issues==1 and result.issues[1].code=='hotkey_overlap')
        local f=result.issues[1]
        assert(f.classification=='potential' and allowed[f.context])
        assert(before:find('\talpha,beta\t?\tCtrl-P\tmill / press\t'..f.context..'\n',1,true))
        return f.context
    end
    local initial=focus()
    bindings=reversed
    assert(focus()==initial and export()==before,'binding enumeration changed the overlap')
end
stable({binding('press','dwarfmode|title'),binding('mill','title|dwarfmode')},
    {title=true,dwarfmode=true})
stable({binding('press','dwarfmode'),binding('mill','dwarfmode/Default'),
    binding('press','title'),binding('mill','title')},{title=true,['dwarfmode/default']=true})
stable({binding('mill'),binding('press','dwarfmode/Default')},{['dwarfmode/default']=true})
stable({binding('mill'),binding('press')},{['*']=true})
bindings={binding('mill','dwarfmode/Default'),binding('press','dwarfmode/Defaults'),
    binding('mill','dwarfmode/Default')}
assert(#aw.conflicts().issues==0 and not export():find('hotkey_overlap',1,true))
bindings={}

-- An unrelated package has the same ID as the AW provider. Only the real
-- declaration root may attach a provider build to the consumer's finding.
rows[3]=pkg('provider')
local function register(row,id,spec)
    assert(load('aw.register(id,spec)','@'..row.roots[1]..'/'..id..'.lua','t',
        {aw=aw,id=id,spec=spec}))()
end
register(b,'provider',{version='2.0.0'})
register(b,'extra',{version='2.0.0'})
register(b,'held',{version='1.0.0',unavailable='private reason'})
register(b,'sleeping',{version='1.0.0',unavailable='private reason'})
register(a,'client',{version='1.0.0',requires={provider='^1.0.0',held='*'},
    optional={extra='^1.0.0',sleeping='*'}})
local targets={version='provider',optional_version='extra',blocked='held',optional_blocked='sleeping'}
local text=export()
local seen=0
for _,f in ipairs(aw.conflicts().issues) do
    if f.source=='aw' and targets[f.code] then
        assert(table.concat(f.packages,',')=='alpha,beta',f.code)
        assert(table.concat(f.owners,',')=='client' and f.subject==targets[f.code])
        assert(text:find('F\taw\t'..f.code..'\t'..f.classification..'\t'..f.action..
            '\talpha,beta\tclient\t'..f.subject..'\t',1,true),f.code)
        seen=seen+1
    end
end
assert(seen==4 and unexpected==0)
print('PASS AWCS1 live build drift, stable focus witnesses and dependency provider attribution')
