--@ module=true
-- On-demand inventory. Never call script-manager.reload/foreach_module_script:
-- those APIs actually execute mod entry points.
local MAX_PACKAGES,MAX_PATHS,MAX_FILES,MAX_ENTRIES=512,2048,8192,2048

local function read(fn,...)
    if type(fn)~='function' then return end
    local ok,value=pcall(fn,...)
    if ok then return value end
end

-- Lexical comparison only, never used to open a file. Workshop paths are
-- relative to the game root, while script origins can be absolute.
function normalize(path)
    if type(path)~='string' or #path>4096 or path:find('%c') then return end
    path=path:gsub('^@',''):gsub('\\','/')
    if path=='' or path:sub(1,1)=='=' then return end
    if not path:match('^%a:/') and path:sub(1,1)~='/' then
        local base=read(dfhack and dfhack.filesystem and dfhack.filesystem.getBaseDir)
        if type(base)=='string' and base~='' then path=base:gsub('\\','/')..'/'..path end
    end
    local prefix=path:match('^%a:/') or path:match('^//') or path:match('^/') or ''
    local parts={}
    for part in path:sub(#prefix+1):gmatch('[^/]+') do
        if part=='..' and #parts>0 and parts[#parts]~='..' then
            parts[#parts]=nil
        elseif part~='.' and (part~='..' or prefix=='') then
            parts[#parts+1]=part
        end
    end
    local key=prefix..table.concat(parts,'/')
    if prefix:match('^%a:') or package.config:sub(1,1)=='\\' then key=key:lower() end
    return key
end

local function incomplete(report,code)
    report.partial=true
    report.reason=report.reason or code
end

local function bounded(report,list,limit,code)
    if type(list)~='table' then incomplete(report,code);return 0 end
    if #list>limit then incomplete(report,'truncated') end
    return math.min(limit,#list)
end

local function active_paths(report,manager)
    local active={}
    if not report.world then return active end
    local rows=read(manager.get_active_mods)
    for i=1,bounded(report,rows,MAX_PACKAGES,'active_unavailable') do
        local row=rows[i]
        local key=type(row)=='table' and normalize(row.path)
        if not key or type(row.id)~='string' then
            incomplete(report,'invalid_metadata')
        elseif not row.vanilla then
            if active[key]~=nil then
                active[key]=false
                incomplete(report,'active_unavailable')
            else
                active[key]={id=row.id,build=math.tointeger(row.numeric_version)}
            end
        end
    end
    return active
end

local function inventory(report,manager,rows)
    local active=active_paths(report,manager)
    local by_path={}
    for i=1,bounded(report,rows,MAX_PACKAGES,'inventory_unavailable') do
        local row=rows[i]
        local key=type(row)=='table' and normalize(row.path)
        if not key or type(row.id)~='string' or row.id=='' or by_path[key] then
            incomplete(report,'invalid_metadata')
        else
            local path=row.path:gsub('[/\\]%.?[/\\]*$','')
            local selected=active[key]
            local pkg={id=row.id,path=path,active=false,roots={},entries={}}
            if selected and selected.id==row.id then
                pkg.active,pkg.active_numeric_version=true,selected.build
                active[key]=nil
            end
            local data=read(manager.get_mod_info_metadata,path,{'ID','DISPLAYED_VERSION','NUMERIC_VERSION'})
            if type(data)=='table' and data.ID==row.id then
                if type(data.DISPLAYED_VERSION)=='string' then pkg.version=data.DISPLAYED_VERSION end
                pkg.numeric_version=math.tointeger(data.NUMERIC_VERSION)
            else
                incomplete(report,'metadata_unavailable')
            end
            by_path[key]=pkg
            table.insert(report.packages,pkg)
        end
    end
    if next(active) then incomplete(report,'active_unavailable') end
    return by_path
end

local function inspect(report,dir,scope,f)
    if type(f)~='table' or type(f.path)~='string' or type(f.isdir)~='boolean' then
        incomplete(report,'entries_unavailable')
        return
    end
    if f.isdir or f.path:sub(-4)~='.lua' then return end
    local name=f.path:sub(1,-5)
    if name=='.' or name=='..' or not name:find('%S') or #name>255 or name:find('[/\\:%c]') then
        incomplete(report,'invalid_entry')
        return
    end
    local resolved=normalize(read(dfhack.findScript,name))
    local expected=normalize(dir..'/'..f.path)
    -- Keep the enumerated file private. discovery() copies only public fields.
    local entry={name=name,scope=scope,file=dir..'/'..f.path}
    -- Match the host path rules, never fold package or registration IDs.
    entry.command=expected and expected:match('([^/]+)%.lua$')
    if resolved and expected then
        entry.selected=resolved==expected
        entry.resolved=resolved
    else incomplete(report,'resolution_unavailable') end
    return entry
end

local function scan(report,pkg,dir,scope,budget)
    table.insert(pkg.roots,dir)
    if budget.files==0 or budget.entries==0 then incomplete(report,'truncated');return end
    -- Depth zero, basenames only. Never descend into internal/ or other directories.
    local listdir=dfhack.filesystem and dfhack.filesystem.listdir_recursive
    local files=read(listdir,dir,0,false)
    local count=bounded(report,files,budget.files,'entries_unavailable')
    budget.files=budget.files-count
    for i=1,count do
        if budget.entries==0 then incomplete(report,'truncated');break end
        local entry=inspect(report,dir,scope,files[i])
        if entry then
            table.insert(pkg.entries,entry)
            budget.entries=budget.entries-1
        end
    end
end

local function entries(report,by_path)
    local paths=read(dfhack.internal and dfhack.internal.getScriptPaths)
    local seen,budget={},{files=MAX_FILES,entries=MAX_ENTRIES}
    for i=1,bounded(report,paths,MAX_PATHS,'paths_unavailable') do
        local dir=paths[i]
        local key=normalize(dir)
        local root,scope
        if key then root,scope=key:match('^(.+)/scripts_mod([a-z]+)$') end
        if not key then
            incomplete(report,'paths_unavailable')
        elseif (scope=='installed' or scope=='active') and not seen[key] then
            seen[key]=true
            local pkg=by_path[root]
            if not pkg or scope=='active' and not pkg.active then
                incomplete(report,'stale_mount')
            else
                scan(report,pkg,dir,scope,budget)
            end
        end
    end
end

function snapshot()
    local report={available=false,world=false,partial=false,packages={}}
    local world=read(dfhack and dfhack.isWorldLoaded)
    if type(world)~='boolean' then report.reason='inventory_unavailable';return report end
    report.world=world
    local manager=read(require,'script-manager')
    local rows=type(manager)=='table' and read(manager.get_mod_paths,'.')
    if type(rows)~='table' then report.reason='inventory_unavailable';return report end
    report.available=true
    entries(report,inventory(report,manager,rows))
    return report
end

-- Opt-in only. Never open a user-provided path or follow script aliases.
-- Read an upper bound even if a file grows between seek and read.
local function read_script(f)
    local size=f:seek('end')
    if not size then return nil,'read_failed' end
    if size>65536 then return nil,'too_large' end
    if not f:seek('set',0) then return nil,'read_failed' end
    local bytes,why=f:read(65537)
    if size==0 and not bytes and not why then bytes='' end
    if not bytes or #bytes~=size then return nil,'read_failed' end
    return bytes
end

function fingerprint(entry)
    local function selected()
        local path=normalize(read(dfhack.findScript,entry.name))
        return path and path==normalize(entry.file)
    end
    if not entry.selected or not selected() then return nil,'resolution_changed' end
    local f=read(io.open,entry.file,'rb')
    if not f then return nil,'read_failed' end
    local ok,bytes,why=pcall(read_script,f)
    if not read(f.close,f) or not ok then return nil,'read_failed' end
    if not bytes then return nil,why end
    if not selected() then return nil,'resolution_changed' end
    return reqscript('internal/anvilweave/sha256').digest(bytes),#bytes
end
