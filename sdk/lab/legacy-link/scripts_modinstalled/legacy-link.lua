-- Standalone adapter for two reviewed fixtures. Not a general script runner.
--@ module=true
local ID = 'legacy_link'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or aw.SCRIPT_INFO_API~=1 then
    if dfhack_flags.module then return end
    qerror('Requires AnvilWeave 1.48 or later in 1.x')
end
aw.register(ID, {
    version='1.0.1',
    requires={anvilweave='^1.48.0'},
})

-- Pin each reviewed file. Never take an arbitrary command from a caller.
local targets={
    lamp={id='legacy_lamp',name='legacy-lamp',control=true,
        sha256='14b73d82e0eec8928dd9ccec9966b56f4e701e945b343ffb2ed3a614114f1f5f'},
    bell={id='legacy_bell',name='legacy-bell',control=false,
        sha256='f87a94574c13992051f8f1ba6bacd458f5fc3ad8fc8c52afee6b632b444119da'},
}
local resource='compat.legacy_lamp'
-- DFHack reuses the script environment across console commands.
link_session=link_session or {}
local state=link_session
local function inspect(t)
    local row,why=aw.scriptInfo(t.id,t.name)
    if not row then return nil,why end
    if row.id~=t.id or row.name~=t.name or row.scope~='installed' then return nil,'wrong_entry' end
    if row.state~='external' or row.legacy or row.other_source then return nil,'already_linked' end
    if row.version~='1.0.0' or row.numeric_version~=1000 then return nil,'unsupported_version' end
    if row.sha256~=t.sha256 then return nil,'different_file' end
    row.control=t.control
    return row
end
local function forget()
    local change=state.change
    state.change=nil
    if change and change.session==aw.lifecycle().session then
        change.client:release(resource)
    end
end
local function read(t)
    -- Loading a module may execute top-level code. Only a specifically
    -- requested, reviewed, module-capable script reaches this function.
    local lamp=reqscript(t.name)
    if type(lamp)~='table' or type(lamp.isEnabled)~='function' or type(lamp.getManager)~='function' then
        return nil,'missing_interface'
    end
    if lamp.getManager()~=nil then return nil,'other_manager' end
    local enabled=lamp.isEnabled()
    if type(enabled)~='boolean' then return nil,'invalid_state' end
    return enabled
end
local function control(t,row,action)
    if not aw.check(ID) then return nil,'adapter_blocked' end
    -- The profile rejects unknown raw build strings. This adapter also
    -- limits itself to the two releases it has actually exercised.
    local profile=aw.probe{profile='fortress-lua'}
    local h=profile.host
    if not profile.ok or h.platform~='windows' or h.df~='53.17' or
        (h.dfhack~='53.17-r1' and h.dfhack~='53.17-r2') then return nil,'unsupported_host' end
    if not aw.isFortressLoaded() or not row.world then return nil,'no_fortress' end
    local session=aw.lifecycle().session
    local change=state.change
    if change and change.session~=session then change=nil;state.change=nil end
    local m=aw.mod(ID)
    local owner=m:holder(resource)
    if owner and owner~=ID then return nil,'other_manager' end
    if change and owner~=ID then return nil,'ownership_lost' end
    if action=='restore' and not change then return nil,'no_change' end
    local before,why=read(t)
    if before==nil then return nil,why end
    if change and before~=change.applied then return nil,'state_changed' end
    row.enabled,row.restorable=before,change~=nil
    if action=='status' then return row end
    local desired=action=='enable'
    if action=='restore' then desired=change.original end
    if before==desired then return row end
    if type(dfhack.enable_script)~='function' then return nil,'missing_interface' end
    if not change then
        change={session=session,original=before,client=m}
        local withdrawing=false
        local held=m:claim(resource,0,{
            release=function(_,_,reason)
                -- No target writes during handoff. Schedule before detaching so
                -- a timer failure leaves the original restoration record intact.
                if state.change~=change then return end
                if reason=='preempted' then
                    m:after('withdraw',1,'frames',function()
                        if withdrawing and not state.change then m:release(resource) end
                    end)
                    withdrawing=true
                end
                state.change=nil
            end,
            rollback=function()
                -- A later holder may veto the entire multi-resource handoff.
                if withdrawing and not state.change then state.change=change end
                withdrawing=false
            end,
        })
        if not held then m:release(resource);return nil,'other_manager' end
        state.change=change
    end
    -- Recheck both the selected file and live state after any callbacks.
    local current,reason=inspect(t)
    if not current then return nil,reason end
    local now,code=read(t)
    if now~=before then return nil,code or 'state_changed' end
    if state.change~=change or not m:owns(resource) or session~=aw.lifecycle().session then
        return nil,'ownership_lost'
    end
    -- A failed call may have changed the target. Do not retry or undo blindly.
    local sent,result=pcall(dfhack.enable_script,t.name,desired)
    local verified,err=inspect(t)
    if not verified then return nil,err end
    local after,problem=read(t)
    if after==nil then return nil,problem end
    if not sent or result==false or after~=desired then return nil,'unverified' end
    if state.change~=change or not m:owns(resource) or session~=aw.lifecycle().session then
        return nil,'ownership_lost'
    end
    change.applied=after
    if after==change.original then forget() end
    row.enabled,row.restorable=after,state.change~=nil
    return row
end

function run(which,action,confirmation)
    local t=targets[which]
    if not t or state.busy then return nil,t and 'busy' or 'invalid_target' end
    action=action or 'inspect'
    local write=action=='enable' or action=='disable' or action=='restore'
    if not write and action~='inspect' and action~='status' then return nil,'invalid_action' end
    if write and confirmation~='confirm' then return nil,'confirmation_required' end
    if not write and confirmation~=nil then return nil,'invalid_action' end
    state.busy=true
    local success,row,why=pcall(function()
        local r,reason=inspect(t)
        if not r or action=='inspect' then return r,reason end
        if not t.control then
            if write then return nil,'diagnostic_only' end
            return r
        end
        return control(t,r,action)
    end)
    if t.control and (not success or not row) then pcall(forget) end
    state.busy=nil
    if not success then return nil,'target_error' end
    return row,why
end

if dfhack_flags.module then return end
local which,action,confirmation,extra=...
if not which or extra then
    print('legacy-link lamp|bell [inspect|status|enable|disable|restore] [confirm]')
    return
end
local row,why=run(which,action,confirmation)
if not row then
    print('legacy-link stopped  '..why..'  Check the target status before any new action.')
elseif row.enabled~=nil then
    print(('%s enabled=%s restore=%s'):format(row.name,row.enabled,row.restorable))
else
    print(('%s %s  %s'):format(row.name,row.version,row.control and 'reviewed  /  status available' or 'diagnostic only'))
end
