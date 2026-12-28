--@ module=true
-- On-demand AW distribution preflight. This is advisory: a local art pack
-- needs no Workshop metadata. Never load Lua, native code or paths from tags.
local media=reqscript('internal/anvilweave/media-files')
local required={'ID','NUMERIC_VERSION','DISPLAYED_VERSION','NAME','DESCRIPTION',
                'STEAM_TITLE','STEAM_DESCRIPTION'}
local fields={STEAM_FILE_ID=true}
for _,k in ipairs(required) do fields[k]=true end

local function metadata(raw)
    if not utf8.len(raw) or raw:find('\237[\160-\191]') or raw:find('[%z\1-\8\11\12\14-\31\127]') then
        return nil,'invalid_info','info.txt must be UTF-8'
    end
    local info,tag={},false
    local n=0
    raw=raw:gsub('^\239\187\191',''):gsub('\r\n','\n')
    for line in (raw..'\n'):gmatch('([^\n]*)\n') do
        n=n+1
        if line:find('%S') and not line:match('^%s*#') then
            -- DFHack recognizes fields at column one. Preserve colons inside text.
            local key,value=line:match('^%[([A-Z0-9_]+):([^%[%]]+)%]%s*$')
            if not key or not value:find('%S') then
                return nil,'invalid_info','info.txt line '..n
            end
            if key=='STEAM_TAG' then
                if value:lower()=='dfhack' then tag=true end
            elseif fields[key] then
                if info[key] then return nil,'duplicate_field',key..' on line '..n end
                info[key]=value
            end
        end
    end
    for _,key in ipairs(required) do
        if not info[key] then return nil,'missing_field',key end
    end
    if not tag then return nil,'missing_tag','STEAM_TAG dfhack' end
    return info
end

-- Check the PNG container and chunk CRCs without starting a decoder or the
-- render component. This is not a decompression test or a Steam API request.
local crc={}
for i=0,255 do
    local x=i
    for _=1,8 do x=(x>>1) ~ (x&1==1 and 0xedb88320 or 0) end
    crc[i]=x
end
local depths={
    [0]={[1]=true,[2]=true,[4]=true,[8]=true,[16]=true},
    [3]={[1]=true,[2]=true,[4]=true,[8]=true},
}
depths[2]={[8]=true,[16]=true}
depths[4],depths[6]=depths[2],depths[2]
local function verify_png(png,checkpoint)
    if #png<57 or png:sub(1,16)~='\137PNG\r\n\26\n\0\0\0\13IHDR' then return end
    local w,h,bits,colour,compression,filter,interlace=string.unpack('>I4I4BBBBB',png,17)
    if w<1 or w>0x7fffffff or h<1 or h>0x7fffffff or not depths[colour]
        or not depths[colour][bits] or compression~=0 or filter~=0 or interlace>1 then return end
    local i,palette,data,ended=9,false,0,false
    while i+11<=#png do
        local length,kind=string.unpack('>I4c4',png,i)
        local last=i+length+7
        if last+4>#png or not kind:match('^[A-Za-z]+$') then return end
        local sum=0xffffffff
        for offset=i+4,last,16384 do
            if checkpoint then checkpoint() end
            for j=offset,math.min(last,offset+16383) do
                sum=(sum>>8) ~ crc[(sum ~ png:byte(j))&255]
            end
        end
        if sum ~ 0xffffffff ~= string.unpack('>I4',png,last+1) then return end
        if kind=='IHDR' then
            if i~=9 then return end
        elseif kind=='PLTE' then
            if palette or data>0 or length==0 or length>768 or length%3~=0 then return end
            palette=true
        elseif kind=='IDAT' then
            if ended or colour==3 and not palette then return end
            data=data+length
        elseif kind=='IEND' then
            if length==0 and last+4==#png and data>0 then return w,h end
            return
        elseif kind:match('^[A-Z]') then return
        elseif data>0 then ended=true end
        i=last+5
    end
end

