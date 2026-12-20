-- The in-game reader must agree with sdk/Compare-Conflicts.ps1. Load it
-- without the game, filesystem, process, network or mod registration APIs.
local c={table=table,math=math,type=type,error=error,pairs=pairs,ipairs=ipairs,tonumber=tonumber}
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/conflict-compare.lua','t',c))()
local packages={'P\tAlpha\t0\t1\t0','P\talpha\t2\t0\t?','P\tB\t2147483647\t1\t2'}
local function snapshot(p,f)
    local h='AWCS1\t20241231T235958Z\t1.58.1\t53.13\t53.13-r1\tworld\t0\tobserved\t'..#p..'\t'..#f
    local lines={h}
    for _,rows in ipairs{p,f} do for _,row in ipairs(rows) do lines[#lines+1]=row end end
    return table.concat(lines,'\n')..'\n'
end
local function replace(text,from,to)
    local a,b=text:find(from,1,true)
    assert(a,from)
    return text:sub(1,a-1)..to..text:sub(b+1)
end
local function compare(a,b)
    local r,rev=c.compare(a,b),c.compare(b,a)
    assert(r.format=='aw-conflict-compare/1' and r.partial==(next(r.reasons)~=nil))
    local before,after=0,0
    local counts={added=0,disappeared=0,persistent=0,changed=0,uncertain=0}
    for _,row in ipairs(r.items) do
        if row.before then before=before+1 end
        if row.after then after=after+1 end
        counts[row.status]=counts[row.status]+1
    end
    assert(r.before.findings==before and r.after.findings==after)
    local reverse={added='disappeared',disappeared='added'}
    for k,v in pairs(counts) do assert(r.counts[k]==v and rev.counts[reverse[k] or k]==v) end
    return r
end

local shared='F\taw\tversion\tblocked\tcheck\tAlpha\towner\tprovider\t>=1.0.0\t?'
local variant=replace(shared,'blocked','potential')
local shadow='F\tlive\tentry_shadowed\tobserved\tinspect\tAlpha,B\t?\tdemo\tactive > installed\t?'
local key='F\tlive\thotkey_overlap\tpotential\tcheck\talpha,B\t?\tCtrl-X\tfoo | bar\t*'
local a=snapshot(packages,{shared,shared,variant,shadow})
local b=snapshot({packages[3],packages[1],packages[2]},{
    replace(variant,'check','recheck'),shared,replace(shadow,'Alpha,B','B,Alpha'),shared,key})
b=replace(replace(b,'20241231','20240229'),'1.58.1','1.60.0'):gsub('\n','\r\n')
local r=compare(a,b)
assert(not r.partial and #r.packageChanges==0 and r.counts.added==2 and r.counts.disappeared==1)
assert(r.counts.changed==1 and r.counts.persistent==2 and r.counts.uncertain==0)
assert(r.items[1].status=='persistent' and r.items[2].status=='persistent')
assert(r.items[3].before.action=='check' and r.items[3].after.action=='recheck')
assert(r.after.utc=='20240229T235958Z' and r.after.aw=='1.60.0' and r.before.packages==3)
assert(r.items[4].packages[1]=='Alpha' and r.items[5].packages[1]=='B')

-- The supplied argument order controls the comparison. A missing shortcut
-- inventory doesn't downgrade observations of unrelated dependency errors.
local left=snapshot(packages,{shared,key})
for _,status in ipairs{'partial','unavailable'} do
    r=compare(left,replace(snapshot(packages,{shared}),'observed',status))
    assert(r.partial and r.counts.persistent==1 and r.counts.uncertain==1)
    assert(r.items[2].code=='hotkey_overlap' and r.items[2].reasons[1]=='shortcuts_incomplete')
end
r=compare(a,replace(replace(b,'world\t0','title\t1'),'1.60.0','?'))
assert(r.partial and r.counts.uncertain==6)
assert(table.concat(r.reasons,',')=='snapshot_partial,scope_changed,host_unknown,finding_incomplete')
local literal='$(throw "literal")'
r=compare(left,replace(replace(left,'foo | bar',literal),'*','dwarfmode'))
assert(r.counts.added==1 and r.counts.disappeared==1 and r.items[2].detail==literal)

-- Package-only changes remain visible. Unknown builds, repetitions and
-- activations only invalidate observations tied to the affected packages.
r=compare(snapshot(packages,{}),snapshot({packages[1],'P\talpha\t3\t0\t?','P\tC\t1\t0\t?'},{}))
assert(not r.partial and #r.items==0 and #r.packageChanges==3)
for i,id in ipairs{'B','C','alpha'} do
    assert(r.packageChanges[i].id==id and r.packageChanges[i].status==({'removed','added','changed'})[i])
end
assert(r.packageChanges[3].before[1].disk==2 and r.packageChanges[3].after[1].disk==3)
for reason,row in pairs{disk_changed='P\tAlpha\t1\t1\t0',world_changed='P\tAlpha\t0\t1\t1',
    active_changed='P\tAlpha\t0\t0\t?',build_unknown='P\tAlpha\t0\t1\t?'} do
    r=compare(left,replace(left,packages[1],row))
    assert(r.counts.persistent==1 and r.items[1].status=='uncertain' and r.items[1].reasons[1]==reason)
end
r=compare(left,snapshot({packages[1],packages[2],packages[3],packages[1]},{key}))
assert(r.counts.persistent==1 and r.packageChanges[1].status=='uncertain')
assert(#r.packageChanges[1].after==2 and r.items[1].reasons[1]=='duplicate_id')
r=compare(left,snapshot({packages[2],packages[3]},{key}))
assert(r.items[1].reasons[1]=='package_removed' and r.counts.disappeared==0)
r=compare(left,snapshot(packages,{replace(shared,'Alpha','?'),replace(key,'potential','unknown')}))
assert(r.counts.uncertain==2 and r.counts.added==0 and r.items[1].reasons[1]=='unmapped')
assert(r.items[3].reasons[1]=='classification_unknown')

local unresolved='F\tlive\tentry_shadowed\tunknown\tcheck_source\tAlpha\t?\tdemo\tactive\t?'
local other=replace(shadow,'Alpha,B','alpha,B')
local entries=snapshot(packages,{shadow,other,replace(shadow,'demo','press'),replace(shadow,'active','installed')})
for _,code in ipairs{'entry_shadowed','entry_unresolved','resolution_changed','scope_override'} do
    r=compare(entries,snapshot(packages,{replace(unresolved,'entry_shadowed',code),other}))
    assert(r.counts.uncertain==2 and r.counts.disappeared==2 and r.counts.persistent==1)
    local old=0
    for _,item in ipairs(r.items) do
        if item.before and item.status=='uncertain' then
            old=old+1
            assert(item.reasons[1]=='entry_unresolved' and item.packages[1]=='Alpha'
                and item.detail=='active > installed' and item.subject=='demo')
        end
    end
    assert(old==1)
end
r=compare(entries,snapshot(packages,{shadow,unresolved}))
assert(r.counts.uncertain==1 and r.counts.persistent==1 and r.counts.disappeared==3)

local empty=snapshot({},{})
r=compare(empty,empty)
assert(not r.partial and #r.items==0 and #r.packageChanges==0)
local p,f,owners={},{},{}
for i=1,1024 do p[i]='P\tp'..i..'\t1\t0\t?' end
for i=1,64 do owners[i]='p'..i end
local max=replace(replace(shared,'Alpha','p1,p2'),'owner',table.concat(owners,','))
for i=1,384 do f[i]=max end
local full=snapshot(p,f)
r=compare(empty,full)
assert(r.counts.uncertain==384 and #r.packageChanges==1024 and #r.items[1].owners==64)
assert(table.concat(r.items[1].reasons)== 'package_added')
assert(compare(full,full).counts.persistent==384)
local function reject(text)
    local ok,msg=pcall(c.parse,text)
    assert(not ok and msg=='Invalid AWCS1 snapshot',tostring(msg))
end
reject(nil)
for _,bad in ipairs{false,'','\n',string.rep('X',524289),'\239\187\191'..a,a:sub(1,-2),a..'\n',
    replace(a,'\n','\r\n'),replace(a,'\n','\r'),replace(a,'\n','\0\n'),replace(a,'provider','caf\195\169'),
    replace(a,'AWCS1','AWCR1'),replace(a,'20241231','19000229'),replace(a,'20241231','00000101'),
    replace(a,'235958','240000'),replace(a,'235958','236000'),replace(a,'235958','235960'),
    replace(a,'1.58.1',string.rep('x',65)),replace(a,'53.13','53/13'),replace(a,'world','other'),
    replace(a,'world\t0','world\t2'),replace(a,'observed','off'),replace(a,'3\t4\n','3\t3\n'),
    replace(full,'1024\t384','1025\t384'),replace(full,'1024\t384','1024\t385'),
    replace(a,'2147483647','2147483648'),replace(a,'2147483647','00000000000'),
    replace(a,'0\t?\n','0\t3\n'),replace(a,'Alpha,B','Alpha,Alpha'),replace(a,'Alpha,B','Alpha,x'),
    replace(a,'owner',table.concat(owners,',')..',x'),replace(a,'owner','one,,two'),
    replace(a,'owner',string.rep('x',129)),replace(a,'owner',''),replace(a,'owner','owner\tother'),
    replace(a,'live','offline'),replace(a,'version','v-1'),replace(a,'blocked','invalid'),
    replace(a,'check',string.rep('x',49)),replace(a,'provider',string.rep('x',256))} do reject(bad) end
assert(not pcall(c.compare,empty,'bad'))
print('PASS AWCS1 Lua comparison, scope, package changes, duplicate rows, attribution and strict limits')
