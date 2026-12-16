-- The player-facing view has no actions that install, load or enable code.
--@ module=true
local native = reqscript('internal/anvilweave/native')
local states = {error='BLOCKED',warning='WARNING',ready='READY'}

local function heading(r)
    local who = r.scope and r.scope..'   ' or ''
    return ('%sDFHack %s   %d declared   %d conflicts   %d errors   %d warnings'):format(
        who,r.dfhack or '?',r.declared,r.conflicts,r.errors,r.warnings)
end

local function notice(r)
    if not r.registered then return 'Mod not registered. Check the ID with anvilweave doctor.' end
    if not r.available then return 'Plugin inventory unavailable. Check plug in the DFHack console.' end
    if not r.complete then return 'Incomplete inventory. Check plug for unrecognized entries.' end
    if r.scope and r.declared==0 then return 'This mod has no declared native plugin checks.' end
end

local function detail(g,r)
    local lines={g.name..'   '..g.state..(g.enabled==nil and '' or g.enabled and ' / enabled' or ' / disabled'),
        'DFHack '..(r.dfhack or '?')}
    if g.conflict then
        lines[#lines+1]=g.required_conflict and 'Conflicting required DFHack versions. Update the listed mods together.'
            or 'Different DFHack targets. At least one target is optional.'
    end
    for _,c in ipairs(g.checks) do
        lines[#lines+1]=('%s  %s  %s%s  [%s]'):format(c.owner, c.optional and 'optional' or 'required',
            c.expected or 'any host', c.require_enabled and ' + enabled' or '',c.code or 'OK')
    end
    if #g.checks==0 then
        lines[#lines+1]='No AW mod declares this plugin.'
    elseif g.state=='missing' then
        lines[#lines+1]='Check the author package with AnvilPlugins.ps1 outside the game.'
    elseif not g.loaded then
        lines[#lines+1]='Check plug and the DFHack log before changing any files.'
    elseif g.enabled==false then
        lines[#lines+1]='Loaded with its switch off. Check the author instructions.'
    end
    return table.concat(lines,'\n')
end

function lines(report)
    local out={heading(report)}
    if dfhack.getHackPath then out[#out+1]='Hack path  '..dfhack.getHackPath() end
    local msg=notice(report)
    if msg then out[#out+1]=msg end
    for _,g in ipairs(report.plugins) do
        if #g.checks>0 then out[#out+1]='['..g.level:upper()..'] '..detail(g,report) end
    end
    if not report.scope then out[#out+1]='Use anvilweave ui plugins for the full DFHack inventory.' end
    return out
end

function content(scope)
    local report = native.center(scope)
    local items, msg = {}, notice(report)
    if msg then
        items[1]={id='notice',title='Plugin checks',sub=scope or 'Status',state='WARNING',detail=msg}
    end
    for _,g in ipairs(report.plugins) do
        local sub=g.state..(g.enabled==nil and '' or g.enabled and ' / on' or ' / off')
        if g.conflict then sub='Conflict / '..sub
        elseif #g.checks>0 then sub=states[g.level]..' / '..sub end
        items[#items+1]={id='plugin/'..g.name,title=g.name,sub=sub,state=states[g.level],
            detail=detail(g,report)}
    end
    return items,heading(report),'No native plugins reported by DFHack.'
end
