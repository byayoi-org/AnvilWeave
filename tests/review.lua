-- Drive the actual host reader and AWCR1 parser against a fake read-only
-- handle. No real game directory, SDK export, Lua client or save is needed.
local root='C:/private/game'
local text,fault,opens,reads,closes,forbidden_calls='',nil,0,0,0,0
local function forbidden()
    forbidden_calls=forbidden_calls+1
    error('unexpected external access')
end
local function open(path,mode)
    opens=opens+1
    if path~=root..'/dfhack-config/anvilweave-review.tsv' or mode~='rb' then forbidden() end
    if fault=='open' then error('private path') end
    if fault=='missing' then return nil,'private path',2 end
    if fault=='permission' then return nil,'private path',13 end
    return {
        seek=function(_,where,start)
            if fault=='seek' then return nil end
            if where=='end' then return #text end
            assert(where=='set' and start==0)
            return 0
        end,
        read=function(_,n)
            if n~=131073 then forbidden() end
            reads=reads+1
            if fault=='read' then error('private path') end
            if fault=='short' then return text:sub(1,-2) end
            if fault=='growth' then return text..'\n' end
            if fault=='error' then return nil,'private path' end
            if #text>0 then return text:sub(1,n) end
        end,
        close=function()
            closes=closes+1
            if fault=='close' then error('private path') end
            return fault~='close_result'
        end,
        write=forbidden,
    }
