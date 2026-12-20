-- Exercise the real AW command dispatcher, inventory and writer. All paths,
-- callbacks and writes are private test doubles. No game directory is used.
local modules,files,scans,opens,closed,forbidden={}, {},0,0,0,0
local function deny() forbidden=forbidden+1;error('unexpected access') end
local function off() return false end
local root='mod/anvilweave/scripts_modinstalled/'
local dir='/private/fixture'
local utc='20261219T120300Z'
local base=dir..'/anvilweave-review-20261219-120300'
local bindings={{spec='Ctrl-P@dwarfmode',command='press --private'},
    {spec='Ctrl-P@dwarfmode/Default',command='mill C:/private/args'}}
dfhack={onStateChange={},world={isFortressMode=off},isMapLoaded=off,isSiteLoaded=off,
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() return '53.18-r1' end,
    filesystem={exists=function(path) return files[path]~=nil end},
    getDFPath=function() return dir end,printerr=error,run_command=deny,
    hotkey={listAllKeybinds=function() return bindings end},persistent={saveSiteData=deny}}
local failure,staged,removes=nil,{},0
local function open(path,mode)
    assert(mode=='wb' and not files[path] and path:sub(1,#base)==base and path:sub(-8)=='.tsv.tmp')
    opens=opens+1
    if failure=='open' then return nil end
    if failure=='open_error' then files[path]='other';error('open failed') end
    staged[path],files[path]=true,''
    return {write=function(self,data)
        files[path]='partial'
        if failure=='write' then error('failed') end
        if failure=='short' then return nil end
        files[path]=data
        return self
    end,flush=function() return failure~='flush' end,close=function()
        closed=closed+1
        if failure=='race' then files[path:sub(1,-5)]='other' end
        if failure=='close_error' then error('close failed') end
        return failure~='close'
    end}
end
local function remove(path)
    if not staged[path] then return deny() end
    removes=removes+1
    staged[path],files[path]=nil,nil
    return true
end
local function rename(tmp,path)
    if not staged[tmp] or files[path] or path..'.tmp'~=tmp then return deny() end
    if failure=='rename' then return nil end
    files[path],files[tmp],staged[tmp]=files[tmp],nil,nil
    return true
end
function reqscript(name)
    if name~='anvilweave' and not name:match('^internal/anvilweave/') then return deny() end
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        if name=='internal/anvilweave/host-conflict-export' then
            env.io={open=open}
            env.os={date=function(s) assert(s=='!%Y%m%dT%H%M%SZ');return utc end,
                rename=rename,remove=remove}
        end
        assert(loadfile(root..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local host=reqscript('internal/anvilweave/host-discovery')
reqscript('internal/anvilweave/host-review').read=deny
local function pkg(id,n,command)
    return {id=id,numeric_version=n,active=false,roots={dir..'/'..id..'/scripts_modinstalled'},
        entries={{name=command,scope='installed',selected=true}}}
end
local a,b=pkg('alpha',0,'mill'),pkg('beta',9,'press')
b.active,b.active_numeric_version=true,9
b.entries[2]={name='press',scope='active',selected=false}
local rows={b,a}
host.snapshot=function() scans=scans+1;return {available=true,world=true,packages=rows} end
host.fingerprint=deny
assert(load("aw.register('client',{version='1.0.0',requires={missing='^1.0.0'}})",
    '@'..a.roots[1]..'/a.lua','t',{aw=aw}))()
local output={}
local command=assert(loadfile(root..'anvilweave.lua','t',setmetatable({
    dfhack_flags={module=false},print=function(s) output[#output+1]=s end,qerror=error},{__index=_G})))
assert(not pcall(command,'review-export','../private') and scans==0 and opens==0)
files[base..'.tsv']='preserve'
command('review-export')
local result=assert(files[base..'-2.tsv'])
assert(output[1]:find('anvilweave-review-20261219-120300-2.tsv',1,true))
assert(scans==1 and opens==1 and closed==1 and forbidden==0 and files[base..'.tsv']=='preserve')
local expected=table.concat({
    'AWCS1\t'..utc..'\t'..aw.VERSION..'\t53.18\t53.18-r1\tworld\t0\tobserved\t2\t3',
    'P\talpha\t0\t0\t?', 'P\tbeta\t9\t1\t9',
    'F\taw\tmissing\tblocked\tinstall_dependency\talpha\tclient\tmissing\t^1.0.0\t?',
    'F\tlive\thotkey_overlap\tpotential\ttest_hotkeys\talpha,beta\t?\tCtrl-P\tmill / press\tdwarfmode/default',
    'F\tlive\tscope_override\tinformational\tcheck_scope\tbeta\t?\tpress\tactive > installed\t?',
},'\n')..'\n'
assert(result==expected,result)
assert(not result:find('private',1,true))
rows={a,b}
bindings={bindings[2],bindings[1]}
command('review-export')
assert(files[base..'-3.tsv']==result and scans==2 and forbidden==0)
local exporter=reqscript('internal/anvilweave/conflict-export')
local function encode(inventory,issues)
    return exporter.encode({issues=issues},{packages=inventory,available=true,shortcuts={status='partial'}},
        utc,aw.VERSION,{df='D:/private'})
end
local f={source='live',code='entry_unresolved',classification='unknown',action='refresh',
    subject='private/path',packages={'alpha'}}
local skip=encode({a,{id='private/path'}},{f})
assert(skip:find('\t?\t?\ttitle\t1\tpartial\t1\t0\n',1,true) and not skip:find('private'))
f.subject='entry'
local many={}
for i=1,1025 do many[i]={id='p'..i} end
assert(encode(many,{}):find('\ttitle\t1\tpartial\t1024\t0\n',1,true))
local issues={}
for i=1,385 do issues[i]=f end
assert(encode({a},issues):find('\ttitle\t1\tpartial\t1\t384\n',1,true))
local large={}
for i=1,64 do large[i]=string.rep('x',120)..i end
f.owners=large
local bounded=encode({a},issues)
assert(#bounded<=524288 and bounded:find('\ttitle\t1\tpartial\t1\t',1,true))
local inventory={packages={a,b},available=true,shortcuts={status='observed'}}
local limited=exporter.prepare({issues=issues},inventory,aw.VERSION)
assert(limited.partial and limited.packages==2 and limited.findings>0 and limited.findings<384)
f.owners=nil
local report={issues={f,{source='offline',subject='private/path'}}}
local preview=exporter.prepare(report,inventory,aw.VERSION)
assert(preview.packages==2 and preview.findings==1 and not preview.partial and preview.shortcuts=='observed')
inventory.shortcuts.status='unavailable'
local partial=exporter.prepare(report,inventory,aw.VERSION)
assert(partial.partial and partial.shortcuts=='unavailable')
local payload=exporter.encode(report,inventory,utc,aw.VERSION,{df='53.18',dfhack='53.18-r1'})
assert(payload:find('\ttitle\t0\tunavailable\t2\t1\n',1,true))
-- Changing the live report, inventory and clock cannot change confirmed bytes.
f.subject='private/path'
inventory.packages={a}
local sanitized=exporter.prepare(report,inventory,aw.VERSION)
assert(sanitized.partial and sanitized.findings==0 and sanitized.packages==1)
assert(opens==2 and closed==2 and scans==2 and not next(staged))
local before=utc
utc='20261219T121500Z'
local stale=base..'-4.tsv.tmp'
files[stale]='older temporary file'
assert(partial.save()=='anvilweave-review-20261219-120300-5.tsv')
assert(files[base..'-5.tsv']==payload and files[stale]=='older temporary file')
assert(not pcall(partial.save) and opens==3 and closed==3)
utc=before
local nextfile=base..'-6.tsv'
for _,why in ipairs{'open','write','short','flush','close','close_error','rename'} do
    failure=why
    assert(not pcall(command,'review-export'))
    assert(not files[nextfile] and not files[nextfile..'.tmp'] and not next(staged))
end
assert(opens==10 and closed==9 and removes==6 and forbidden==0)
failure='race'
assert(not pcall(preview.save) and files[nextfile]=='other' and not next(staged))
assert(not pcall(preview.save) and opens==11 and closed==10 and removes==7)
failure='open_error'
assert(not pcall(command,'review-export') and files[base..'-7.tsv.tmp']=='other')
assert(removes==7 and forbidden==0 and files[base..'.tsv']=='preserve')
failure=nil
for i=2,100 do files[base..'-'..i..'.tsv']='preserve' end
assert(not pcall(command,'review-export') and opens==12)
print('PASS AWCS1 single-use preview, exact bytes and counts, cleanup and collision guards')
print('PASS AWCS1 explicit CLI, no SDK read, stable keys, scoped override, privacy, bounds and failures')
