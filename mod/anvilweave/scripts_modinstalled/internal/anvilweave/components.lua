--@ module=true
-- Only files reviewed for this AW build are eligible. Never look up filenames
-- supplied by clients, execute a binary, or write into DFHack's plugin tree.
local catalog={
    ['audio-v1']={
        ['aw-audio.dll']='690baf3a7992d0987671944adb860c0b78c8bdc923f8595f4cc86319fbbefc0c',
    },
    ['unit-renderer-v1']={
        ['dwarf-actions-renderer.dll']='e809ac844d007f3fea62b1357e4f673392c12f98e0a4e67517e6fb3516e66a8f',
        ['dwarf-step-native.dll']='a07b940774429ea798142f1894dd0d3987189716468f9b2c85dfe672e912e6b8',
    },
}
local cache={}
local function inspect(profile)
    local entry=dfhack.findScript and dfhack.findScript('anvilweave')
    local base=entry and entry:gsub('\\','/'):match('^(.*)/[^/]+$')
    if not base then return 'absent' end
    -- An overlay install can leave old binaries behind. Only the component
    -- edition explicitly opts in, and it must still pass every digest check.
    local dir=base..'/internal/anvilweave/'
    local marker=io.open(dir..'component-mode.txt','rb')
    local mode
    if marker then
        local ok,bytes=pcall(marker.read,marker,64)
        marker:close()
        if ok and bytes then mode=bytes:gsub('\r?\n$','') end
    end
    -- A previous renderer-only install cannot enable a leftover audio DLL.
    local enabled=mode=='windows-v1' or (profile=='unit-renderer-v1' and mode==profile)
    local names={}
    for file in pairs(catalog[profile]) do names[#names+1]=file end
    table.sort(names)
    local found=0
    for _,file in ipairs(names) do
        local f=io.open(dir..profile..'/'..file,'rb')
        if f then
            if not enabled then
                f:close()
                return 'disabled',file
            end
            -- Bound each read. A missing or corrupt file disables the whole group.
            local ok,bytes=pcall(f.read,f,2*1024*1024+1)
            f:close()
            if not ok or not bytes or #bytes>2*1024*1024 or
                    reqscript('internal/anvilweave/sha256').digest(bytes)~=catalog[profile][file] then
                return 'invalid',file
            end
            found=found+1
        end
    end
    if found==0 and not enabled then return 'absent' end
    if found<#names then return 'incomplete' end
    return 'verified',nil,dir..profile..'/'
end

-- Re-read the marker and digest at the point of first use. Only this
-- maintained profile can be opened, never a filename supplied by a client.
function audio_path()
    local ok,state,_,dir=pcall(inspect,'audio-v1')
    if not ok then return nil,'unreadable' end
    if state~='verified' then return nil,state end
    return dir..'aw-audio.dll'
end

-- Native module changes require a full restart. Do not hash on every probe.
function status(profile)
    if not catalog[profile] then return end
    if not cache[profile] then
        local ok,state,file=pcall(inspect,profile)
        cache[profile]={state=ok and state or 'unreadable',file=ok and file or nil}
    end
    local row=cache[profile]
    return row.state,row.file
end

function report()
    local result={}
    for profile in pairs(catalog) do
        local state,file=status(profile)
        result[profile]={state=state,file=file}
    end
    return result
end