end
local modules={}
local function script(name)
    if name~='internal/anvilweave/host-review' and name~='internal/anvilweave/review' then forbidden() end
    if modules[name] then return modules[name] end
    local env=setmetatable({
        reqscript=function(key) return modules[key] end,
        io={open=open,lines=forbidden,popen=forbidden},load=forbidden,loadfile=forbidden,
        require=forbidden,dofile=forbidden,os={execute=forbidden},
        dfhack={getDFPath=function()
            if fault=='base' then error('private path') end
            return root
        end,run_command=forbidden,run_script=forbidden,script_environment=forbidden},
    },{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
    modules[name]=env
    return env
end
script('internal/anvilweave/host-review')
local review=script('internal/anvilweave/review')
assert(opens==0)

local header='AWCR1\t20240229T154559Z\t0\t2\t3'
local raw='F\traw_duplicate\tCREATURE:CREATURE:DWARF\tdifferent\t1,3\t1:objects/a.txt:1,3:objects/b.txt:1048576'
local state='F\tstate_callback_collision\tshared.state\t-\t1,3\t1:scripts_modinstalled/a.lua:3,3:scripts_modactive/lib/b.lua:8'
local key='F\tkeybinding_overlap\tCtrl-A\tdwarfmode/Default\t1,3\t-'
local good=table.concat({header,'P\t1\tAlpha\t7','P\t3\tbeta\t15',raw,state,key},'\n')
local alpha={id='Alpha',numeric_version=7,mounted=true}
local beta={id='beta',numeric_version=15,active=true,active_numeric_version=15,mounted=false}
local inventory={available=true,partial=false,packages={alpha,beta}}

local function check(bytes,status,why)
    text=bytes
    local r=review.snapshot(inventory,'ignored/path')
    assert(r.status==status and r.reason==why,('expected %s, got %s %s'):format(status,r.status,tostring(r.reason)))
    if status~='loaded' then
        assert(not r.utc and #r.packages==0 and #r.findings==0 and r.partial==(status~='absent'))
    end
    return r
end
fault='base'
check(good,'unavailable','read_failed')
assert(opens==0)
fault='missing'
check(good,'absent','not_found')
for _,err in ipairs{'permission','open','read','seek','growth','short','error','close','close_result'} do
    fault=err
    check(good,'unavailable','read_failed')
end
fault=nil
assert(opens==10 and closes==7)
local before=reads
check(good..('x'):rep(131073),'invalid','too_large')
assert(reads==before and closes==8)
for _,bytes in ipairs{good,good..'\n',(good:gsub('\n','\r\n'))..'\r\n'} do
    local r=check(bytes,'loaded')
    assert(not r.partial and r.utc=='20240229T154559Z' and #r.packages==2 and #r.findings==3)
    assert(r.packages[1].match=='matched' and r.packages[2].match=='matched')
    assert(r.packages[2].ref==3 and r.packages[2].numeric_version==15)
    local f=r.findings[1]
    assert(f.subject=='CREATURE:CREATURE:DWARF' and f.context=='different' and f.refs[2]==3)
    assert(f.locations[2].ref==3 and f.locations[2].path=='objects/b.txt' and f.locations[2].line==1048576)
    assert(r.findings[2].locations[2].path=='scripts_modactive/lib/b.lua')
    assert(r.findings[3].context=='dwarfmode/Default' and #r.findings[3].locations==0)
end
assert(not alpha.match and not beta.ref)
local function matches(first,second,bytes)
    local p=check(bytes or good,'loaded').packages
    assert(p[1].match==first and p[2].match==second,p[1].match..'/'..p[2].match)
end
alpha.id='alpha'
matches('missing','matched')
alpha.id='Alpha'
alpha.mounted=false
beta.active_numeric_version=14
matches('unknown','mismatch')
alpha.numeric_version=6
beta.active_numeric_version=nil
matches('mismatch','unknown')
local partial=good:gsub('Z\t0','Z\t1')
assert(check(partial,'loaded').partial)
beta.active_numeric_version=15
matches('mismatch','unknown',partial)
alpha.numeric_version=7
alpha.mounted=true
matches('unknown','matched',(good:gsub('Alpha\t7','Alpha\t?')))
matches('ambiguous','ambiguous',(good:gsub('beta','Alpha')))
alpha.duplicate=true
inventory.packages[3]={id='beta',mounted=true,numeric_version=14}
matches('ambiguous','ambiguous')
inventory.packages[3]=nil
alpha.duplicate=false
inventory.partial=true
inventory.packages[2]=nil
matches('unknown','unknown')
inventory.partial=false
matches('matched','missing')
inventory.available=false
matches('unknown','unknown')
local out=review.snapshot(nil)
assert(out.packages[1].match=='unknown' and out.packages[2].match=='unknown')
inventory.available=true
inventory.packages[2]=beta

local function invalid(bytes) check(bytes,'invalid','invalid_format') end
for _,s in ipairs{'','\n','\239\187\191'..good,good..'\n\n',good..'\r',good..'\t',good..'\0',
        good..'\127',good..'\255',good..'\n'..state,good:sub(1,-2),good..'\nP\t4\tbad\t1'} do
    invalid(s)
end
local function replace(old,new)
    local a,b=assert(good:find(old,1,true))
    return good:sub(1,a-1)..new..good:sub(b+1)
end
for _,pair in ipairs{
    {'AWCR1','AWCR2'},{'20240229','20230229'},{'20240229','21000229'},{'20240229','20240000'},
    {'154559','240000'},{'154559','006000'},{'154559','000060'},{'Z\t0','Z\t2'},
    {'Z\t0\t2','Z\t0\t65'},{'2\t3\n','2\t129\n'},{'2\t3\n','2\t2\n'},
    {'P\t1','P\t3'},{'P\t3','P\t65'},{'P\t1','P\t0'},{'P\t1','F\t1'},
    {'Alpha','.'},{'Alpha','..'},{'Alpha','a/b'},{'Alpha',''},{'Alpha',('a'):rep(129)},
    {'Alpha\t7','Alpha\t-1'},{'Alpha\t7','Alpha\t2147483648'},{'Alpha\t7','Alpha\t1e2'},
    {'raw_duplicate','fake_code'},{'different','other'},{'CREATURE:CREATURE:DWARF','DWARF'},
    {'shared.state\t-','shared.state\t*'},{'shared.state','x()'},{'Ctrl-A',''},{'Ctrl-A',('x'):rep(201)},
    {'dwarfmode/Default',('x'):rep(201)},{'1,3','3,1'},{'1,3','1,1'},{'1,3','1,2'},{'1,3',''},
    {'1,3','1,,3'},{'1,3','1,3,'},{'1,3','1'},{'objects/a.txt:1','objects/a.txt:0'},
    {'1048576','1048577'},{'1:objects/a.txt','3:objects/../a.txt'},
    {'objects/b.txt:1048576','objects/b.txt:1048576,'},
    {'scripts_modinstalled/a.lua:3',('scripts_modinstalled/a.lua:3,1:'):rep(8)..'scripts_modinstalled/a.lua:3'},
} do invalid(replace(pair[1],pair[2])) end
for _,path in ipairs{'../a.txt','objects/.//a.txt','objects/a//b.txt','objects/./a.txt','objects/a.lua',
        '/objects/a.txt','C:/objects/a.txt','objects\\a.txt','scripts_modactive/a.lua','objects/'..('x'):rep(190)..'.txt'} do
    invalid(replace('objects/a.txt',path))
end
invalid(replace('scripts_modinstalled/a.lua','objects/a.txt'))
invalid(replace('scripts_modinstalled/a.lua','scripts_modactive/../a.lua'))

-- Exercise the exact byte, row and list limits. All refs are unique and one
-- position may be represented by '-' when the exporter omits private names.
local rows={'AWCR1\t20000229T000000Z\t0\t64\t128'}
for i=1,64 do rows[#rows+1]='P\t'..i..'\tx'..i..'\t'..(i==1 and '0' or '2147483647') end
local refs={}
for i=1,64 do refs[i]=tostring(i) end
local slots={}
for i=1,8 do slots[i]=i..':objects/'..('a'):rep(70)..'.txt:'..i end
for i=1,128 do
    rows[#rows+1]='F\traw_duplicate\tCREATURE:CREATURE:'..i..'\tsame\t'..
        table.concat(refs,',')..'\t'..table.concat(slots,',')
end
local left=131072-#table.concat(rows,'\n')
for i=66,#rows do
    local extra=math.min(120,left)
    rows[i]=rows[i]:gsub('CREATURE:CREATURE:','CREATURE:CREATURE:'..('a'):rep(extra))
    left=left-extra
end
local full=table.concat(rows,'\n')
assert(#full==131072)
out=check(full,'loaded')
assert(out.packages[1].numeric_version==0 and out.packages[64].numeric_version==2147483647)
assert(#out.findings==128 and #out.findings[1].refs==64 and #out.findings[1].locations==8)
check(full..'\n','invalid','too_large')
check('AWCR1\t20261213T000000Z\t0\t0\t0','loaded')
assert(forbidden_calls==0 and opens==closes+3)
print('PASS AWCR1 fixed read, malformed data, limits, package ambiguity and world version matching')
