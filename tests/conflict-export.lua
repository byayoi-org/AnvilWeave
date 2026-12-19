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
local failure
local function open(path,mode)
    assert(mode=='wb' and not files[path] and path:sub(1,#base)==base)
    opens=opens+1
    if failure=='open' then return nil end
    return {write=function(self,data)
        if failure=='write' then error('failed') end
        files[path]=data
        return self
    end,close=function() closed=closed+1;return failure~='close' end}
end
function reqscript(name)
    if name~='anvilweave' and not name:match('^internal/anvilweave/') then return deny() end
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        if name=='internal/anvilweave/host-conflict-export' then
            env.io={open=open}
            env.os={date=function(s) assert(s=='!%Y%m%dT%H%M%SZ');return utc end}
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
for _,why in ipairs{'open','write','close'} do
    failure=why
    assert(not pcall(command,'review-export'))
end
assert(opens==5 and closed==4 and forbidden==0)
for i=2,100 do files[base..'-'..i..'.tsv']='preserve' end
assert(not pcall(command,'review-export') and opens==5)
print('PASS AWCS1 explicit CLI, no SDK read, stable keys, scoped override, privacy, bounds and failures')
