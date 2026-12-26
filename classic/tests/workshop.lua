-- Stock Lua 5.3. Test only data files; no DF, Steam or native decoder.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local f=assert(io.open(dir..'/../example/aw_ascii_demo/scripts_modinstalled/stripe.png','rb'))
local png=f:read('*a')
f:close()
local raw=[[
[ID:luna]
[NUMERIC_VERSION:12]
[DISPLAYED_VERSION:1.2.0]
[NAME:月光]
[DESCRIPTION:Requires AW: Classic ASCII]
[STEAM_TITLE:Moonlight]
[STEAM_DESCRIPTION:Requires DFHack and AW]
[STEAM_TAG:dfhack]
[STEAM_TAG:graphics]
]]
local spec={id='luna',version='1.2.0',format=2,image='tiles.png',lines={id=1}}
local folder='3855339161 (12)'
local files={}
local reads=0
local media={}
function media.read_file(origin,name,limit,invalid)
    assert(origin=='@Q:/mods/'..folder..'/aw-ascii.txt')
    assert((name=='info.txt' and limit==65536) or (name=='preview.png' and limit==1048576))
    reads=reads+1
    local data=files[name]
    if not data then return nil,'missing' end
    if #data==0 then return nil,invalid end
    if #data>limit then return nil,'too_large' end
    return data
end
local env=setmetatable({reqscript=function(k)
    assert(k=='internal/anvilweave/media-files')
    return media
end},{__index=_G})
assert(loadfile(dir..'/../workshop.lua','t',env))()
local n=0
local function check(error_code,info,cover)
    files['info.txt'],files['preview.png']=info,cover
    local r=env.inspect('@Q:/mods/'..folder..'/aw-ascii.txt',spec,folder)
    assert(r.issue==error_code and r.ready==(error_code==nil),
        ('expected %s, got %s %s'):format(tostring(error_code),tostring(r.issue),tostring(r.detail)))
    n=n+1
    return r
end
assert(check('missing_info').kind=='workshop')
folder='luna'
assert(check('missing_info').kind=='local')
assert(reads==2)
assert(env.inspect('invalid',spec,folder).issue=='argument' and reads==2)
local result=check(nil,raw,png)
assert(result.numeric==12 and result.kind=='workshop' and not result.file_id and result.width==16 and result.height==16)
check(nil,'\239\187\191'..raw:gsub('\n','\r\n'),png)
check(nil,raw..'[STEAM_FILE_ID:18446744073709551615]',png)
check('file_id_mismatch',raw..'[STEAM_FILE_ID:18446744073709551616]')
folder='3855339161 (12)'
result=check(nil,raw..'[STEAM_FILE_ID:3855339161]',png)
assert(result.file_id=='3855339161')
check('file_id_mismatch',raw..'[STEAM_FILE_ID:1]')
check('folder_version',(raw:gsub('VERSION:12','VERSION:11')))
spec.lines.id=nil
check('explicit_id',raw)
spec.lines.id=1
spec.image='PreView.png'
check('preview_collision',raw)
spec.image='tiles.png'
check('invalid_info','')
check('invalid_info',raw..'\255')
check('invalid_info',raw..'[NAME:A][ID:B]')
check('info_too_large',('x'):rep(65537))
check('missing_field',(raw:gsub('%[STEAM_TITLE:Moonlight%]','')))
check('duplicate_field',raw..'[ID:luna]')
check('missing_tag',(raw:gsub('STEAM_TAG:dfhack','STEAM_TAG:mod')))
check('id_mismatch',(raw:gsub('ID:luna','ID:other')))
check('version_mismatch',(raw:gsub('1%.2%.0','1.3.0')))
for _,bad in ipairs{'0','-12','2147483648','1.2','12-version','12x'} do
    check('invalid_numeric_version',(raw:gsub('VERSION:12','VERSION:'..bad)))
end
check('missing_preview',raw)
check('preview_too_large',raw,('x'):rep(1048577))
for _,bad in ipairs{'',png:sub(1,33),png..'!',png:sub(1,-2),png:gsub('IDAT','IDAF',1)..'',
    png:sub(1,20)..'\255'..png:sub(22),png:sub(1,33)..string.pack('>I4',0xffffffff)..png:sub(38)} do
    check('invalid_preview',raw,bad)
end
print(('PASS Workshop preflight, %d local, metadata, subscription and PNG checks'):format(n))
