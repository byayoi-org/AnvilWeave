-- Synthetic evidence only. The module has no access to AW, DFHack or files.
local env=setmetatable({pairs=pairs,ipairs=ipairs,type=type,math=math},{
    __index=function(_,key) error('unexpected dependency '..key) end,
})
local file='mod/anvilweave/scripts_modinstalled/internal/anvilweave/conflict-advice.lua'
assert(loadfile(file,'t',env))()
local messages,seen=env.messages(),{}
local changed=env.messages()
changed.refresh='changed'
assert(env.messages().refresh==messages.refresh and messages.refresh~='changed')

local function copy(v)
    if type(v)~='table' then return v end
    local out={}
    for k,x in pairs(v) do out[k]=copy(x) end
    return out
end
local function same(a,b)
    if type(a)~='table' then assert(a==b);return end
    for k,v in pairs(a) do same(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local loser={id='Forge',scope='installed',name='Echo',selected=false}
local winner={id='forge',scope='installed',name='echo',selected=true}
local override={id='Forge',scope='installed',name='local',selected=false}
local active={id='Forge',scope='active',name='local',selected=true}
local first={id='Forge',active=true,mounted=true,numeric_version=3,active_numeric_version=2}
local second={id='forge',active=false,mounted=true,numeric_version=4}
local group={cross_package=true,resolution='selected',winner=winner,candidates={winner,loser}}
local own={cross_package=false,resolution='selected',winner=active,candidates={override,active}}
local inv={available=true,world=true,partial=false,packages={first,second},collisions={group,own},
    shortcuts={status='observed'}}

local function expect(issue,class,action)
    local a,b=copy(issue),copy(inv)
    local kind,key,advice=env.assess(issue,inv)
    assert(kind==class and key==action,issue.code..' expected '..class..'/'..action..' got '..kind..'/'..key)
    assert(messages[key] and advice==messages[key])
    seen[key]=true
    same(issue,a)
    same(inv,b)
end

-- Registry decisions stand independently of host inventory coverage.
inv.available=false
local aw={source='aw',severity='blocked',owners={'client'},packages={}}
for code,key in pairs{
    missing='install_dependency',version='check_range',cycle='check_cycle',
    exclusive='test_separately',conflict='test_separately',duplicate_id='check_source',
    host_version='check_host',host_unknown='check_host',invalid_declaration='diagnose_aw',
    unavailable='diagnose_aw',blocked='diagnose_aw',
} do
    aw.code=code
    expect(aw,'blocked',key)
end
aw.severity='warning'
expect(aw,'unknown','diagnose_aw')
for _,code in ipairs{'optional_version','optional_blocked'} do
    aw.code=code
    expect(aw,'potential','check_optional')
end

-- A real case-folded command can resolve to a package with a different case.
local entry={source='live',code='entry_shadowed',severity='warning',entry='Echo',scope='installed',
    peer_scope='installed',packages={'Forge','forge'}}
expect(entry,'unknown','refresh')
inv.available=true
expect(entry,'observed','check_script_order')
inv.partial=true
expect(entry,'unknown','refresh')
inv.partial=false
for _,row in ipairs{first,second} do
    row.duplicate=true
    expect(entry,'unknown','check_source')
    row.duplicate=nil
end
inv.packages[3]={id='forge'}
expect(entry,'unknown','check_source')
inv.packages[3]=nil
entry.packages[2]='Forge'
expect(entry,'unknown','check_source')
entry.packages[2]=nil
expect(entry,'unknown','check_source')
entry.packages[2]='forge'
group.winner=nil
expect(entry,'unknown','refresh')
group.winner=winner
for _,status in ipairs{'unattributed','unknown','inconsistent'} do
    group.resolution=status
    expect(entry,'unknown','refresh')
end
group.resolution='selected'
entry.peer_scope='active'
expect(entry,'unknown','refresh')
entry.peer_scope='installed'
entry.entry='local'
expect(entry,'unknown','refresh')
entry.entry='Echo'
loser.selected=nil
expect(entry,'unknown','refresh')
loser.selected=false
expect(entry,'observed','check_script_order')

local scope={source='live',code='scope_override',packages={'Forge'},entry='local',
    scope='installed',peer_scope='active'}
expect(scope,'informational','check_scope')
own.winner=nil
expect(scope,'unknown','refresh')
own.winner=active
scope.peer_scope='installed'
expect(scope,'unknown','refresh')
scope.peer_scope='active'
-- Another package may also have lost this command in the same lookup.
own.cross_package=true
own.candidates[3]={id='forge',scope='installed',name='local',selected=false}
expect(scope,'informational','check_scope')
local mismatch={source='live',code='active_version_mismatch',packages={'Forge'}}
expect(mismatch,'observed','compare_builds')
for _,v in ipairs{3,-1,2147483648,'2',false} do
    first.active_numeric_version=v
    expect(mismatch,'unknown','compare_builds')
end
first.active_numeric_version=2
first.active=false
expect(mismatch,'unknown','compare_builds')
first.active=true
inv.world=false
expect(mismatch,'unknown','compare_builds')
inv.world=true
first.active_numeric_version=3
local keys={source='live',code='hotkey_overlap',packages={'Forge','forge'},context='dwarfmode'}
expect(keys,'potential','test_hotkeys')
inv.shortcuts.status='partial'
expect(keys,'unknown','refresh')
inv.shortcuts.status='observed'
for code,key in pairs{duplicate_id='check_source',different_origin='check_source',
    missing_provider='check_provider',entry_unresolved='refresh',resolution_changed='refresh',future='refresh'} do
    expect({source='live',code=code,packages={'Forge'},severity='blocked'},'unknown',key)
end

-- Even a matching static sample with a misleading severity is never a live
-- observation. A stale or ambiguous sample cannot establish a conflict.
local sample={source='offline',severity='blocked',packages={'Forge','forge'},match='matched'}
for code,key in pairs{keybinding_overlap='compare_hotkeys',state_callback_collision='check_callbacks',
        raw_duplicate='compare_raw'} do
    sample.code=code
    sample.context=code=='raw_duplicate' and 'different' or '-'
    expect(sample,'potential',key)
    for _,match in ipairs{'unknown','mismatch','ambiguous','missing'} do
        sample.match=match
        expect(sample,'unknown','rescan')
    end
    sample.match='matched'
end
sample.code='raw_duplicate'
sample.context='unknown'
expect(sample,'unknown','compare_raw')
sample.context='same'
expect(sample,'informational','check_shared_raw')
inv.partial=true
expect(sample,'unknown','refresh')
inv.partial=false
second.duplicate=true
expect(sample,'unknown','rescan')
second.duplicate=false
local ids=sample.packages
sample.packages={}
expect(sample,'unknown','rescan')
sample.packages=ids
sample.code='entry_shadowed'
expect(sample,'unknown','rescan')
for key,text in pairs(messages) do
    assert(seen[key],key)
    assert(key:match('^[a-z]+[a-z_]*$') and #text>0 and #text<80 and not text:find('[^ -~]'))
end
print('PASS conflict advice: registry blocks, explicit winners, partial inventory, build evidence and SDK limits')
