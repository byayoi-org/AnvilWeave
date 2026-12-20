-- Isolate the two UI renderers from inventory and I/O. Classification is
-- covered in conflict-advice.lua and the real data flow in conflict-center.lua.
local dir='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
local function module(name)
    local env=setmetatable({reqscript=function() return {} end,COLOR_LIGHTCYAN=11},
        {__index=_G})
    assert(loadfile(dir..name..'.lua','t',env))()
    return env
end
local center=module('conflict-center')
local hints=module('conflict-advice').messages()
local issues={}
local function add(source,code,class,action,subject)
    local f={source=source,code=code,classification=class,action=action,
        advice=assert(hints[action]),subject=subject,packages={'alpha','beta'},
        severity=class=='blocked' and 'blocked' or 'warning'}
    issues[#issues+1]=f
    return f
end
for _,target in ipairs{'mill','press'} do
    local missing=add('aw','missing','blocked','install_dependency',target)
    missing.owners,missing.range={'tools'},'^1.0.0'
end
add('live','entry_shadowed','observed','check_script_order','echo')
add('live','entry_shadowed','unknown','refresh','preview')
local raw=add('offline','raw_duplicate','potential','compare_raw','CREATURE:CREATURE:DWARF')
raw.context,raw.match='different','matched'
raw.builds={{ref=1,id='alpha',sample=2,current=2}}
raw.locations={{ref=1,path='objects/test.txt',line=42}}
local report={issues=issues,registered=1,counts={aw=2,live=2,offline=1},
    offline={utc='20261220T120000Z',status='loaded',packages=2},
    inventory={available=true,packages=2,shortcuts='observed'}}
center.snapshot=function() return report end

local function check(item,verdict,alias)
    local lines={}
    center.draw(item,function(key,value,pen)
        lines[#lines+1]=key..(value and '   '..value or '')
        if #lines==2 then assert(key==item.issue.advice and pen==11) end
    end)
    assert(lines[1]==verdict and lines[3]:find(item.sub,1,true)==1)
    assert(table.concat(lines,'\n')==item.detail)
    assert(item.search:find(alias,1,true))
    local start,last=item.detail:find(item.issue.advice,1,true)
    assert(start and not item.detail:find(item.issue.advice,last+1,true))
end
local rows=center.content()
check(rows[1],'Blocked by AW','queshaoqianzhi')
check(rows[2],'Blocked by AW','shouzu')
assert(rows[1].title~=rows[2].title and rows[1].owner=='tools' and rows[2].owner=='tools')
assert(rows[1].detail:find('Required   ^1.0.0',1,true) and rows[1].action=='Diagnose')
check(rows[3],'Observed in game','yiguance')
assert(rows[3].detail:find('Resolved by   beta',1,true) and rows[3].action=='Locate')
check(rows[4],'Insufficient evidence','zhengjubuzu')
assert(rows[4].sub=='Command source unclear' and not rows[4].detail:find('Resolved by',1,true))
check(rows[5],'Needs verification','daiyanzheng')
assert(not rows[5].owner and not rows[5].action)
local warning='Offline evidence cannot prove a live conflict.'
assert(rows[5].detail:find(warning,1,true)<rows[5].detail:find('objects/test.txt:42',1,true))
local cli=center.format(report)
assert(cli:find('AW declarations\nBlocked by AW\nMissing dependency   mill',1,true))
assert(cli:find('Current inventory\nInsufficient evidence\nCommand shadowed   preview',1,true))
assert(cli:find('objects/test.txt:42\n'..warning,1,true))
raw.match,raw.classification,raw.action,raw.advice='mismatch','unknown','rescan',hints.rescan
local stale=center.content(nil,'offline')[1]
check(stale,'Insufficient evidence','lixian')
assert(stale.detail:find('Different build',1,true) and not stale.action and not stale.owner)
-- Inserting a different AW finding shifts the absolute ordinal of all
-- SDK rows. Preserve the same subject, even with a duplicate in the list.
local function sdk_copy(target)
    local row={}
    for k,v in pairs(raw) do row[k]=v end
    row.subject='CREATURE:CREATURE:'..target
    return row
end
table.insert(issues,5,sdk_copy('ANT'))
table.insert(issues,sdk_copy('ZEBRA'))
local filtered=center.content(nil,'offline')
assert(filtered[2].id==stale.id and filtered[1].id~=stale.id and filtered[3].id~=stale.id)
table.insert(issues,1,issues[1])
table.insert(issues,sdk_copy('DWARF'))
local rescanned=center.content(nil,'offline')
assert(rescanned[2].id==stale.id and rescanned[4].id~=stale.id)
print('PASS stable conflict selection across other sources, filters and duplicate subjects')
print('PASS conflict verdict and next step, distinct targets, evidence limits, pinyin search and CLI order')
