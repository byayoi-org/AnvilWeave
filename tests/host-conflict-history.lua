-- Read-only host adapter. No real files, directories or external processes.
local root='D:\\games\\Dwarf Fortress\\'
local prefix='D:/games/Dwarf Fortress/'
local base='anvilweave-review-20261220-150100'
local function name(i) return base..(i>1 and '-'..i or '')..'.tsv' end
local newer='anvilweave-review-20261220-150101.tsv'
local older='anvilweave-review-20000229-235959.tsv'
local entries,absent,links={}, {}, {}
local touched,opened,closed,reads,forbidden=0,0,0,0,0
local failure,text=nil,'AWCS1\tbinary\r\n'
local function deny()
    forbidden=forbidden+1
    error('Unexpected filesystem mutation or command')
end
local fs={
    isdir=function(p) assert(p==prefix);return failure~='dir' end,
    listdir=function(p)
        assert(p==prefix)
        if failure=='list' then error(p) end
        return entries
    end,
    isfile=function(p)
        assert(p:sub(1,#prefix)==prefix and not p:sub(#prefix+1):find('[/\\]'))
        return not absent[p]
    end,
    listdir_recursive=deny, chdir=deny, mkdir=deny,
}
local function open(p,mode)
    assert(mode=='rb' and p==prefix..name(1))
    if failure=='open' then return nil,p end
    opened=opened+1
    local seeks=0
    return {
        seek=function(_,where,offset)
            if failure=='seek' then return nil end
            if where=='set' then assert(offset==0);return 0 end
            assert(where=='end')
            seeks=seeks+1
            if seeks>1 and failure=='growth' then return #text+1 end
            return #text
        end,
        read=function(_,n)
            reads=reads+1
            assert(n==#text and n>0 and n<=524288)
            if failure=='read' then error(p) end
            if failure=='short' then return text:sub(2) end
            return text
        end,
        close=function()
            closed=closed+1
            if failure=='close_throw' then error(p) end
            return failure~='close'
        end,
        write=deny,
    }
end
local env=setmetatable({
    dfhack={filesystem=fs,getDFPath=function() touched=touched+1;return root end,run_command=deny},
    io={open=open,popen=deny},os={execute=deny,remove=deny,rename=deny},
    require=deny,reqscript=deny,
},{__index=_G})
local file='mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-conflict-history.lua'
assert(loadfile(file,'t',env))()
assert(touched==0)
local function reject(fn,...)
    local ok,msg=pcall(fn,...)
    assert(not ok and msg:find('conflict snapshot') or not ok and msg:find('Conflict snapshot'))
    assert(not msg:find(prefix,1,true))
end
local rejected={
    '',false,{},0,'../'..name(1),'a\\'..name(1),name(1)..':stream',name(1)..'.tmp',
    name(1)..'\n',name(1)..'\0',name(1):upper(),prefix..name(1),
    base..'-0.tsv',base..'-1.tsv',base..'-02.tsv',base..'-101.tsv',base..'-001.tsv',
}
for _,stamp in ipairs{'00000101-120000','19000229-000000','20260229-000000','20261131-090000',
        '20260001-235959','20261301-000000','20260100-000000','20260101-240000',
        '20260101-126000','20260101-125960'} do
    rejected[#rejected+1]='anvilweave-review-'..stamp..'.tsv'
end
for _,candidate in ipairs(rejected) do
    reject(env.read,candidate)
    if type(candidate)=='string' then entries[#entries+1]=candidate end
end
reject(env.read,nil)
assert(touched==0 and opened==0)
local files,cut=env.list()
assert(#files==0 and cut==false)
entries={name(9),name(100),older,name(10),name(2),name(1),newer,name(2)}
files,cut=env.list()
assert(not cut and table.concat(files,'|')==
    table.concat({newer,name(100),name(10),name(9),name(2),name(1),older},'|'))
entries={}
for i=1,100 do entries[i]=name((i*37)%100+1) end
files,cut=env.list()
assert(not cut and #files==100)
for i=1,100 do assert(files[i]==name(101-i)) end
entries[101],entries[102]=newer,older
files,cut=env.list()
assert(cut and #files==100 and files[1]==newer and files[100]==name(2) and opened==0)
entries={name(1),newer}
absent[prefix..name(1)]=true
files=env.list()
assert(#files==1 and files[1]==newer)
reject(env.read,name(1))
absent={}
fs.islink=function(p) return links[p] or false end
links[prefix..name(1)]=true
assert(#env.list()==1)
reject(env.read,name(1))
links={['D:/games']=true}
reject(env.list)
reject(env.read,name(1))
links={}
for _,bad in ipairs{'','../game','//server/share','\\\\server\\share','D:/games/../df',
        'C:relative','D:/game:stream','C:/test\0'} do
    root=bad
    reject(env.list)
    reject(env.read,name(1))
end
root,prefix='/opt/df','/opt/df/'
fs.isdir=function(p) assert(p==root);return true end
fs.listdir=function(p) assert(p==root);return entries end
assert(#env.list()==2 and opened==0)
assert(env.read(name(1))==text)
text=('x'):rep(524288)
assert(env.read(name(1))==text and reads==2)
text=text..'x'
reject(env.read,name(1))
text=''
reject(env.read,name(1))
assert(reads==2)
text='AWCS1\n'
for _,why in ipairs{'open','seek','read','short','growth','close','close_throw'} do
    failure=why
    reject(env.read,name(1))
    assert(closed==opened)
end
fs.listdir=function() error(prefix) end
reject(env.list)
fs.listdir=function() return nil end
reject(env.list)
fs.isdir=function() return false end
reject(env.read,name(1))
assert(forbidden==0 and opened==closed)
print('PASS AWCS1 read-only history, canonical UTC names, bounded ordering, links, size and I/O failures')
