-- On-demand metadata only. Opening the center must not run a mod's code.
--@ module=true
local host_site=reqscript('internal/anvilweave/host-site')
local registry = reqscript('internal/anvilweave/registry')
local runtime = reqscript('internal/anvilweave/runtime')
local settings = reqscript('internal/anvilweave/settings')
local data = reqscript('internal/anvilweave/data')

local problems = {gap=true,newer=true,invalid=true}
local advice = {
    offline='Load a fortress to check stored versions.',
    blocked='Resolve the registration or dependency problem first.',
    empty='No record saved yet. New data starts at the target version.',
    current='The stored version matches. Custom validators run on access.',
    pending='All steps are declared. The next read can upgrade this record.',
    gap='The mod is missing a migration step. Keep the old save and contact the author.',
    newer='This record needs a newer mod. Do not overwrite the save.',
    invalid='Cannot read or validate this record. Keep a separate copy of the save.',
}

local function add(report,id,kind,key,spec)
    local row={id=id..'/'..kind..(key and '/'..key or ''),owner=id,kind=kind,key=key,
        status=spec and 'offline' or 'blocked'}
    if spec then
        local config=kind=='config'
        row.target=config and (spec.configVersion or 1) or spec.version
        row.path=config and 'anvilweave.settings/'..id or 'anvilweave/'..id..'/'..key
        if report.fortress then
            local ok,status=pcall(config and settings.inspect or data.inspect,row,spec)
            row.status=ok and status or 'invalid'
        end
    end
    if row.backup then report.backups=report.backups+1 end
    if row.status=='pending' then report.pending=report.pending+1 end
    row.problem=problems[row.status] or false
    if row.problem then report.errors=report.errors+1 end
    row.advice=advice[row.status]
    table.insert(report.records,row)
end

function snapshot(scope)
    assert(scope==nil or (type(scope)=='string' and scope:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')),
        'expected a mod ID')
    local r={scope=scope,fortress=runtime.ready() and host_site.loaded(),registered=0,
        pending=0,errors=0,blocked=0,backups=0,records={}}
    for _,mod in ipairs(registry.diagnose()) do
        if not scope or scope==mod.id then
            r.registered=r.registered+1
            if not mod.ok then
                r.blocked=r.blocked+1
                add(r,mod.id,'mod')
            else
                local spec=registry.schema(mod.id)
                if spec.config then add(r,mod.id,'config',nil,spec) end
                for key,record in pairs(spec.records or {}) do add(r,mod.id,'data',key,record) end
            end
        end
    end
    local order={invalid=1,newer=1,gap=1,blocked=2,pending=3}
    table.sort(r.records,function(a,b)
        local x,y=order[a.status] or 4,order[b.status] or 4
        if x~=y then return x<y end
        return a.id<b.id
    end)
    return r
end

local function command(r,recover)
    return 'anvilweave '..(recover and 'recover ' or 'migrate ')..r.owner..' '..r.kind..
        (r.key and ' '..r.key or '')
end

local function summary(report)
    if report.registered==0 then return 'Not registered  '..report.scope end
    return ('%s  %d pending  %d errors  %d blocked mods  %d backups'):format(
        report.scope or 'All mods',report.pending,report.errors,report.blocked,report.backups)
end

local function describe(r)
    if not r.target then return r.advice end
    local text=('Stored  %s    Target  %d'):format(r.stored or '-',r.target)
    if r.missing then text=text..'\nMissing step  '..r.missing end
    if r.backup then text=text..'\nBackup  '..r.backup..(r.recoverable and '' or '  (missing steps)') end
    text=text..'\n'..r.advice
    if r.status=='pending' then text=text..'\nPreview  '..command(r,false) end
    if r.recoverable then text=text..'\nPreview backup  '..command(r,true) end
    return text
end

function lines(report)
    local out={summary(report)}
    for _,r in ipairs(report.records) do
        out[#out+1]=('[%s] %s\n%s'):format(r.status:upper(),r.id,describe(r))
    end
    if #report.records==0 and report.registered>0 then out[#out+1]='No declared storage.' end
    return out
end

function content(scope)
    local report,items=snapshot(scope),{}
    for _,r in ipairs(report.records) do
        local state=(r.problem or r.status=='blocked') and 'BLOCKED'
            or r.status=='pending' and 'WARNING' or r.status=='current' and 'READY' or nil
        local action=r.status=='pending' and 'Preview' or r.recoverable and 'Test backup' or nil
        items[#items+1]={id=r.id,owner=r.owner,title=r.owner,sub=r.status:upper()..'  '..(r.key or r.kind),
            detail=(r.key or r.kind)..'\n'..describe(r),state=state,action=action,record=r}
    end
    return items,summary(report),report.registered==0 and 'Check the registered mod ID.' or 'No declared storage.'
end

-- Deliberately single-record. Never infer an owner or bulk-write other mods.
function run(id,kind,key,recover,apply)
    local spec=registry.schema(id)
    local m=runtime.open(id)
    if kind=='config' then
        assert(not key and spec.config, 'expected declared settings')
        if recover then m:recoverConfig(apply)
        elseif apply then m:config()
        else m:previewConfig() end
    else
        assert(kind=='data' and spec.records and spec.records[key], 'expected a declared data key')
        if recover then m:recoverData(key,apply)
        elseif apply then m:get(key)
        else m:previewData(key) end
    end
    if apply then return 'Complete. Save the game to persist changes.' end
    return 'Preview OK. No changes written.'
end
