-- Exercise script-manager selections, standalone folders, missing host and duplicate IDs.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local base='Q:/game'
local workshop='../../workshop/content/975370'
local installed=base..'/data/installed_mods'
local mods=base..'/mods'
local files,loose,mounts={},{},{}
local info='[ID:water]\n[NUMERIC_VERSION:4]\n'
local function add(parent,name,id,meta)
    files[parent..'/'..name]={['aw-ascii.txt']='id='..id..'\nfloor=0', ['info.txt']=meta}
    if parent==mods then loose[#loose+1]={path=name,isdir=true} end
end
add(mods,'handmade','glass')
add(mods,'123 (4)','water',info)
add(installed,'water (3)','water','[ID:water]\n[NUMERIC_VERSION:3]\n')
add(workshop,'123','water',info)
local png='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',16,16)..string.rep('\0',9)
local media={}
function media.read_file(file,name)
    local parent=file:match('^@(.+)/aw%-ascii%.txt$')
    assert(files[parent],parent)
    local b=files[parent][name]
    if b then return b end
    return nil,'missing'
end
local deps={['media-files']=media,['hosts']={},['host-items']={}}
for _,name in ipairs{'manifest','mapping','markers','catalog'} do
    local env=setmetatable({df={},dfhack={getDFPath=function() return base end,filesystem={
        listdir_recursive=function(path) assert(path==mods);return loose end}},
        require=function(k)
            assert(k=='script-manager')
            return {get_mod_paths=function(s) assert(s=='.' and mounts);return mounts end}
        end,
        io={open=function(path)
            assert(files[path:match('^(.+)/tiles%.png$')])
            return {close=function()end,read=function()return png end,seek=function()return #png end}
        end},
        reqscript=function(k) return assert(deps[k:match('internal/anvilweave/(.*)')]) end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    deps['ascii-v1/'..name]=env
end
local scan=deps['ascii-v1/catalog'].scan
local function expect(source)
    local cat=assert(scan())
    assert(#cat.rows==2 and not cat.index.glass.error and not cat.index.water.error)
    assert(cat.index.water.source==source)
end
mounts={{path=workshop..'/123/.',id='water'},{path='/other/random/.',id='ignored'},
        {path=workshop..'/../../bad/.',id='ignored'}}
expect('workshop')
mounts={{path=installed..'/water (3)/.',id='water'}}
expect('installed')
mounts={{path=mods..'/123 (4)/.',id='water'}}
expect('mods')
mounts=nil
expect('mods')
mounts={{path=mods..'/123 (4)/.',id='unrelated'}}
assert(scan().index.water.error=='id_mismatch')
mounts={{path=installed..'/water (3)/.',id='water'}}
add(mods,'hand_copy','water')
local cat=scan()
assert(#cat.rows==3 and cat.index.water.error=='duplicate_id')
print('PASS subscribed, installed and loose packs, version lock, optional host fallback and conflicting copies')
