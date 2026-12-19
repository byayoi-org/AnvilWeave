-- Read-only launcher model. Building it never evaluates a provider's UI,
-- runs an option getter, opens a client, or starts a sampling loop.
--@ module=true
local registry=reqscript('internal/anvilweave/registry')
local runtime=reqscript('internal/anvilweave/runtime')
local data=reqscript('internal/anvilweave/data')
local pref='anvilweave.ui/language'
local locales={en=1,['zh-cn']=2,['zh-tw']=3}

local function language(tag)
    if tag=='zh' or tag:match('^zh%-') then
        for part in tag:gmatch('[^-]+') do
            if part=='hant' or part=='tw' or part=='hk' or part=='mo' then return 'zh-tw' end
            if part=='hans' then return 'zh-cn' end
        end
        return 'zh-cn'
    end
    return 'en'
end

function preference()
    if not runtime.ready() then return 'en' end
    local ok,choice=pcall(data.read,pref)
    if ok and locales[choice] then return choice end
    return language(runtime.language())
end

-- An independent UI preference, never a change to an author's translation catalog.
function choose(tag)
    assert(tag=='auto' or locales[tag],'invalid center language')
    if runtime.ready() then
        if tag=='auto' then
            if data.read(pref)~=nil then assert(data.delete(pref)~=false,'cannot reset center language') end
        else
            data.write(pref,tag)
        end
    end
    return tag=='auto' and preference() or tag
end

function next_language(tag)
    return ({'zh-cn','zh-tw','en'})[locales[tag]]
end

local groups={
    {'overview','mods','diagnostics','settings','panels','notifications','buffs'},
    {'configure','settings','panels','features','hotkeys','languages'},
    {'health','conflicts','repair','plans','impact','watch','diagnostics','discovery','compat','plugins','lifecycle','storage'},
    {'resources','packs','runtime','performance'},
    {'fortress','world','behavior','inventory','buildings','jobs','terrain','farms','interactions'},
    {'developer','debug','events','triggers','work','performance','runtime'},
}
local at_title={plans=true,repair=true,impact=true,conflicts=true,mods=true,diagnostics=true,discovery=true,compat=true,
    plugins=true,lifecycle=true,storage=true}

local function add(group,page,owner,key,caption,state)
    local row={page=page,owner=owner,key=key,caption=caption,state=state,
        id=page..'/'..(owner or '')..'/'..(key or '')}
    group.rows[#group.rows+1]=row
    return row
end

function snapshot()
    local loaded=runtime.ready()
    local info={loaded=loaded,registered=0,blocked=0,warnings=0,groups={}}
    local issues,config,mods={},{},{}
    for _,r in ipairs(registry.diagnose()) do
        if r.id=='anvilweave' then
            info.version=r.version
        else
            mods[#mods+1]=r
            info.registered=info.registered+1
            if not r.ok then info.blocked=info.blocked+1 end
            info.warnings=info.warnings+#r.warnings
        end
        if not r.ok or #r.warnings>0 then issues[#issues+1]=r end
        if loaded and r.ok and (#r.configKeys>0 or runtime.has_options(r.id)) then
            config[#config+1]=r.id
        end
    end
    table.sort(issues,function(a,b)
        if a.ok~=b.ok then return not a.ok end
        return a.id<b.id
    end)
    for _,entry in ipairs(groups) do
        local group={id=entry[1],rows={}}
        info.groups[#info.groups+1]=group
        for i=2,#entry do
            local page=entry[i]
            add(group,page).locked=not loaded and not at_title[page]
        end
    end
    local overview,settings=info.groups[1],info.groups[2]
    -- Keep shortcuts reachable even when many mods are blocked.
    local priority={rows={}}
    if loaded and reqscript('internal/anvilweave/compat-watch').pending(false) then
        add(priority,'watch').notice=true
    end
    for i=1,math.min(#issues,3) do
        local r=issues[i]
        add(priority,'diagnostics',r.id,nil,r.id,r.ok and 'WARNING' or 'BLOCKED')
    end
    for _,row in ipairs(overview.rows) do priority.rows[#priority.rows+1]=row end
    overview.rows=priority.rows
    local registered,blocked,warnings={id='registered',rows={}},{id='blocked',rows={}},{id='warnings',rows={}}
    overview.filters={{id='quick',rows=overview.rows},registered,blocked,warnings}
    table.sort(mods,function(a,b) return a.id<b.id end)
    for _,r in ipairs(mods) do
        local state=not r.ok and 'BLOCKED' or #r.warnings>0 and 'WARNING' or 'READY'
        local row=add(registered,'mods',r.id,nil,r.id,state)
        row.version=r.version
        if not r.ok then add(blocked,'diagnostics',r.id,nil,r.id,'BLOCKED') end
        if #r.warnings>0 then
            add(warnings,'diagnostics',r.id,nil,r.id,'WARNING').warnings=#r.warnings
        end
    end
    if loaded then
        local custom={rows={}}
        for _,id in ipairs(config) do add(custom,'settings',id,nil,id) end
        for _,p in ipairs(runtime.panel_index()) do
            add(custom,'panels',p.owner,p.page,p.owner..' / '..p.page)
        end
        for _,tab in ipairs(runtime.tabs()) do
            add(custom,tab.id,nil,nil,tab.owner..' / '..tab.title).extension=true
        end
        table.sort(custom.rows,function(a,b)
            if a.caption~=b.caption then return a.caption<b.caption end
            return a.id<b.id
        end)
        for _,row in ipairs(settings.rows) do custom.rows[#custom.rows+1]=row end
        settings.rows=custom.rows
        add(settings,'launcher')
    end
    return info
end
