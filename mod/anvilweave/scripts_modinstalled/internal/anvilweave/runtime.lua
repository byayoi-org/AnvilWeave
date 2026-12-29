-- Map-scoped clients. Shared callbacks are attached through host adapters.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_site=reqscript('internal/anvilweave/host-site')
local host_events=reqscript('internal/anvilweave/host-events')
local host_api=reqscript('internal/anvilweave/hosts')
local references=reqscript('internal/anvilweave/object-refs')
local host_ui=reqscript('internal/anvilweave/host-ui')
local viewport=reqscript('internal/anvilweave/viewport')

local data = reqscript('internal/anvilweave/data')
local storage = reqscript('internal/anvilweave/storage')
local stats = reqscript('internal/anvilweave/stats')
local effects = reqscript('internal/anvilweave/effects')
local registry = reqscript('internal/anvilweave/registry')
local settings = reqscript('internal/anvilweave/settings')
local panels = reqscript('internal/anvilweave/panels')
local controls = reqscript('internal/anvilweave/controls')
local production = reqscript('internal/anvilweave/production')
local behavior = reqscript('internal/anvilweave/behavior')
local world = reqscript('internal/anvilweave/world')
local inventory = reqscript('internal/anvilweave/inventory')
local workshops = reqscript('internal/anvilweave/workshops')
local jobflow = reqscript('internal/anvilweave/jobs')
local terrain = reqscript('internal/anvilweave/terrain')
local agriculture = reqscript('internal/anvilweave/agriculture')
local copy_snapshot = reqscript('internal/anvilweave/queries').copySnapshot
local features = reqscript('internal/anvilweave/features')
local profiler = reqscript('internal/anvilweave/profiler').new()
local journal = reqscript('internal/anvilweave/journal').new()
-- DFHack reuses the script environment when editing in place. Retire old hooks
-- while the functions in that environment still refer to the previous session.
if rawget(_ENV, 'shutdown') then shutdown() end

local tag = 'anvilweave'
local jobs = 'job.completed'
local native = {
    ['unit.death'] = 'unit.death',
    ['item.created'] = 'item.created',
    ['building.changed'] = 'building.changed',
    ['job.completed'] = jobs,
    ['item.consumed'] = jobs,
    ['unit.work.complete'] = jobs,
    ['production.completed'] = jobs,
    ['reaction.product'] = 'reaction.product',
}
for event in pairs(jobflow.events) do native[event]=jobs end
native['crop.harvested'],native['crop.removed'],native['plant.change']=jobs,jobs,jobs
local detach_native = {}
local listeners = {['map.paused']={}, ['map.unpaused']={},
    ['interaction.start']={},['interaction.end']={}}
for event in pairs(native) do listeners[event] = {} end
for event in pairs(behavior.events) do listeners[event] = {} end
for event in pairs(world.events) do listeners[event] = {} end
for event in pairs(inventory.events) do listeners[event] = {} end
for event in pairs(workshops.events) do listeners[event] = {} end
listeners['tile.change']={}
for event in pairs(agriculture.events) do listeners[event]={} end
local observer,calendar,warehouse,facilities,orders,land,farms
local network=reqscript('internal/anvilweave/relationships').new()
local personalities=reqscript('internal/anvilweave/personality').new()
local skills=reqscript('internal/anvilweave/skills')
local careers=skills.new()
local memories=reqscript('internal/anvilweave/memory').new()
local snapshots = {}
local clients = {}
local clearing = {}
local lifecycle
local Client = {}
Client.__index = Client

