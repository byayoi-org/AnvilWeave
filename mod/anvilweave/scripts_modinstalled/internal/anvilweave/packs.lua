--@ module=true
-- Resource manifests are plain data. Compile paths and animation presets
-- without opening files or touching the running fortress.
local media=reqscript('internal/anvilweave/media-files')
local assets=reqscript('internal/anvilweave/assets')
local audio=reqscript('internal/anvilweave/audio')
local animation=reqscript('internal/anvilweave/animation')
local policy=reqscript('internal/anvilweave/pack-policy')
local kinds={'images','sounds','animations'}
local groups={images=true,sounds=true,animations=true,translations=true}
local changes={frames=true,duration=true,fade_in=true,fade_out=true,easing=true}
local function sorted(t)
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end

local function name(k)
    assert(type(k)=='string' and #k<=128 and k:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'expected a resource name up to 128 characters')
    return k
end

local function map(t)
    assert(type(t)=='table' and next(t),'expected a nonempty resource map')
end

local function merge(a,b)
    local result={}
    for k,v in pairs(a) do result[k]=v end
    for k,v in pairs(b or {}) do result[k]=v end
    return result
end

local function file(kind,entry,patch)
    local image=kind=='images'
    local ext=image and '.png' or '.wav'
    if patch then return media.relative(entry,ext) end
    if type(entry)=='string' then entry={path=entry} end
    map(entry)
    local path=media.relative(entry.path,ext)
    entry.path=nil
    local tiles
    if image then
        tiles=entry.tiles
        if tiles==nil then tiles=1 end
        entry.tiles=nil
        local tw=assets.image_options(entry)
        assert(math.type(tiles)=='integer' and tiles>=1 and tiles<=256 and (tw or tiles==1),
            'expected 1..256 tiles and explicit tile sizes for a sheet')
    else
        audio.sound_options(entry)
    end
    return {path=path,tiles=tiles,opts=entry}
end

local function preset(images,key,opts)
    assert(type(opts)=='table' and opts.on_event==nil and opts.resource==nil,
        'animation resources cannot supply callbacks or claims')
    local t=animation.validate(name,key,opts)
    local img=assert(images and images[t.image],'missing image declaration for '..t.image)
    for _,frame in ipairs(t.frames or {}) do
        assert(frame<=img.tiles,'animation frame outside declared sheet')
    end
end

local function normalize(group,patch)
    map(group)
    for k,v in pairs(group) do
        assert(groups[k] or not patch and k=='default_language','unknown resource group '..tostring(k))
        if groups[k] then map(v) end
    end
    local total=0
    for _,kind in ipairs(kinds) do
        for key,entry in pairs(group[kind] or {}) do
            total=total+1
            name(key)
            if kind~='animations' then
                group[kind][key]=file(kind,entry,patch)
            elseif patch then
                map(entry)
                for field in pairs(entry) do
                    assert(changes[field],'unsupported animation change '..tostring(field))
                end
            else
                preset(group.images,key,entry)
            end
        end
    end
    return total
end

-- Normalize translated resources into the existing catalog so all translation
-- paths retain the same placeholder, language inheritance and conflict rules.
function validate(spec)
    local base=spec.resources
    local count=0
    if base~=nil then
        count=normalize(base,false)
        if base.translations or base.default_language~=nil then
            assert(base.translations and spec.translations==nil and spec.default_language==nil,
                'declare the base translation catalog once')
            spec.translations,spec.default_language=base.translations,base.default_language
            base.translations,base.default_language=nil,nil
        end
    end
    if spec.resource_packs~=nil then
        map(spec.resource_packs)
        for target,patch in pairs(spec.resource_packs) do
            assert(spec.requires[name(target)],'resource pack requires a dependency on '..target)
            count=count+normalize(patch,true)
            if patch.translations then
                if spec.language_packs==nil then spec.language_packs={} end
                assert(type(spec.language_packs)=='table' and spec.language_packs[target]==nil,
                    'declare translations for '..target..' once')
                spec.language_packs[target],patch.translations=patch.translations,nil
            end
        end
    end
    assert(count<=256,'at most 256 media declarations per mod')
end

-- Only ready dependencies participate. Resolve independently per key, never
-- by scanner order. No add-on may change how the owner slices, mixes or
-- schedules its media, or supply code to execute on the owner's behalf.
function build(rows,specs,issue)
    local prefs=policy.preferences()
    local index={targets={},issues={},slots={},providers={},prefs=prefs,revision={}}
    local function warn(code,target,kind,key,sources)
        local id=target..'/'..kind..'/'..key
        local item={resource=id,code=code,severity='warning',target=target,
            kind=kind,key=key,sources=sources}
        local affected={target,table.unpack(sources)}
        local msg=code..' '..id..' ('..table.concat(sources,', ')..')'
        issue(affected,item,msg,msg)
        index.issues[#index.issues+1]=item
    end
    for _,row in ipairs(rows) do
        if row.ok then
            local spec=specs[row.id]
            if spec.resource_packs or spec.language_packs then
                local targets={}
                for target in pairs(spec.resource_packs or {}) do targets[target]=true end
                for target in pairs(spec.language_packs or {}) do targets[target]=true end
                index.providers[row.id]={targets=targets,version=spec.version}
            end
            local base=spec.resources
            if base then
                local plan={items={},by_key={}}
                index.targets[row.id]=plan
                for _,kind in ipairs(kinds) do
                    for _,key in ipairs(sorted(base[kind] or {})) do
                        local slot={kind=kind,key=key,base=base[kind][key],candidates={},
                            target=row.id,source=row.id,origin=row.sources[1],options={}}
                        slot.path=row.id..'/'..kind..'/'..key
                        index.slots[slot.path]=slot
                        plan.items[#plan.items+1]=slot
                        plan.by_key[kind..'/'..key]=slot
                    end
                end
            end
        end
    end
    for _,row in ipairs(rows) do
        local packs=row.ok and specs[row.id].resource_packs or {}
        for _,target in ipairs(sorted(packs)) do
            local plan=index.targets[target]
            for _,kind in ipairs(kinds) do
                local patch=packs[target][kind] or {}
                for _,key in ipairs(sorted(patch)) do
                    local slot=plan and plan.by_key[kind..'/'..key]
                    if slot then
                        table.insert(slot.candidates,{source=row.id,origin=row.sources[1],value=patch[key]})
                    elseif not prefs.disabled[row.id] then
                        warn('resource_unknown',target,kind,key,{row.id})
                    end
                end
            end
        end
    end
    for _,target in ipairs(sorted(index.targets)) do
        local base=specs[target].resources
        for _,slot in ipairs(index.targets[target].items) do
            local ids={}
            for _,c in ipairs(slot.candidates) do
                slot.options[c.source]=c
                if slot.kind=='animations' then
                    c.value=merge(slot.base,c.value)
                    c.invalid=not pcall(preset,base.images,slot.key,c.value)
                end
                -- An upgrade can invalidate a saved choice. Keep the pin
                -- dormant, without changing ordinary automatic tie rules.
                if not (c.invalid and prefs.choices[slot.path]==c.source) then
                    ids[#ids+1]=c.source
                end
            end
            local active=policy.leaders(prefs,slot.path,target,ids)
            if #active>1 then
                slot.reason='resource_conflict'
                warn(slot.reason,target,slot.kind,slot.key,active)
            elseif #active==1 then
                local c=slot.options[active[1]]
                if c.invalid then
                    slot.reason='resource_animation'
                    warn(slot.reason,target,slot.kind,slot.key,active)
                else
                    slot.source,slot.patch=c.source,c
                end
            end
        end
    end
    return index
end

local Session={}
Session.__index=Session
function new(renderer,sounds)
    return setmetatable({renderer=renderer,sounds=sounds,owners={}},Session)
end

local function binding(self,owner,row)
    local pool=row.kind=='images' and self.renderer.assets or self.sounds
    return pool:binding(owner,row.key)
end

local function forget(self,owner,row)
    if row.kind=='animations' then
        self.renderer.timeline:stop_pack(owner,row.key,row.target)
    else
        local old=binding(self,owner,row)
        if old and old.pack==row.target then
            local pool=row.kind=='images' and self.renderer.assets or self.sounds
            pool:remove(owner,row.key)
        end
    end
end

function Session:release(owner,target)
    local state=self.owners[owner]
    local mounted=state and state[target]
    if not mounted then return false end
    for _,row in pairs(mounted) do forget(self,owner,row) end
    state[target]=nil
    if not next(state) then self.owners[owner]=nil end
    return true
end

function Session:clear(owner)
    self.owners[owner]=nil -- renderer and mixer already clear all bindings
end

local function mount_file(self,owner,row,slot)
    local base=slot.base
    local key=row.key
    local old=binding(self,owner,row)
    if old and old.pack~=row.target then return false,'occupied' end
    local function attempt(origin,path)
        if slot.kind=='images' then
            return self.renderer.assets:register(owner,origin,key,path,base.opts,
                self.renderer.timeline:needs_fade(owner,key),base.tiles)
        end
        return self.sounds:register(owner,origin,key,path,base.opts)
    end
    local ok,why
    if slot.patch then
        ok,why=attempt(slot.patch.origin,slot.patch.value)
        if not ok then row.fallback=why end
    end
    if not ok then
        row.source=row.target
        ok,why=attempt(slot.origin,base.path)
    end
    local active=binding(self,owner,row)
    if active then
        if active==old then
            row.source=old.source
            row.retained=true
        else
            active.pack,active.source=row.target,row.source
        end
    end
    return ok,why
end

-- Keep the mounted preset, including any preference change, while a
-- manual track owns its key. A stop or natural finish frees it immediately.
local function status(self,owner,row)
    if row.opts and self.renderer.timeline:occupied(owner,row.key,row.target) then
        return 'failed','occupied'
    end
    return row.state,row.reason
end

local function snapshot(self,owner,row)
    local state,reason=status(self,owner,row)
    return {owner=row.owner,target=row.target,source=row.source,key=row.key,kind=row.kind,
        state=state,reason=reason,fallback=row.fallback,attempted=row.attempted,retained=row.retained}
end

local function mount(self,owner,target,slot,key,prefix,id,mounted,state)
    local row={owner=owner.id,target=target,source=slot.source,key=key,kind=slot.kind,
        fallback=slot.reason,attempted=slot.patch and slot.patch.source}
    local ok,why
    if slot.kind=='animations' then
        local opts=slot.patch and slot.patch.value or slot.base
        local image=mounted['images/'..prefix..opts.image]
        if image and image.reason~='occupied' then
            ok=true
            row.opts=merge(opts,{image=prefix..opts.image})
            for other,items in pairs(state) do
                if other~=target and items[id] and items[id].opts then
                    ok,why,row.opts=false,'occupied',nil
                end
            end
        else
            ok,why=false,'occupied'
        end
    else
        ok,why=mount_file(self,owner,row,slot)
    end
    row.state=not ok and 'failed' or row.fallback and 'fallback' or 'ready'
    row.reason=why
    return row
end

-- A preferences edit must not replay a registration that an author has
-- removed, interrupt an unrelated voice or replace a manually bound key.
function Session:refresh(before,after)
    local changed,failed=0,0
    for owner,state in pairs(self.owners) do
        for target,items in pairs(state) do
            local plan=after.targets[target]
            local prefix=target==owner.id and '' or target..'.'
            for _,slot in ipairs(plan and plan.items or {}) do
                local key=prefix..slot.key
                local id=slot.kind..'/'..key
                local old,b=items[id],before.slots[slot.path]
                if old and b and (slot.source~=b.source or slot.reason~=b.reason) then
                    local file=slot.kind~='animations' and binding(self,owner,old)
                    if old.opts or (file and file.pack==target) or
                            (not file and old.state=='failed' and old.reason~='occupied') then
                        local row=mount(self,owner,target,slot,key,prefix,id,items,state)
                        items[id]=row
                        changed=changed+1
                        if status(self,owner,row)=='failed' or row.attempted and row.fallback then failed=failed+1 end
                    end
                end
            end
        end
    end
    return changed,failed
end

-- Apply explicitly at startup or on request. Never read files during a
-- declaration, status query or draw. Rebinding is atomic per media key.
function Session:use(owner,target,plan)
    local state=self.owners[owner] or {}
    local previous=state[target] or {}
    local prefix=target==owner.id and '' or target..'.'
    local mounted={}
    local report={ready=0,failed=0,fallbacks=0,entries={}}
    for _,slot in ipairs(plan.items) do
        local key=prefix..slot.key
        local id=slot.kind..'/'..key
        local row=mount(self,owner,target,slot,key,prefix,id,mounted,state)
        local entry=snapshot(self,owner,row)
        local ok=entry.state~='failed'
        if ok then report.ready=report.ready+1 else report.failed=report.failed+1 end
        if row.fallback then report.fallbacks=report.fallbacks+1 end
        report.entries[#report.entries+1]=entry
        mounted[id]=row
    end
    for id,old in pairs(previous) do
        if not mounted[id] or old.opts and not mounted[id].opts then forget(self,owner,old) end
    end
    self.owners[owner],state[target]=state,mounted
    return report
end

function Session:play(owner,key,opts)
    for target,items in pairs(self.owners[owner] or {}) do
        local row=items['animations/'..key]
        if row and row.opts then
            local img=self.renderer.assets:binding(owner,row.opts.image)
            if not img or img.pack~=target then return false,'image_unbound' end
            return self.renderer.timeline:play(owner,key,merge(row.opts,opts),target)
        end
    end
    return false,'not_registered'
end

local function contains(list,id)
    for _,v in ipairs(list) do if v==id then return true end end
end

function Session:bindings(scope)
    local rows={}
    for owner,state in pairs(self.owners) do
        for target,items in pairs(state) do
            for _,r in pairs(items) do
                if not scope or scope==owner.id or scope==target or scope==r.source or scope==r.attempted then
                    local row=snapshot(self,owner,r)
                    if r.kind~='animations' then
                        local active=binding(self,owner,r)
                        if active and active.pack~=target then row.state,row.reason='failed','occupied'
                        elseif not active and row.state~='failed' then row.state='removed' end
                    end
                    rows[#rows+1]=row
                end
            end
        end
    end
    table.sort(rows,function(a,b)
        return a.owner..'/'..a.target..'/'..a.kind..'/'..a.key < b.owner..'/'..b.target..'/'..b.kind..'/'..b.key
    end)
    return rows
end

function Session:report(index,locale,scope)
    local report={entries={},bindings={},issues={},translations={},providers={}}
    local prefs=index.prefs
    if prefs then report.preference_error=prefs.problem end
    for _,id in ipairs(sorted(index.providers)) do
        local provider=index.providers[id]
        if not scope or scope==id or provider.targets[scope] then
            table.insert(report.providers,{id=id,version=provider.version,targets=sorted(provider.targets),
                enabled=not prefs.disabled[id],priority=prefs.priority[id] or 0})
        end
    end
    for _,target in ipairs(sorted(index.targets)) do
        for _,s in ipairs(index.targets[target].items) do
            local sources={}
            for _,p in ipairs(s.candidates) do sources[#sources+1]=p.source end
            if not scope or scope==target or contains(sources,scope) then
                report.entries[#report.entries+1]={target=target,key=s.key,kind=s.kind,source=s.source,
                    candidates=sources,reason=s.reason,choice=prefs.choices[s.path]}
            end
        end
    end
    for _,f in ipairs(index.issues) do
        if not scope or contains(f.affected,scope) then
            report.issues[#report.issues+1]={code=f.code,message=f.message,target=f.target,key=f.key}
        end
    end
    for _,f in ipairs(locale.issues) do
        if not scope or scope==f.owner or (', '..f.source..', '):find(', '..scope..', ',1,true) then
            report.issues[#report.issues+1]={code=f.code,target=f.owner,key=f.key,
                message=('%s/translations/%s/%s (%s)'):format(f.owner,f.language,f.key,f.source)}
        end
    end
    for _,id in ipairs(sorted(locale.mods)) do
        local mod=locale.mods[id]
        if not scope or scope==id then
            report.translations[#report.translations+1]={target=id,keys=#mod.keys,languages=sorted(mod.strings)}
        end
    end
    report.bindings=self:bindings(scope)
    table.sort(report.issues,function(a,b) return a.message<b.message end)
    return report
end