-- A sliced history check can see the same two image strings dozens of
-- times. Only identical bytes count, and only inside that task. Never reuse
-- a result by filename, length, timestamp or metadata.
local images=setmetatable({},{__mode='k'})
local function preview(png,checkpoint)
    if not checkpoint then return verify_png(png) end
    local task=coroutine.running()
    local pair=images[task]
    if not pair then pair={};images[task]=pair end
    for _,image in ipairs(pair) do
        if image.bytes==png then return image.w,image.h end
    end
    local w,h=verify_png(png,checkpoint)
    if w then pair[2],pair[1]=pair[1],{bytes=png,w=w,h=h} end
    return w,h
end

-- Shared container check for the editor's own PNGs. Validate all chunks,
-- not just the header, before writing an atlas or reusing an old ZIP.
function image_size(bytes,checkpoint,atlas)
    local limit=atlas==true and 2097152 or 1048576
    if type(bytes)=='string' and #bytes<=limit then return preview(bytes,checkpoint) end
end

local function check(origin,spec,dir,read,checkpoint)
    local folder,version=tostring(dir):match('^(%d+) %((%d+)%)$')
    local r={kind=folder and 'workshop' or 'local',ready=false}
    local function bad(code,detail)
        r.issue,r.detail=code,detail
        return r
    end
    if type(origin)~='string' or origin:sub(1,1)~='@' or type(spec)~='table' or
        not origin:gsub('\\','/'):match('/aw%-ascii%.txt$') then
        return bad('argument','Expected a catalog entry')
    end
    local raw,why=read(origin,'info.txt',65536,'invalid_info')
    if not raw and why=='missing' then return bad('missing_info','info.txt') end
    r.kind='workshop'
    if not raw then return bad(why=='too_large' and 'info_too_large' or 'invalid_info','info.txt') end
    if not spec.lines or not spec.lines.id then return bad('explicit_id','Set id in aw-ascii.txt') end
    if (spec.image or ''):lower()=='preview.png' then return bad('preview_collision','Use a separate atlas') end
    local info,code,detail=metadata(raw)
    if not info then return bad(code,detail) end
    if info.ID~=spec.id then return bad('id_mismatch','ID must match aw-ascii.txt') end
    local number=info.NUMERIC_VERSION:match('^%d+$') and tonumber(info.NUMERIC_VERSION)
    if not number or number<1 or number>2147483647 then
        return bad('invalid_numeric_version','NUMERIC_VERSION must be 1-2147483647')
    end
    r.numeric=number
    if version and tonumber(version)~=number then return bad('folder_version','Check folder version') end
    if info.DISPLAYED_VERSION~=spec.version then return bad('version_mismatch','Check DISPLAYED_VERSION') end
    -- Do not convert Steam file IDs through floating point or invent an ID
    -- for a first upload. A copied subscription may already carry one.
    local file=info.STEAM_FILE_ID
    if file and (not file:match('^[1-9]%d*$') or #file>20 or
            #file==20 and file>'18446744073709551615' or folder and file~=folder) then
        return bad('file_id_mismatch','Check STEAM_FILE_ID')
    end
    r.file_id=file
    local png,err=read(origin,'preview.png',1048576,'invalid_preview')
    if not png then
        local issues={missing='missing_preview',too_large='preview_too_large'}
        return bad(issues[err] or 'invalid_preview','preview.png')
    end
    local w,h=preview(png,checkpoint)
    if not w then return bad('invalid_preview','Check PNG chunks and checksum') end
    r.width,r.height,r.ready=w,h,true
    return r
end

function inspect(origin,spec,dir,checkpoint)
    return check(origin,spec,dir,media.read_file,checkpoint)
end

-- Validate the exact bytes about to ship. No extraction, file access,
-- network calls or fabricated Workshop file IDs during an editor check.
function inspect_bytes(spec,info,cover,checkpoint)
    local data={['info.txt']=info,['preview.png']=cover}
    return check('@draft/aw-ascii.txt',spec,'draft',function(_,name,limit,invalid)
        local raw=data[name]
        if raw==nil then return nil,'missing' end
        if type(raw)~='string' or #raw==0 then return nil,invalid end
        if #raw>limit then return nil,'too_large' end
        return raw
    end,checkpoint)
end