local function name(s)
    assert(type(s) == 'string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'AnvilWeave: invalid id or key (use letters, numbers, _, . or -)')
    return s
end

function ready()
    return host_api.in_fortress()
end

local function current(client,read_only)
    assert(ready() and clients[client.id] == client and (read_only or not clearing[client]),
        'AnvilWeave: inactive fortress session')
end

-- Observe an already-open legacy handle without opening a new client.
function has_client(id)
    return clients[id]~=nil
end

function open(id)
    name(id)
    assert(ready(), 'AnvilWeave: load a fortress first')
    assert(registry.allowed(id))
    lifecycle:allow(id)
    assert(not clearing[clients[id]], 'AnvilWeave: client is being cleared')
    if not clients[id] then
        clients[id] = setmetatable({id=id, timers={}, tabs={}, buttons={}, features={}, options={},
            controls={},control_order=0}, Client)
    end
    return clients[id]
end

local notices=reqscript('internal/anvilweave/notifications').new(ready,name)
local locale=reqscript('internal/anvilweave/localization')

function language()
    return ready() and locale.language() or 'en'
end

function set_language(tag)
    assert(ready(),'AnvilWeave: load a fortress first')
    return locale.choose(tag)
end

function languages(scope,tag)
    assert(ready(),'AnvilWeave: load a fortress first')
    if scope~=nil then name(scope) end
    return locale.snapshot(registry.locale_index(),scope,tag)
end

function Client:t(key,vars,tag,provider)
    current(self)
    if provider~=nil then assert(registry.resource_access(self.id,name(provider))) end
    return locale.render(registry.locale_index(),self,key,vars,tag,provider)
end

function Client:notify(text,options)
    current(self)
    return notices:notify(self,text,options)
end

function Client:notifications(filter)
    current(self)
    return notices:snapshot(self.id,filter)
end

function Client:readNotification(id)
    current(self)
    return notices:read(id,self.id)
end

function Client:clearNotifications()
    current(self)
    return notices:clear(self)
end

function notifications(owner,filter)
    assert(ready(),'AnvilWeave: load a fortress first')
    return notices:snapshot(owner,filter)
end

function locate_notification(id)
    assert(ready(),'AnvilWeave: load a fortress first')
    return notices:locate(id)
end

function read_notification(id)
    assert(ready(),'AnvilWeave: load a fortress first')
    return notices:read(id)
end

function mute_notifications(owner,on)
    assert(ready(),'AnvilWeave: load a fortress first')
    notices:mute(owner,on)
end

function Client:log(message)
    local s=tostring(message)
    if clients[self.id]==self then journal:log(self.id,'info',s) end
    print(('[AnvilWeave/%s] %s'):format(self.id,s))
end

function Client:logAt(level,message)
    current(self)
    local s=tostring(message)
    journal:log(self.id,level,s)
    print(('[AnvilWeave/%s] [%s] %s'):format(self.id,level:upper(),s))
end

function Client:watch(key,value)
    current(self)
    return journal:watch(self.id,name(key),value)
end

function Client:unwatch(key)
    current(self)
    return journal:unwatch(self.id,name(key))
end

function debug_snapshot(scope,opts)
    assert(ready(),'AnvilWeave: load a fortress first')
    if scope~=nil then name(scope) end
    return journal:snapshot(scope,opts)
end

function debug_state()
    return journal.revision,journal.tracing
end

function set_trace(enabled,scope)
    assert(ready(),'AnvilWeave: load a fortress first')
    if scope~=nil then name(scope) end
    return journal:set_trace(enabled,scope)
end

local function path(client, key)
    current(client)
    return tag..'/'..client.id..'/'..name(key)
end

function Client:get(key, default)
    return data.read(path(self, key), default, registry.record(self.id,key))
end

function Client:set(key, value)
    data.write(path(self, key), value, registry.record(self.id,key))
end

function Client:delete(key)
    return data.delete(path(self,key),registry.record(self.id,key))
end

function Client:previewData(key)
    return data.read(path(self,key),nil,registry.record(self.id,key),'preview')
end

function Client:recoverData(key,apply)
    assert(apply==nil or type(apply)=='boolean','expected boolean apply flag')
    return data.read(path(self,key),nil,registry.record(self.id,key),apply and 'recover' or 'preview_recovery')
end

function Client:previewConfig()
    current(self)
    return settings.preview(self.id,registry.schema(self.id))
end

function Client:recoverConfig(apply)
    current(self)
    return settings.recover(self.id,registry.schema(self.id),apply)
end

function Client:config(key)
    current(self)
    return settings.get(self.id, registry.schema(self.id), key)
end

function Client:configure(patch)
    current(self)
    return settings.update(self.id, registry.schema(self.id), patch)
end

function Client:resetConfig(key)
    current(self)
    return settings.reset(self.id, registry.schema(self.id), key)
end

function Client:importConfig(values)
    current(self)
    return settings.import(self.id, registry.schema(self.id), values)
end

function Client:canUse(key)
    current(self)
    return registry.capability(self.id,name(key))
end

-- Route before invoking user code. A failure inside the selected path must
-- never run a second path that could repeat its side effects.
function Client:withFeature(key,primary,fallback)
    assert(type(primary)=='function' and (fallback==nil or type(fallback)=='function'),
        'expected feature callbacks')
    local ok,reason=self:canUse(key)
    if ok then return primary(self) end
    if fallback then return fallback(self,reason) end
    return nil,reason
end

function Client:feature(key, label, reader, writer)
    current(self)
    features.define(self, name(key), label, reader, writer)
end

function Client:option(key, field, reader, writer)
    current(self)
    assert(type(field)=='table', 'expected an option definition')
    features.option(self,name(key),field,reader,writer)
end

function Client:optionValue(key)
    current(self)
    return features.run(self,name(key),nil,nil,'options')
end

function Client:setOption(key, value)
    current(self)
    assert(value~=nil, 'missing option value')
    return features.run(self,name(key),value,nil,'options')
end

function Client:resetOption(key)
    current(self)
    local entry=assert(self.options[name(key)], 'unknown option '..key)
    return features.run(self,key,entry.field.default,entry,'options')
end

function Client:removeOption(key)
    current(self)
    local existed = self.options[name(key)]~=nil
    self.options[key]=nil
    return existed
end

function option_list(scope)
    assert(ready(), 'AnvilWeave: load a fortress first')
    if scope~=nil then name(scope) end
    return features.list(clients,'options',scope)
end

function set_option(row, value)
    local client = assert(clients[row.owner], 'client no longer active')
    current(client)
    assert(row.entry and not row.error and value~=nil, 'invalid option selection')
    return features.run(client,row.key,value,row.entry,'options',row.value)
end

function has_options(id)
    return clients[id] and next(clients[id].options)~=nil
end

function Client:enabled(key)
    current(self)
    return features.run(self, name(key))
end

function Client:setEnabled(key, enabled)
    current(self)
    assert(type(enabled)=='boolean', 'expected a boolean feature state')
    return features.run(self, name(key), enabled)
end

function Client:removeFeature(key)
    current(self)
    local existed = self.features[name(key)]~=nil
    self.features[key] = nil
    return existed
end

function feature_list()
    assert(ready(), 'AnvilWeave: load a fortress first')
    return features.list(clients)
end

function set_feature(row, enabled)
    local client = assert(clients[row.owner], 'client no longer active')
    current(client)
    assert(type(enabled)=='boolean' and row.entry, 'invalid feature selection')
    return features.run(client, row.key, enabled, row.entry)
end

function Client:tab(key, spec)
    current(self)
    self.tabs[name(key)] = panels.tab(key, spec)
end

function Client:removeTab(key)
    current(self)
    local existed = self.tabs[name(key)] ~= nil
    self.tabs[key] = nil
    return existed
end

function Client:button(key, label, action, help, page)
    current(self)
    local entry=panels.button(label,action,help)
    if page~=nil then
        controls.check_button(label,help)
        entry.page=name(page)
    end
    self.buttons[name(key)] = entry
    self.control_revision=(self.control_revision or 0)+1
end

function Client:removeButton(key)
    current(self)
    local existed = self.buttons[name(key)] ~= nil
    self.buttons[key] = nil
    if existed then self.control_revision=(self.control_revision or 0)+1 end
    return existed
end

function Client:showTab(key)
    current(self)
    return reqscript('internal/anvilweave/manager').show(self.id..'/'..(key or '@actions'))
end

function Client:openSettings(key)
    current(self)
    if key~=nil then name(key) end
    return reqscript('internal/anvilweave/manager').show('settings', self.id, key)
end

function Client:window(title, text)
    current(self)
    assert(type(title)=='string' and type(text)=='string', 'expected a title and message')
    return locale.window(self,title,text)
end

-- A session tab shadows a declarative tab of the same owner/key until removed.
function tabs()
    if not ready() then return {} end
    local by_id, out = {}, {}
    local function collect(owner, key, spec)
        local t = panels.tab(key, spec)
        t.id, t.owner, t.key = owner..'/'..key, owner, key
        by_id[t.id] = t
    end
    for _, row in ipairs(registry.diagnose()) do
        if row.ok then
            for key, spec in pairs(registry.schema(row.id).ui or {}) do collect(row.id, key, spec) end
        end
    end
    for id, client in pairs(clients) do
        for key, spec in pairs(client.tabs) do collect(id, key, spec) end
        if next(client.buttons) then
            local keys, buttons = {}, {}
            for key in pairs(client.buttons) do keys[#keys+1] = key end
            table.sort(keys)
            for _, key in ipairs(keys) do
                local b = client.buttons[key]
                if not b.page then buttons[#buttons+1] = panels.button(b.label, b.action, b.help) end
            end
            if #buttons>0 then
                out[#out+1] = {id=id..'/@actions', owner=id, key='@actions', title=id, buttons=buttons}
            end
        end
    end
    for _, tab in pairs(by_id) do out[#out+1] = tab end
    table.sort(out, function(a,b) return a.id < b.id end)
    return out
end

function activate(id, index, expected)
    for _, tab in ipairs(tabs()) do
        if tab.id == id then
            local button = assert(tab.buttons[index], 'button no longer available')
            assert(not expected or expected == button.action, 'button changed, refresh the panel')
            return button.action(open(tab.owner))
        end
    end
    error('tab no longer available: '..tostring(id))
end

function Client:objectRef(kind,id)
    current(self)
    return references.capture(self,kind,id)
end

function Client:resolveRef(ref)
    current(self)
    return references.resolve(self,ref)
end

function Client:unit(id)
    current(self)
    return host_api.find_unit(stats.unit_id(id))
end

function Client:selected()
    current(self)
    return host_units.selected()
end

function Client:citizens()
    current(self)
    return host_api.citizens()
end

function Client:unitState(target)
    current(self)
    return observer:state(stats.unit_id(target))
end

function Client:unitsWithState(which)
    current(self)
    return observer:list(which)
end

function Client:distance(first,second)
    current(self)
    return observer.space:distance(first,second)
end

function Client:nearbyUnits(target,radius,opts)
    current(self)
    return observer.space:units(target,radius,opts)
end

function Client:nearbyBuildings(target,radius,opts)
    current(self)
    return observer.space:buildings(target,radius,opts)
end

function Client:zonesAt(target)
    current(self)
    return observer.space:zones(target,false)
end

function Client:roomsAt(target)
    current(self)
    return observer.space:zones(target,true)
end

function Client:sharedRoom(first,second,radius)
    current(self)
    return observer.space:sharedRoom(first,second,radius)
end

function surroundings(id,radius)
    assert(ready(),'AnvilWeave: load a fortress first')
    local space=observer.space
    local state=assert(observer:state(stats.unit_id(id)),'citizen unavailable')
    return {position=state.position,units=space:units(id,radius),
        zones=space:zones(id),buildings=space:buildings(id,radius,{limit=12})}
end

function Client:relationship(first,second)
    current(self)
    return network:pair(stats.unit_id(first),stats.unit_id(second))
end

function Client:hasRelationship(first,second,kind)
    current(self)
    return network:has(stats.unit_id(first),stats.unit_id(second),kind)
end

function Client:relationships(target,kind)
    current(self)
    return network:list(stats.unit_id(target),kind)
end

function Client:recentContacts(target,window)
    current(self)
    return network:list(stats.unit_id(target),'recent',window)
end

function relationships(id,kind)
    assert(ready(), 'AnvilWeave: load a fortress first')
    return network:list(stats.unit_id(id),kind)
end

function Client:remember(target,kind,options)
    current(self)
    return memories:add(self.id,target,kind,options)
end

function Client:memories(target,options)
    current(self)
    return memories:query(target,options)
end

function Client:lastMemory(target,kind,options)
    current(self)
    assert(kind~=nil,'expected a memory kind')
    return memories:query(target,options,kind)[1]
end

function Client:forgetMemories(target,kind)
    current(self)
    return memories:forget(self.id,target,kind)
end

function memory_list(id,options)
    assert(ready(),'AnvilWeave: load a fortress first')
    return memories:query(id,options)
end

function Client:stress(target)
    current(self)
    return observer:stress(stats.unit_id(target))
end

function Client:profession(target)
    current(self)
    return careers:profession(target)
end
function Client:skills(target)
    current(self)
    return careers:skills(target)
end
function Client:skill(target,key)
    current(self)
    return careers:skill(target,key)
end
function Client:bestSkill(target)
    local rows=self:skills(target)
    return rows and rows[1]
end
function Client:skillGap(first,second,key)
    current(self)
    local a,b=careers:skill(first,key),careers:skill(second,key)
    if a and b then return a.level-b.level,a,b end
end
function Client:jobSkill(job)
    current(self)
    return skills.job_skill(job)
end
function Client:workersFor(key,limit)
    current(self)
    return careers:workers(key,limit)
end
function citizen_skills(id)
    assert(ready(),'AnvilWeave: load a fortress first')
    return assert(careers:profession(id),'profession unavailable'),careers:skills(id)
end

function Client:personality(target,keys)
    current(self)
    return personalities:personality(target,keys)
end

function Client:trait(target,token)
    current(self)
    return personalities:trait(target,token)
end

function Client:preferences(target,kind)
    current(self)
    return personalities:preferences(target,kind)
end

function Client:interests(target)
    current(self)
    return personalities:preferences(target,nil,true)
end

function Client:likes(target,kind,token)
    current(self)
    return personalities:matches(target,kind,token,'like')
end

function Client:dislikes(target,kind,token)
    current(self)
    return personalities:matches(target,kind,token,'dislike')
end

function citizen_profile(id)
    assert(ready(),'AnvilWeave: load a fortress first')
    return assert(personalities:personality(id),'personality unavailable'),personalities:preferences(id)
end

function Client:needs(target)
    current(self)
    return observer:needs(stats.unit_id(target))
end

function Client:need(target,key)
    current(self)
    return observer:need(stats.unit_id(target),key)
end

function citizen_needs(id)
    assert(ready(),'AnvilWeave: load a fortress first')
    return assert(observer:needs(stats.unit_id(id)),'citizen unavailable')
end

function Client:latestEmotion(target)
    current(self)
    return observer:emotion(stats.unit_id(target))
end

function latest_emotion(id)
    assert(ready(), 'AnvilWeave: load a fortress first')
    return observer:emotion(id)
end

for method,kind in pairs{isMoving='moving',isWorking='working',isTalking='talking',
        isSocializing='socializing',isEating='eating',isDrinking='drinking',
        isSleeping='sleeping',isResting='resting'} do
    Client[method] = function(self,target)
        current(self)
        return observer:matches(stats.unit_id(target),kind)
    end
end

function behavior_status()
    assert(ready(), 'AnvilWeave: load a fortress first')
    return observer:status()
end

function citizen_states()
    assert(ready(), 'AnvilWeave: load a fortress first')
    return observer:list()
end

-- Defer loading to the first fortress query. Resolving a script path for each
-- item is costly, and DFHack refreshes module environments in place.
local function expose(module, methods)
    local api
    for _, method in ipairs(methods) do
        Client[method] = function(self, ...)
            current(self)
            api = api or reqscript('internal/anvilweave/'..module)
            return api[method](...)
        end
    end
end
expose('stock', {'item','selectedItem','material','itemInfo','items','countItems'})
expose('buildings', {'building','selectedBuilding','buildingAt','buildingInfo','buildings','jobBuilding',
    'buildingTiles','buildingContains','buildingItemIds'})

function Client:stat(target, attr)
    current(self)
    return effects.inspect(target, attr)
end

function Client:preview(target, attr, key, opts)
    current(self)
    return effects.inspect(target, attr, self.id, name(key), opts)
end

function Client:buff(target, attr, key, opts)
    current(self)
    local _, result = effects.apply({stats.unit_id(target)}, attr, self.id, name(key), opts)
    return result
end

function Client:buffMany(targets, attr, key, opts)
    current(self)
    local count = effects.apply(targets, attr, self.id, name(key), opts)
    return count
end

function Client:unbuff(target, attr, key)
    current(self)
    return effects.remove(self.id, target, attr, name(key))
end

function Client:clearBuffs()
    current(self)
    return effects.purge(self.id)
end

function buffs(id)
    assert(ready(), 'AnvilWeave: load a fortress first')
    if not id then return effects.list() end
    local count, pending = effects.purge(id == '--all' and '*' or name(id))
    print(('Removed %d modifiers. Pending restorations: %d.'):format(count, pending))
end

local function failed(entry,reason,epoch,session,source,frame)
    local readable,message=pcall(tostring,reason)
    local result=readable and message or 'unprintable callback error'
    if session==journal.epoch then journal:failure(entry,source,result,frame) end
    if epoch==profiler.epoch then profiler:failure(entry,result) end
    -- A render fault stops one layer. Restarting its owner could re-arm a
    -- broken callback every frame and tear down unrelated subscriptions.
    if not entry.is_render and not entry.is_input then lifecycle:fault(entry,result) end
    local status=entry.retry and 'failed' or 'stopped'
    dfhack.printerr(('[AnvilWeave/%s] %s %s: %s'):format(entry.owner.id, entry.label, status, result))
    return result
end

local function invoke(entry, ...)
    local epoch = profiler.epoch
    local session=journal.epoch
    local source=entry.bus and select(2,...) or nil
    local frame=journal.tracing and journal:begin(entry,source)
    local ok, result
    if profiler.active then
        ok, result = profiler:measure(entry, ...)
    else
        ok, result = xpcall(entry.fn, debug.traceback, ...)
    end
    if frame and session==journal.epoch then journal:finish(frame,ok) end
    if not ok then result=failed(entry,result,epoch,session,source,frame) end
    return ok, result
end

local messaging = reqscript('internal/anvilweave/bus')
local bus = messaging.new(name, invoke, journal)
local interop=reqscript('internal/anvilweave/interop').new(name,invoke,
    function() return lifecycle and lifecycle.busy end,
    function(id) return lifecycle:published(id) end)
settings.on_commit=function(id,values) interop:configured(id,values) end
local transfers=reqscript('internal/anvilweave/delivery').new(ready)
local remote=reqscript('internal/anvilweave/remote').new(transfers)
local messages=reqscript('internal/anvilweave/messages').new(function(client)
    return remote:context(client)
end,invoke)
function fortress_identity() return transfers:identity() end
function delivery_lines(owner,op) return transfers:lines(owner,op) end
local delivery = reqscript('internal/anvilweave/dispatch')
local events = delivery.new(ready,bus,name,journal)
local synchronous = reqscript('internal/anvilweave/synchronous')
local resources = reqscript('internal/anvilweave/claims').new(name, dfhack.printerr,synchronous.call)
local military=reqscript('internal/anvilweave/military').new(function(client)
    if not ready() or not host_site.loaded() then return 'no_fortress' end
    if clients[client.id]~=client or clearing[client] then return 'stale_session' end
    if not registry.check(client.id) then return 'not_registered' end
end,fortress_identity,resources)

function Client:militaryCapabilities()
    return military:capabilities(self)
end

function Client:squadRoster()
    return military:roster(self)
end

function Client:planExpedition(id,revision)
    return military:plan(self,id,revision)
end

function Client:planExpeditions(selections)
    return military:batch(self,selections)
end

function Client:observeExpedition(id,baseline)
    return military:observe(self,id,baseline)
end

local renderer=reqscript('internal/anvilweave/render').new(ready,name,invoke,resources)

function Client:viewport()
    current(self)
    return viewport.read()
end

function Client:mapToScreen(pos)
    current(self)
    return viewport.project(viewport.read(),pos)
end

function Client:screenToMap(x,y)
    current(self)
    return viewport.unproject(viewport.read(),x,y)
end

local sounds=reqscript('internal/anvilweave/audio').new(name)

local packs=reqscript('internal/anvilweave/packs').new(renderer,sounds)

local preview
function close_pack_preview()
    if preview then preview:close() end
end

function preview_pack(path,source,revision)
    assert(ready() and not renderer.drawing,'Open Packs in a fortress.')
    local index=registry.pack_index()
    assert(not revision or revision==index.revision,'Pack list changed. Refresh Packs.')
    preview=preview or reqscript('internal/anvilweave/pack-preview').new(renderer,sounds)
    return preview:start(index,path,source)
end

function draw_pack_preview(dc,width,height)
    if preview then preview:draw(dc,width,height) end
end

function change_pack(action,key,value,revision)
    assert(ready() and not renderer.drawing,'Change packs in a fortress outside rendering.')
    check_registration()
    local before,after=registry.change_pack(action,key,value,revision)
    close_pack_preview()
    local changed,failed=packs:refresh(before,after)
    return true,changed,failed
end

function resource_bindings(id)
    return packs:bindings(id)
end

function resource_status(id)
    if id~=nil then name(id) end
    return packs:report(registry.resource_index(),registry.locale_index(),id)
end

function Client:useResources(provider)
    current(self)
    storage.writable()
    assert(not renderer.drawing,'bind resources outside render callbacks')
    if provider==nil then provider=self.id end
    local ok,why=registry.resource_access(self.id,name(provider))
    if not ok then return nil,why end
    local plan=registry.resource_index().targets[provider]
    if not plan then return nil,'no_resources' end
    return packs:use(self,provider,plan)
end

function Client:releaseResources(provider)
    current(self)
    storage.writable()
    assert(not renderer.drawing,'release resources outside render callbacks')
    if provider==nil then provider=self.id end
    return packs:release(self,name(provider))
end

local function media_origin(id)
    local declared=registry.script_origin(id)
    if declared then return declared end
    local level=3
    while true do
        local info=debug.getinfo(level,'S')
        if not info then return nil end
        if info.what~='C' then return info.source end
        level=level+1
    end
end

local function audio(client)
    current(client)
    storage.writable()
    assert(not renderer.drawing,'control sounds outside render callbacks')
    return sounds
end

function Client:registerSound(key,path,opts)
    return audio(self):register(self,media_origin(self.id),key,path,opts)
end

function Client:playSound(key,opts)
    return audio(self):play(self,key,opts)
end

function Client:stopSound(key)
    return audio(self):stop(self,key)
end

function Client:setSoundVolume(volume)
    return audio(self):volume(self,volume)
end

function Client:removeSound(key)
    return audio(self):remove(self,key)
end

function audio_status(id)
    return sounds:report(id)
end

function Client:registerImage(key,path,opts)
    current(self)
    storage.writable()
    assert(not renderer.drawing,'register images outside render callbacks')
    return renderer.assets:register(self,media_origin(self.id),key,path,opts,renderer.timeline:needs_fade(self,key))
end

function Client:removeImage(key)
    current(self)
    storage.writable()
    assert(not renderer.drawing,'remove images outside render callbacks')
    return renderer.assets:remove(self,key)
end

function asset_status(id)
    return renderer.assets:report(id)
end

local function timeline(client)
    current(client)
    storage.writable()
    assert(not renderer.drawing,'control animations outside render callbacks')
    return renderer.timeline
end

function Client:playAnimation(key,opts)
    local t=timeline(self)
    if opts==nil or type(opts)=='table' and not getmetatable(opts) and opts.image==nil then
        return packs:play(self,name(key),opts)
    end
    return t:play(self,key,opts)
end

function Client:pauseAnimation(key)
    return timeline(self):control(self,key,'pause')
end

function Client:resumeAnimation(key)
    return timeline(self):control(self,key,'resume')
end

function Client:seekAnimation(key,elapsed)
    return timeline(self):control(self,key,'seek',elapsed)
end

function Client:stopAnimation(key)
    return timeline(self):control(self,key,'stop')
end

function animation_status(id)
    return renderer.timeline:report(id)
end

function Client:onRender(key,fn,opts)
    current(self)
    return renderer:add(self,key,fn,opts)
end

function Client:offRender(key)
    current(self)
    return renderer:remove(self,key)
end

function Client:openWindow(key,opts)
    current(self)
    storage.writable()
    return renderer:open_window(self,key,opts)
end

function Client:closeWindow(key)
    current(self)
    return renderer:close_window(self,key)
end

function Client:focusWindow(key)
    current(self)
    return renderer:focus_window(self,key)
end

function Client:selectWindowTab(key,tab)
    current(self)
    return renderer:select_tab(self,key,tab)
end

function Client:resetWindow(key)
    current(self)
    storage.writable()
    return renderer:reset_window(self,key)
end

function window_status(id)
    return renderer:window_status(id)
end

function Client:closeWindows()
    current(self)
    return host_ui.close(self)
end

function Client:activateInput(layer,key)
    current(self)
    return renderer.input:activate(self,layer,key)
end

function Client:blurInput()
    current(self)
    return renderer.input:blur(self)
end

function input_status(id)
    return renderer.input:report(id)
end

function render_status(id)
    return renderer:report(id)
end

local scheduler = reqscript('internal/anvilweave/scheduler').new(ready,invoke)
local queries = reqscript('internal/anvilweave/queries').new(scheduler)
local shortcuts = reqscript('internal/anvilweave/hotkeys').new(name,invoke)

function Client:slider(key,label,min,max,opts)
    current(self)
    return controls.define(self,'slider',key,label,opts,min,max)
end

function Client:toggle(key,label,opts)
    current(self)
    return controls.define(self,'toggle',key,label,opts)
end

function Client:dropdown(key,label,choices,opts)
    current(self)
    return controls.define(self,'dropdown',key,label,opts,choices)
end

function Client:progress(key,label,value,total,opts)
    current(self)
    controls.define(self,'progress',key,label,opts,value,total)
end

function Client:status(key,label,text,level,opts)
    current(self)
    controls.define(self,'status',key,label,opts,text,level)
end

function Client:list(key,label,rows,action,opts)
    current(self)
    controls.define(self,'list',key,label,opts,rows,action)
end

function Client:controlValue(key)
    current(self)
    return controls.value(self,key)
end

function Client:setControl(key,value)
    current(self)
    return controls.change(self,key,value,false,invoke)
end

function Client:resetControl(key)
    current(self)
    return controls.change(self,key,nil,true,invoke)
end

function Client:removeControl(key)
    current(self)
    storage.writable()
    local existed=self.controls[name(key)]~=nil
    self.controls[key]=nil
    if existed then self.control_revision=(self.control_revision or 0)+1 end
    return existed
end

function Client:showHud(page,opts)
    current(self)
    return renderer:show_hud(self,name(page==nil and 'General' or page),opts)
end

function Client:hideHud(page)
    current(self)
    return renderer:hide_hud(self,name(page==nil and 'General' or page))
end

function hud_status(id)
    return renderer:hud_status(id)
end

function Client:showPanel(page)
    current(self)
    if page~=nil then name(page) end
    return reqscript('internal/anvilweave/manager').open_panel(self.id,page)
end

function panel_index()
    assert(ready(),'AnvilWeave: load a fortress first')
    return controls.index(clients)
end

function panel_content(owner,state,query)
    assert(ready(),'AnvilWeave: load a fortress first')
    return controls.content(clients,owner,state,query)
end

function set_control(item,value,reset)
    local client=assert(clients[item.owner],'Panel no longer available')
    current(client)
    return controls.change(client,item.key,value,reset,invoke,item)
end

function run_control(item)
    local client=assert(clients[item.owner],'Panel no longer available')
    current(client)
    return controls.run(client,item,invoke)
end

function Client:hotkey(key,combo,fn,opts)
    current(self)
    storage.writable()
    return shortcuts:register(self,key,combo,fn,opts)
end

function Client:removeHotkey(key)
    current(self)
    storage.writable()
    return shortcuts:remove(self,name(key))
end

function Client:hotkeys()
    current(self)
    return shortcuts:report(self.id)
end

function hotkeys(owner,refresh)
    assert(ready(),'AnvilWeave: load a fortress first')
    if refresh then storage.writable() end
    return shortcuts:report(owner,refresh)
end

function set_hotkey(owner,key,value,revision)
    assert(ready(),'AnvilWeave: load a fortress first')
    storage.writable()
    return shortcuts:set(owner,key,value,revision)
end

function dispatch_hotkey(token)
    return ready() and shortcuts:dispatch(token)
end

function Client:cachedCountItems(filter,max_age)
    current(self)
    return queries:count(filter,max_age)
end

function Client:cachedBuildingIds(filter,max_age)
    current(self)
    return queries:buildingIds(filter,max_age)
end

function Client:buildingState(target,max_age)
    local b=self:building(target)
    if b then return copy_snapshot(queries:buildingState(b,max_age)) end
end

function Client:buildingWorkerIds(target)
    local b=self:building(target)
    if b then return copy_snapshot(queries:buildingState(b).worker_ids) end
end

function building_status()
    assert(ready(),'AnvilWeave: load a fortress first')
    return facilities:status()
end

function job_status()
    assert(ready(),'AnvilWeave: load a fortress first')
    return orders:status()
end

function terrain_status(pos)
    assert(ready(),'AnvilWeave: load a fortress first')
    return land:status(pos)
end

function farm_status()
    assert(ready(),'AnvilWeave: load a fortress first')
    return farms:status()
end

function Client:farms()
    current(self)
    return farms:farms()
end

function Client:farm(target)
    current(self)
    return farms:farm(target)
end

function Client:crops(filter)
    current(self)
    return farms:crops(filter)
end

function Client:plantSpecies(species)
    current(self)
    return farms:species(species)
end

function Client:plantingInfo(pos,species)
    current(self)
    return farms:planting(pos,species)
end

function Client:plantAt(pos)
    current(self)
    return farms:at(pos)
end

function Client:plants(area,filter)
    current(self)
    return farms:plants(area,filter)
end

function Client:plantStatus(key)
    current(self)
    return land:info(listeners['plant.change'][self.id..'/'..name(key)])
end

function Client:mapFocus()
    current(self)
    return terrain.focus()
end

function Client:tile(pos)
    current(self)
    return land:tile(pos)
end

function Client:areaAround(pos,radius,z_range)
    current(self)
    return terrain.around(pos,radius,z_range)
end

function Client:tiles(area,filter)
    current(self)
    return land:tiles(area,filter)
end

function Client:areaStatus(key)
    current(self)
    return land:info(listeners['tile.change'][self.id..'/'..name(key)])
end

function Client:jobInfo(id)
    current(self)
    return orders:one(id)
end

function Client:jobs(filter)
    current(self)
    return orders:list(filter)
end

function Client:hauls(filter)
    current(self)
    return orders:list(filter,true)
end

function Client:jobIssues(after)
    current(self)
    return orders:issues(after)
end

function Client:jobHistory(filter)
    current(self)
    return orders:history(filter)
end

function Client:cachedCitizenIds(max_age)
    current(self)
    return queries:citizenIds(max_age)
end

function Client:task(key,step)
    current(self)
    scheduler:add(self,name(key),step)
end

function Client:cancelTask(key)
    current(self)
    return scheduler:cancel(self,name(key))
end

function Client:countItemsAsync(key,filter,done)
    current(self)
    queries:async(self,name(key),filter,done)
end

-- Installed lazily. Unused readers own no timers or map observations.
local simulation
local action_grants={}
local simulation_owner
function action_permission(id,kind,allow)
    if (kind~='locate' and kind~='pause') or type(allow)~='boolean' then return nil,'invalid_permission' end
    local client=clients[id]
    if not ready() or not client or clearing[client] then return nil,'inactive_client' end
    local grants=action_grants[client] or {}
    grants[kind]=allow or nil
    action_grants[client]=next(grants) and grants or nil
    if simulation and not allow then simulation:call(client,'enableActions',{[kind]=false}) end
    return true
end
function camera_permission(id,allow) return action_permission(id,'locate',allow) end
local assignment
function assignment_permission(id,unit_id,burrow_id,desired)
    local client=clients[id]
    if not ready() or not client or clearing[client] then return nil,'inactive_client' end
    assignment=assignment or reqscript('internal/anvilweave/sim-assignment')
    local grants=action_grants[client] or {}
    -- Any fresh confirmation cancels the earlier one and requires opt-in again.
    grants.burrow=nil
    assignment.release(client)
    if simulation then simulation:call(client,'enableActions',{burrow=false}) end
    local ok,err=assignment.permission(client,unit_id,burrow_id,desired)
    if ok and unit_id~=nil then grants.burrow=true end
    action_grants[client]=next(grants) and grants or nil
    return ok,err
end
function work_order_permission(id,a)
    local client=clients[id]
    if not ready() or not client or clearing[client] then return nil,'inactive_client' end
    local grants=action_grants[client] or {}
    grants.order_create,grants.order_condition=nil,nil
    if simulation then simulation:call(client,'enableActions',{order_create=false,order_condition=false}) end
    local ok,err=reqscript('internal/anvilweave/sim-order').permission(client,a)
    if ok and a then grants[a.kind]=true end
    action_grants[client]=next(grants) and grants or nil
    return ok,err
end
local directive
function directive_permission(id,kind,key,old,new,field)
    if kind~='priority' and kind~='order' then return nil,'invalid_permission' end
    local client=clients[id]
    if not ready() or not client or clearing[client] then return nil,'inactive_client' end
    directive=directive or reqscript('internal/anvilweave/sim-directive')
    local grants=action_grants[client] or {}
    grants[kind]=nil
    if simulation then simulation:call(client,'enableActions',{[kind]=false}) end
    local ok,err=directive.permission(client,kind,key,old,new,field)
    if ok and key~=nil then grants[kind]=true end
    action_grants[client]=next(grants) and grants or nil
    return ok,err
end
-- A concurrent preparation may already have spent this frame resolving a
-- script. Synchronous readers never wait. A slow load can hand its result to
-- the next step (or a synchronous caller) without a second DFHack lookup.
local preparing
local function inventory_module(path,frame,start)
    local batch=preparing
    if frame and batch.frame==frame then return nil end
    if batch and batch.pending[path] then
        local reader=batch.pending[path]
        batch.pending[path]=nil
        return reader
    end
    if frame then batch.frame=frame end
    local reader=assert(host_api.inventory_reader(path,frame~=nil))
    if start and (os.clock()-start)*1000>=2 then
        batch.pending[path]=reader
        return false
    end
    return reader
end
local function get_simulation(frame,start)
    if not simulation then
        local module=inventory_module('internal/anvilweave/simulation',frame,start)
        if not module then return module end
        local items,jobs,buildings=jobflow.simulation_adapters()
        simulation=module.new{
            inventory_module=inventory_module,
            item_claims=function(id) return resources:item_owners(id) end,
            item_marker=function() return resources:change_marker('@inventory') end,
            set_item_signal=function(fn) resources.item_signal=fn end,
            created_signal=inventory_created_signal,
            items=items,jobs=jobs,buildings=buildings,units=host_units,ui=host_ui,jobflow=jobflow,
            clock=host_time,site=host_site,hosts=host_api,copy=copy_snapshot,
            invoke=invoke,identity=fortress_identity,workload=workload,
            performance=performance,dispatch=dispatch_stats,scheduler=scheduler,
        }
        assert(simulation)
    end
    return simulation
end

-- Only prepare a reader on explicit demand. Spread the DFHack module lookups
-- over frames. No inventory object, vector or snapshot is touched here.
function Client:prepareInventoryScan(key,mode,callback)
    if not ready() or clients[self.id]~=self or clearing[self] then return nil,'stale_session' end
    if type(key)~='string' or #key>64 or not pcall(name,key) or type(callback)~='function' then
        return nil,'invalid_subscription'
    end
    if mode~='summary' and mode~='changes' and mode~='details' then return nil,'invalid_options' end
    local timing={mode=mode,steps=0,work_ms=0,max_step_ms=0,steps_ms={},step_names={},wait_frames=0,
        frames=0,max_frame_ms=0}
    local names={'simulation',mode=='changes' and 'sim-inventory' or 'sim-snapshot','sim-access','host-simulation'}
    local stage,last=1,mode=='details' and 4 or 3
    preparing=preparing or {count=0,pending={}}
    local batch=preparing
    batch.count=batch.count+1
    local function detach()
        if not batch then return end
        batch.count=batch.count-1
        if batch.count==0 and batch==preparing then preparing=nil end
        batch=nil
    end
    local function step(_,frame)
        -- Leave callback delivery on its own turn. A view can still cancel a
        -- hot preparation before the callback starts work under the same key.
        if stage>last then callback(timing);return false end
        local start=os.clock()
        timing.frames=timing.frames+1
        repeat
            local t=os.clock()
            local ok,result
            if stage==1 then ok,result=pcall(get_simulation,frame,t)
            else ok,result=pcall(simulation.prepareInventory,mode,stage,frame,t) end
            if not ok then callback(nil,'unsupported_host');return false end
            if result==nil then
                if not batch or batch.frame~=frame then callback(nil,'unsupported_host');return false end
                timing.wait_frames=timing.wait_frames+1
                break
            end
            local dt=(os.clock()-t)*1000
            local i=timing.steps+1
            timing.steps_ms[i],timing.step_names[i]=dt,names[stage]..(result and '' or ':load')
            timing.steps,timing.work_ms,timing.max_step_ms=i,timing.work_ms+dt,math.max(dt,timing.max_step_ms)
            if not result then break end
            stage=stage+1
            -- Reuse a frame spent only binding a previously loaded module.
            -- inventory_module enforces one cold lookup across all clients.
        until stage>last or not batch or batch.frame==frame or (os.clock()-start)*1000>=1
        timing.max_frame_ms=math.max(timing.max_frame_ms,(os.clock()-start)*1000)
        return true
    end
    if not pcall(scheduler.add,scheduler,self,key,step,detach) then detach();return nil,'queue_full' end
    return true
end

local function simulation_call(self, method, ...)
    if not ready() or clients[self.id]~=self or clearing[self] then return nil,'stale_session' end
    if method=='executeAction' or method=='enableActions' then
        local grants=action_grants[self]
        if not grants or not simulation_owner(self.id) then return nil,'permission_denied' end
        local arg=...
        if type(arg)=='table' and getmetatable(arg)==nil then
            if method=='enableActions' then
                for k,v in pairs(arg) do
                    if v==true and (k=='locate' or k=='pause' or k=='burrow' or k=='priority' or k=='order'
                        or k=='order_create' or k=='order_condition')
                        and not grants[k] then return nil,'permission_denied' end
                end
            elseif (arg.kind=='pause' or arg.kind=='locate' or arg.kind=='burrow'
                or arg.kind=='priority' or arg.kind=='order' or arg.kind=='order_create'
                or arg.kind=='order_condition') and not grants[arg.kind] then
                return nil,'permission_denied'
            end
        end
    end
    local result,err,progress=get_simulation():call(self,method,...)
    if method=='workOrderReceipt' and err=='journal_checking' then
        return nil,err,progress
    end
    if method=='executeAction' and result and result.changes_world and not result.replayed then
        -- Also discard the snapshot after an ambiguous native readback.
        simulation:invalidate()
    end
    return result,err
end
for _,method in ipairs{
    'itemAvailability','availableItems','countAvailableItems','itemBlockers','inventorySummary',
    'inventoryChanges','cancelInventoryChanges',
    'watchInventory','unwatchInventory',
    'inventoryPage','connectivity','canReach','canAccessItem','canAccessBuilding',
    'pathDistance','pathEstimate','regionConnectivity','jobRequirements','jobBlockers',
    'jobDependencies','jobCandidates','jobProgress','jobDiagnosis','stockpiles',
    'stockpileInfo','stockpileSettings','stockpileLinks','stockpileCapacity','workshopInputs',
    'workshopOutputs','workshopSupply','supplyGraph','workOrders','workOrderInfo',
    'workOrderConditions','workOrderDependencies','workOrderJobs','workOrderStatus','unitLabors',
    'workDetails','unitWorkDetails','unitJobEligibility','availableWorkers','workerRestrictions',
    'unitEmotions','unitThoughts','unitMemories','unitStressFactors','unitNeedStatus',
    'burrows','burrowInfo','unitBurrows','unitRestrictions','zones',
    'zoneInfo','roomInfo','locations','trafficInfo','announcements',
    'gameReports','combatReports','unitHealth','unitWounds','unitBodyParts',
    'unitMedicalNeeds','medicalJobs','hospitalStatus','mapBlock','mapBlocks',
    'mapLayers','haulInfo','haulHistory','itemMovementHistory','stockpileFlows',
    'logisticsSummary','actionCapabilities','enableActions','previewAction','validateAction',
    'executeAction','actionStatus','planWorkOrder','workOrderReceipt','fortressSnapshot','fortressSummary','fortressCapabilities',
    'snapshotStatus','createSnapshot','getChanges','subscribeChanges','unsubscribeChanges',
    'continueSnapshot','cancelSnapshot','snapshotPage','scanSnapshot','mapChanges',
    'watchMapBlocks','unwatchMapBlocks','onAnnouncement','onGameReport','offAnnouncement',
    'offGameReport','simulationMetrics','worldLoadMetrics','scanMetrics','cacheMetrics',
    'performanceSnapshot','subscribeHistory','unsubscribeHistory','exportHistory','observerCapabilities',
} do
    assert(not Client[method], 'duplicate simulation method '..method)
    Client[method]=function(self,...) return simulation_call(self,method,...) end
end

function workload()
    assert(ready(), 'AnvilWeave: load a fortress first')
    local result = scheduler:snapshot()
    result.cache = queries:snapshot()
    return result
end

function invalidateCache()
    assert(ready(), 'AnvilWeave: load a fortress first')
    if simulation then simulation:invalidate() end
    network:clear()
    personalities:clear()
    careers:clear()
    memories:clear()
    observer.space:clear()
    queries:invalidate()
    orders:invalidate()
    land:invalidate()
    farms:invalidate()
end

-- Changing the registry can revoke clients and recursively transfer a claim.
-- Reject the change before any registration has been written.
function check_registration()
    storage.writable()
    resources:assert_idle()
    lifecycle:idle()
end

-- Cooperative isolation: a separate installed mod must not use another
-- package's client by looking it up by ID. DFHack console and test hosts
-- need not have a mod directory. This is not a Lua sandbox.
local function relay_caller(id)
    local dir=(registry.script_origin(id) or ''):match('^(.-/scripts_modinstalled/)')
    if not dir then return true end
    local level=3
    while true do
        local frame=debug.getinfo(level,'S')
        if not frame then return true end
        if frame.what~='C' then
            local file=frame.source:gsub('\\','/')
            local other=file:match('^(.-/scripts_modinstalled/)')
            return not other or other==dir or file==registry.script_origin('anvilweave')
                or file==debug.getinfo(1,'S').source:gsub('\\','/'):gsub('internal/anvilweave/runtime.lua$','anvilweave.lua')
        end
        level=level+1
    end
end
-- interaction.end listeners may inspect the closing owner's public state.
simulation_owner=relay_caller
local cleanup_reads={isInteracting=true,interactionFor=true,holder=true,owns=true,ownsMany=true}
local function bind(target, methods)
    for _, method in ipairs(methods) do
        Client[method] = function(self, ...)
            current(self,cleanup_reads[method])
            if (target==remote or target==messages) and not relay_caller(self.id) then
                return nil,'permission_denied','Use your own registered client.'
            end
            return target[method](target, self, ...)
        end
    end
end
bind(remote,{'cargoCapabilities','cargoStock','planCargo','checkCargo','preflightCargo',
    'bindRemoteCargo','checkRemoteCargo','importRemoteCargo','relayStatus','bindRemote','cancelRemote','dispatchRemote','verifyRemote','remoteRequest',
    'checkRemote','importRemote','approveRemote','receiveRemote','remoteStatus','freezeRemote'})
bind(messages,{'sendMessage','messageStatus','cancelMessage','onMessage','offMessage','messagePump'})
bind(transfers,{'inspectDelivery','deliveryStock','checkReceipt','reserveItem','cancelDelivery',
    'dispatchItem','deliveryStatus','verifyDelivery','approveDelivery','receiveDelivery'})
bind(interop, {'shareData','shareConfig','unshare','readShared','sharedKeys','onShared','offShared'})
bind(bus, {'listen','unlisten','emit','provide','withdraw','call'})
bind(events, {'post','cancelPost','recordEvent'})
function Client:pickEvent(rows,turn,window)
    current(self)
    return delivery.pick(rows,turn,window)
end
function dispatch_stats(owner)
    assert(ready(),'AnvilWeave: load a fortress first')
    return events:snapshot(owner)
end
bind(resources, {'claim','release','owns','holder','claimMany','releaseMany','ownsMany'})

function claims()
    assert(ready(), 'AnvilWeave: load a fortress first')
    return resources:snapshot()
end

function profile(action)
    assert(ready(), 'AnvilWeave: load a fortress first')
    return profiler:report(action)
end

function performance(id)
    assert(ready(), 'AnvilWeave: load a fortress first')
    if id~=nil and id~='*' then name(id) end
    local report=profiler:performance(id)
    report.triggers=observer:triggers(id)
    return report
end

local function in_use(spec)
    for event, hook in pairs(native) do
        if spec==hook and next(listeners[event]) then return true end
    end
    return false
end

local function remove(event, id)
    local bucket = listeners[event]
    if not bucket[id] then return false end
    bucket[id], snapshots[event] = nil, nil
    if event=='unit.trigger' or behavior.events[event] and not next(bucket) then observer:sync(listeners) end
    if world.events[event] and not next(bucket) then calendar:sync(listeners) end
    if workshops.events[event] and not next(bucket) then facilities:sync(listeners) end
    if jobflow.events[event] and not next(bucket) then orders:sync(listeners) end
    if agriculture.events[event] and not next(bucket) then farms:sync(listeners) end
    if event=='tile.change' or event=='plant.change' then land:sync() end
    if event=='plant.change' and not next(bucket) then farms:clearCuts() end
    if inventory.events[event] and (event=='item.consumed' or not next(bucket)) then
        warehouse:sync(listeners,event)
    end
    local spec = native[event]
    if spec and not in_use(spec) then
        local disconnect=detach_native[spec]
        detach_native[spec]=nil
        if disconnect then disconnect() end
    end
    return true
end

-- A batch is immutable once captured: subscription changes invalidate the
-- cache, never the batch already held by an in-flight sample or callback.
local empty_batch = {}
local function by_listener_id(a,b) return a.id < b.id end
local function batch_for(event)
    local batch = snapshots[event]
    if batch then return batch end
    local bucket = listeners[event]
    if next(bucket) then
        batch = {}
        for _, entry in pairs(bucket) do batch[#batch+1] = entry end
        if #batch>1 then table.sort(batch, by_listener_id) end
    else
        batch = empty_batch
    end
    snapshots[event] = batch
    return batch
end

local function dispatch(event, value, batch, state, detail)
    batch=batch or batch_for(event)
    if #batch==0 then return end
    local bucket = listeners[event]
    local created
    if event=='item.created' then
        local ok,result=pcall(inventory.created,value,batch)
        if ok then created=result
        else dfhack.printerr('[AnvilWeave] item.created: '..tostring(result)) end
    end
    for i=1,#batch do
        local entry=batch[i]
        -- Modifications during delivery take effect before the next callback.
        if bucket[entry.id] == entry and (not entry.matches or entry.matches(detail or value)) then
            local ok
            if event=='item.created' and entry.selection then
                ok=not (created and created[entry]) or invoke(entry,messaging.copy_message(created.value))
            elseif entry.watch then
                ok=invoke(entry,value)
            elseif workshops.events[event] or jobflow.events[event] or agriculture.events[event]
                    or event=='tile.change' or event=='plant.change' then
                ok=invoke(entry,copy_snapshot(value))
            elseif (event=='interaction.start' or event=='interaction.end')
                    and (lifecycle.busy or value.reason=='cleared') then
                -- A third-party listener must not suspend a lifecycle
                -- transition or leave an explicit clear half-finished.
                ok=invoke({owner=entry.owner,label=entry.label,fn=function(e)
                    return synchronous.call(entry.fn,e)
                end},messaging.copy_message(value))
            elseif inventory.events[event] or world.events[event] or event=='interaction.start' or event=='interaction.end' then
                ok = invoke(entry,messaging.copy_message(value))
            elseif behavior.events[event] then
                ok = invoke(entry, behavior.payload(event,value,state,detail))
            elseif event=='production.completed' or event=='reaction.product' or event=='unit.work.complete' then
                ok = invoke(entry, production.snapshot(value))
            elseif value==nil then
                ok = invoke(entry)
            else
                ok = invoke(entry, value)
            end
            if not ok and bucket[entry.id] == entry then remove(event, entry.id) end
            if entry.watch then return true end
        end
    end
end

observer = behavior.new(ready,batch_for,dispatch,invoke,network,careers,profiler)
calendar = world.new(ready,batch_for,dispatch,invoke)
warehouse = inventory.new(ready,batch_for,dispatch,invoke)
facilities = workshops.new(ready,batch_for,dispatch,invoke,queries)
orders = jobflow.new(ready,batch_for,dispatch,invoke,tag)
land = terrain.new(ready,batch_for,dispatch,invoke)
farms = agriculture.new(ready,batch_for,dispatch,invoke,land)
local interactions=reqscript('internal/anvilweave/interactions').new(ready,name,dispatch,invoke)
bind(interactions,{'interact','finishInteraction','cancelInteraction','interactionFor','isInteracting'})

function interaction_status(owner)
    assert(ready(),'AnvilWeave: load a fortress first')
    return interactions:snapshot(owner)
end

local function attach(event, spec)
    detach_native[spec]=host_events.subscribe(spec,tag,function(value,...)
        if not ready() then return end
        if spec == jobs then
            orders:completed(value)
            if next(listeners['plant.change']) or next(listeners['crop.harvested'])
                    or next(listeners['crop.removed']) then
                local ok,err=pcall(farms.completed,farms,value)
                if not ok then dfhack.printerr('[AnvilWeave] farm completion: '..tostring(err)) end
            end
            -- Eat and DrinkItem can end with time remaining. Require direct
            -- item evidence while retaining the existing job event semantics.
            local meal,batch
            if next(listeners['item.consumed']) then
                local ok,result,targets=pcall(warehouse.complete,warehouse,value)
                if ok then meal,batch=result,targets
                else dfhack.printerr('[AnvilWeave] item.consumed: '..tostring(result)) end
            end
            if value.completion_timer > 0 then
                if meal then dispatch('item.consumed',meal,batch) end
                return
            end
            -- The three event names share one native notification. A new
            -- raw listener added by a production callback starts next time.
            local raw = batch_for('job.completed')
            local workers = batch_for('unit.work.complete')
            local completed
            if #workers>0 then
                local ok,info = pcall(behavior.completed,value)
                if ok then completed=info
                else dfhack.printerr('[AnvilWeave] unit.work.complete: '..tostring(info)) end
            end
            if next(listeners['production.completed']) then
                local ok, info = pcall(production.completed, value)
                if not ok then
                    dfhack.printerr('[AnvilWeave] production.completed: '..tostring(info))
                elseif info then
                    dispatch('production.completed', info)
                end
            end
            if completed then dispatch('unit.work.complete',completed,workers) end
            if #raw>0 then dispatch('job.completed', value, raw) end
            if meal then dispatch('item.consumed',meal,batch) end
        elseif event == 'reaction.product' then
            dispatch(event, production.product(value,...))
        else
            dispatch(event, value)
        end
    end)
end

local function listener_bucket(event)
    local bucket=listeners[event]
    if not bucket then error('AnvilWeave: unknown event '..tostring(event),3) end
    return bucket
end

local function subscribe(self, event, key, fn, matches, watch, selection)
    local bucket = listener_bucket(event)
    assert(event~='unit.range' or watch,'use watchRange to specify a center and radius')
    assert(event~='unit.need' or watch,'use watchNeed to specify a need and threshold')
    assert(event~='unit.trigger' or watch,'use trigger to specify a condition')
    assert(event~='time.date' or matches,'use onDate to specify a calendar rule')
    assert(event~='stock.threshold' or selection,'use watchStock to specify a threshold')
    assert(event~='tile.change' or selection,'use watchArea to specify map bounds')
    assert(event~='plant.change' or selection,'use watchPlants to specify map bounds')
    if inventory.events[event] and not selection then selection=inventory.selection() end
    local id = self.id..'/'..name(key)
    assert(type(fn) == 'function', 'expected a callback')
    if native[event] and not in_use(native[event]) then attach(event, native[event]) end
    if event=='unit.emotion.new' then
        -- A second mod can join while the first mod's scan is partway through
        -- the roster. Its own subscription time is the earliest allowed record.
        local year,tick=host_time.calendar()
        matches=function(e) return e.year>year or (e.year==year and e.year_tick>tick) end
    end
    local start = event=='unit.trigger' or behavior.events[event] and not next(bucket)
    local entry={owner=self, id=id, label=event..'/'..key, fn=fn, matches=matches, watch=watch,selection=selection}
    if jobflow.events[event] then entry.job_since=orders:sequence() end
    if agriculture.events[event] then entry.farm_since=host_time.tick() end
    if world.events[event] then entry.observation=calendar:baseline(event) end
    local previous=bucket[id]
    bucket[id] = entry
    snapshots[event] = nil
    local monitor=(event=='tile.change' or event=='plant.change') and land
        or agriculture.events[event] and farms or jobflow.events[event] and orders
        or workshops.events[event] and facilities or inventory.events[event] and warehouse
    if monitor then
        local ok,err=pcall(monitor.sync,monitor,listeners,event)
        if not ok then
            if previous then bucket[id],snapshots[event]=previous,nil
            else remove(event,id) end
            error(err,0)
        end
    elseif world.events[event] then
        local ok,err=pcall(calendar.sync,calendar,listeners)
        if not ok then
            bucket[id],snapshots[event]=previous,nil
            error(err,0)
        end
    elseif start then
        local ok,err = pcall(observer.sync,observer,listeners)
        if not ok then
            remove(event,id)
            error(err,0)
        end
    end
end

-- A private listener shares the normal Eventful hook with API 1 consumers.
function inventory_created_signal(owner,fn)
    subscribe(owner,'item.created','created',fn)
    return function() remove('item.created',owner.id..'/created') end
end

function Client:on(event, key, fn)
    current(self)
    subscribe(self, event, key, fn)
end

function world_status()
    assert(ready(),'AnvilWeave: load a fortress first')
    return world.snapshot()
end

function Client:world()
    current(self)
    return world.snapshot()
end

function Client:clock()
    current(self)
    return world.clock()
end

function Client:weather()
    current(self)
    return world.weather()
end

function Client:onDate(key,spec,fn)
    current(self)
    subscribe(self,'time.date',key,fn,world.date_filter(spec))
end

function Client:offDate(key)
    return self:off('time.date',key)
end

function inventory_status()
    assert(ready(),'AnvilWeave: load a fortress first')
    return warehouse:status()
end

function Client:onItem(event,key,filter,fn)
    current(self)
    assert(event=='item.created' or (inventory.events[event] and event~='stock.threshold'),
        'expected an item event')
    if type(filter)=='function' and fn==nil then fn,filter=filter,nil end
    subscribe(self,event,key,fn,nil,nil,inventory.selection(filter))
end

function Client:watchStock(key,filter,threshold,fn)
    current(self)
    subscribe(self,'stock.threshold',key,fn,nil,nil,inventory.threshold(filter,threshold))
end

function Client:offStock(key)
    return self:off('stock.threshold',key)
end

function Client:onBuilding(event,key,filter,fn)
    current(self)
    if type(filter)=='function' and fn==nil then fn,filter=filter,nil end
    subscribe(self,event,key,fn,workshops.filter(event,filter))
end

function Client:onJob(event,key,filter,fn)
    current(self)
    if type(filter)=='function' and fn==nil then fn,filter=filter,nil end
    local matches,after=jobflow.filter(event,filter)
    subscribe(self,event,key,fn,matches,nil,after)
end

function Client:onFarm(event,key,filter,fn)
    current(self)
    if type(filter)=='function' and fn==nil then fn,filter=filter,nil end
    subscribe(self,event,key,fn,agriculture.filter(event,filter))
end

function Client:watchPlants(key,area,fn,opts)
    current(self)
    subscribe(self,'plant.change',key,fn,nil,nil,farms:watch(area,opts))
end

function Client:unwatchPlants(key)
    return self:off('plant.change',key)
end

function Client:watchArea(key,area,fn,opts)
    current(self)
    subscribe(self,'tile.change',key,fn,nil,nil,terrain.watch(area,opts))
end

function Client:unwatchArea(key)
    return self:off('tile.change',key)
end

function Client:watchRange(key,target,radius,fn,opts)
    current(self)
    local watch=observer.space:watch(name(key),target,radius,opts)
    subscribe(self,'unit.range',key,fn,nil,watch)
end

function Client:unwatchRange(key)
    return self:off('unit.range',key)
end

function Client:watchNeed(key,need,threshold,fn,opts)
    current(self)
    local watch=observer:watchNeed(name(key),need,threshold,opts)
    subscribe(self,'unit.need',key,fn,nil,watch)
end

function Client:unwatchNeed(key)
    return self:off('unit.need',key)
end

function Client:trigger(key,rule,fn)
    current(self)
    assert(type(fn)=='function','expected a callback')
    local watch=observer:trigger(name(key),rule)
    subscribe(self,'unit.trigger',key,fn,nil,watch)
end

function Client:untrigger(key)
    return self:off('unit.trigger',key)
end

function trigger_stats(owner)
    assert(ready(),'AnvilWeave: load a fortress first')
    if owner~=nil then name(owner) end
    return observer:triggers(owner)
end

function Client:onProduction(key, filter, fn)
    current(self)
    if type(filter)=='function' and fn==nil then fn, filter = filter, {} end
    subscribe(self, 'production.completed', key, fn, production.filter(filter))
end

function Client:onReaction(key, code, fn)
    current(self)
    assert(type(code)=='string' and code:find('%S'), 'expected a reaction code')
    subscribe(self, 'reaction.product', key, fn, production.filter{reaction=code})
end

function Client:off(event, key)
    current(self)
    listener_bucket(event)
    return remove(event, self.id..'/'..name(key))
end

-- Adapters often check a single binding key across many different events.
-- Cache just its validated spelling, never membership, a client, or a callback.
local last_owner,last_key,last_binding
function Client:isListening(event, key)
    current(self)
    local bucket=listener_bucket(event)
    if self.id==last_owner and key==last_key and last_binding then
        return bucket[last_binding]~=nil
    end
    local binding=self.id..'/'..name(key)
    if #binding<=256 then last_owner,last_key,last_binding=self.id,key,binding end
    return bucket[binding]~=nil
end

local function cancel(client, key)
    local entry = client.timers[key]
    if not entry then return false end
    client.timers[key] = nil
    if entry.timer then host_time.cancel(entry.timer) end
    return true
end

function Client:cancel(key)
    current(self)
    return cancel(self, name(key))
end

local units = {frames=1, ticks=1, days=1200, months=33600, years=403200}
local function schedule(client, key, amount, unit, fn, repeating)
    current(client)
    name(key)
    assert(units[unit] and math.type(amount) == 'integer' and amount > 0
        and amount <= 2147483647 / units[unit], 'expected a positive timer interval')
    assert(type(fn) == 'function', 'expected a callback')
    local entry = {owner=client, label='timer/'..key, fn=fn}
    local function fire()
        if client.timers[key] ~= entry then return end
        entry.timer = nil
        -- DFHack frame callbacks can outlive a map, including during a load.
        if clients[client.id]~=client or not ready() then client.timers[key]=nil; return end
        if not repeating then client.timers[key] = nil end
        local ok = invoke(entry)
        -- The callback may have canceled or replaced itself.
        if client.timers[key] ~= entry then return end
        if not ok or not ready() then client.timers[key]=nil;return end
        local scheduled,handle=pcall(host_time.after,amount,unit,fire)
        if scheduled and handle then entry.timer=handle;return end
        client.timers[key]=nil
        failed(entry,scheduled and 'unable to reschedule timer' or handle,profiler.epoch,journal.epoch)
    end
    entry.timer = assert(host_time.after(amount, unit, fire), 'unable to schedule timer')
    cancel(client, key)
    client.timers[key] = entry
end

function Client:after(key, amount, unit, fn)
    schedule(self, key, amount, unit, fn, false)
end

function Client:every(key, amount, unit, fn)
    schedule(self, key, amount, unit, fn, true)
end

local function clear_callbacks(client)
    action_grants[client]=nil
    if assignment then assignment.release(client) end
    if directive then directive.release(client) end
    if simulation then simulation:release(client) end
    renderer:clear(client)
    sounds:clear(client)
    packs:clear(client)
    host_ui.close(client)
    references.clear(client)
    journal:clear(client.id)
    client.controls,client.control_order={},0
    client.translation=nil
    shortcuts:remove(client)
    notices:clear(client)
    events:clear(client)
    scheduler:clear(client)
    client.tabs, client.buttons, client.features, client.options = {}, {}, {}, {}
    bus:clear(client)
    interop:clear(client)
    transfers:clear(client)
    messages:clear(client)
    remote:clear(client)
    for key in pairs(client.timers) do cancel(client, key) end
    for event, bucket in pairs(listeners) do
        for key, entry in pairs(bucket) do
            if entry.owner == client then remove(event, key) end
        end
    end
    interactions:clear(client)
end

function clear(id)
    if registry.lifecycle_plan().by_id[id] and ready() then
        manage(id,'stop')
        return true
    end
    local client = clients[id]
    if not client then return false end
    assert(not clearing[client], 'AnvilWeave: client is being cleared')
    resources:clear(client)
    clearing[client]=true
    local ok,err=pcall(clear_callbacks,client)
    clearing[client]=nil
    if not ok then error(err,0) end
    interop:flush()
    return true
end

function Client:clear()
    current(self)
    clear(self.id)
end

-- Late declarations can invalidate a running consumer. Stop its callbacks and
-- invalidate its handle, but do not silently modify previously saved effects.
local function release_clients(retiring,removed)
    local invalid = {}
    for id, client in pairs(clients) do
        local ok, reason = registry.allowed(id)
        if retiring[id] or id == removed or not ok then
            invalid[client] = reason or 'registration removed'
        end
    end
    if not next(invalid) then return end
    resources:clear_clients(invalid)
    -- The stop and ownership callbacks have finished. Retire the entire
    -- batch before interaction.end can reattach a listener, service or
    -- claim through a captured handle, including one from a sibling mod.
    for client in pairs(invalid) do clearing[client]=true end
    for client, reason in pairs(invalid) do
        clear_callbacks(client)
        if clients[client.id]==client then clients[client.id]=nil end
        clearing[client]=nil
        if not retiring[client.id] then dfhack.printerr('[AnvilWeave] stopped '..client.id..': '..reason) end
    end
end

local function site_ready()
    return ready() and host_site.loaded()
end
lifecycle=reqscript('internal/anvilweave/lifecycle').new(registry,site_ready,open,release_clients,invoke)
lifecycle.on_sync=function() interop:reconcile() end

function recheck(removed)
    lifecycle:sync(removed)
end
function shared_issues(scope)
    return interop:issues(scope)
end

function lifecycle_report(id)
    if id~=nil then name(id) end
    return lifecycle:snapshot(id)
end
function manage(id,action)
    check_registration()
    assert(site_ready(),'AnvilWeave: load a fortress first')
    assert(registry.lifecycle_plan().by_id[name(id)],'expected a mod with a lifecycle declaration')
    assert(action=='stop' or action=='restart','expected stop or restart')
    lifecycle:sync(nil,action,id)
    return lifecycle:snapshot(id).mods[1]
end

function status()
    local rows = {}
    local queued = {}
    for _,r in ipairs(renderer:report()) do
        local list=queued[r.owner] or {}
        list[#list+1]='render/'..r.key..' ('..r.state..')'
        queued[r.owner]=list
    end
    for _,r in ipairs(shortcuts:report().entries) do
        local list=queued[r.owner] or {}
        list[#list+1]='hotkey/'..r.key..' ('..r.state..')'
        queued[r.owner]=list
    end
    for _,job in ipairs(scheduler:snapshot().tasks) do
        local list = queued[job.owner] or {}
        list[#list+1] = 'task/'..job.key
        queued[job.owner] = list
    end
    for id, client in pairs(clients) do
        local items = bus:labels(client)
        for _,label in ipairs(interop:labels(client)) do items[#items+1]=label end
        for _,label in ipairs(queued[id] or {}) do items[#items+1] = label end
        for _, label in ipairs(resources:labels(client)) do items[#items+1] = label end
        for key in pairs(client.features) do items[#items+1] = 'feature/'..key end
        for key in pairs(client.options) do items[#items+1] = 'option/'..key end
        for key in pairs(client.controls) do items[#items+1] = 'control/'..key end
        for key in pairs(client.timers) do items[#items+1] = 'timer/'..key end
        for _, bucket in pairs(listeners) do
            for _, entry in pairs(bucket) do
                if entry.owner == client then items[#items+1] = entry.label end
            end
        end
        table.sort(items)
        rows[#rows+1] = id..'  '..(#items > 0 and table.concat(items, ', ') or '(idle)')
    end
    table.sort(rows)
    print(('Clients: %d'):format(#rows))
    for _, row in ipairs(rows) do print(row) end
end

function shutdown(reason)
    reqscript('internal/anvilweave/compat-watch').reset()
    lifecycle:shutdown(reason)
    if simulation then simulation:reset();simulation=nil end
    interop:reset()
    transfers:reset()
    messages:reset()
    remote:reset()
    storage.invalidate()
    close_pack_preview()
    locale.shutdown()
    registry.reset_pack_state()
    shortcuts:shutdown()
    notices:shutdown()
    interactions:shutdown()
    events:shutdown()
    scheduler:shutdown()
    queries:shutdown()
    network:clear()
    personalities:clear()
    careers:clear()
    resources:clear_clients()
    military:reset()
    memories:clear()
    effects.stop()
    profiler:shutdown()
    for _, client in pairs(clients) do clear_callbacks(client) end
    bus:shutdown()
    sounds:shutdown()
    observer:shutdown()
    calendar:shutdown()
    warehouse:shutdown()
    facilities:shutdown()
    orders:shutdown()
    land:shutdown()
    farms:shutdown()
    journal:reset()
    clients,clearing = {},{}
end

host_events.on_state(tag,function(event)
    if event=='map_unloaded' or event=='world_unloaded' then
        shutdown(event)
        if event=='world_unloaded' then registry.unload_world() end
    elseif event=='map_loaded' and ready() then
        reqscript('internal/anvilweave/compat-watch').reset()
        registry.reset_pack_state()
        transfers:loaded()
        pcall(remote.loaded,remote)
        effects.start_safe()
        lifecycle:sync()
    elseif (event=='map.paused' or event=='map.unpaused') and ready() then
        effects.retry_pending()
        dispatch(event)
    end
end)

if site_ready() then
    effects.start_safe()
    lifecycle:sync()
end
