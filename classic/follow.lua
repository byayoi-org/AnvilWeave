--@ module=true
-- Temporary studio channel only. Retain the accepted draft, not native
-- vectors, jobs from a previous map, or a progressively eroded migration.
local root='internal/anvilweave/ascii-v1/'
local poll,chunk=6,256
local current,last_reason
local function map() return reqscript('anvilweave-ascii') end

-- The editor keeps editing its own tables after previewing. Copy the
-- document while sharing immutable row, pixel and metadata strings.
local function copy(v,depth)
    if type(v)~='table' then return v end
    assert(depth<8)
    local out={}
    for k,a in pairs(v) do out[k]=copy(a,depth+1) end
    return out
end

-- Compare the rules that reach the renderer, not list order, scan origin,
-- or numbering of the buildings. A change elsewhere needn't upload a PNG.
local function bindings(doc)
    local out={}
    for _,list in ipairs{doc.zones,doc.tiles} do
        for _,pair in ipairs(list) do
            local i,k,tail=pair[1]:match('^(%d+):(%d+)(.*)$')
            local pin=doc.layout.buildings[i+1].pins[k+1]
            out[pin..tail]=pair[2]
        end
    end
    return out
end
local function same(a,b)
    if not a then return false end
    for k,v in pairs(a) do if b[k]~=v then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end

-- Reacquire all host vectors on each visit. Counts catch most construction
-- events. Rotating chunks also detect replacements with the same count,
-- including a door that has now finished construction. Ignore door motion.
local function observe(s)
    if not dfhack.isMapLoaded() or dfhack.screen.inGraphicsMode() then return 'not_classic' end
    local ward=reqscript(root..'ward')
    local salt=ward.tag_source()
    if not salt or ward.pin(0,0,0,salt)~=s.source.layout.anchor.site then return 'different_site' end
    local other=df.global.world.buildings.other
    local doors,gates,parts=other.DOOR,other.FLOODGATE,df.construction.get_vector()
    local n,m,r=#doors,#gates,#parts
    if n+m>65536 or r>524288 then return 'scan_limit' end
    local key=n..'/'..m..'/'..r
    if key~=s.counts then
        s.dirty=s.counts~=nil
        s.counts,s.chunks,s.cursor=key,{},0
    end
    if s.job and not s.dirty then return end
    local start=s.cursor
    local finish=math.min(start+chunk,n+m+r)
    local hash=0xcbf29ce484222325
    local function add(v) hash=(hash~v)*0x100000001b3 end
    for i=start,finish-1 do
        if i<n+m then
            local b
            if i<n then b=doors[i] else b=gates[i-n] end
            add(b.id);add(b.centerx);add(b.centery);add(b.z)
            add(b:getBuildStage()==b:getMaxBuildStage() and 1 or 0)
        else
            local p=parts[i-n-m].pos
            add(p.x);add(p.y);add(p.z)
        end
    end
    local old=s.chunks[start]
    s.chunks[start]=hash
    s.cursor=finish<n+m+r and finish or 0
    if old and old~=hash then s.dirty=true end
end

local function cancel(s)
    if s.job then s.job:cancel();s.job=nil end
end
function stop(reason)
    local s=current
    current,last_reason=nil,reason
    if s then cancel(s) end
    return true
end
function status()
    local s=current
    if not s then return {active=false,paused=false,phase='idle',reason=last_reason} end
    return {active=true,paused=s.paused,phase=s.paused and 'paused' or s.job and 'scan' or 'watch',
        reason=s.reason,checks=s.checks,scans=s.scans,steps=s.steps,updates=s.updates,
        moved=s.moved,skipped=s.skipped,pending=s.dirty or s.job~=nil}
end

local function publish(s,layout)
    local doc,why,stats=reqscript(root..'rebind').migrate(s.source,layout,nil,nil,4096)
    if not doc then return nil,why end
    local next_rules=bindings(doc)
    if not same(s.rules,next_rules) then
        local manifest,png=reqscript(root..'brush').compile(doc)
        if not manifest then return nil,png end
        local ok,err=map().packs().preview(manifest,png)
        if not ok then return nil,err end
        s.rules=next_rules
        s.updates=s.updates+1
    end
    s.moved,s.skipped=stats.moved,stats.skipped
    return true
end

local function update(s)
    local issue=observe(s)
    if issue then
        -- Unload also calls stop() via the pack manager. Never publish across
        -- a site boundary, even if we happen to see the change first.
        map().packs().preview()
        return stop(issue)
    end
    if s.dirty then
        cancel(s)
        local job,why=map().scanFortJob{blocks_per_step=32}
        if not job then s.reason=why;return end
        s.dirty,s.job,s.reason=false,job,nil
        s.scans,s.steps=s.scans+1,0
    end
    if not s.job then return end
    s.steps=s.steps+1
    local layout,why=s.job:step()
    if why=='pending' then return end
    if why=='drawing' then return end
    s.job=nil
    if layout then
        local ok
        ok,why=publish(s,layout)
        if ok then s.reason=nil;return end
    elseif why=='no_enclosed_floor' then
        -- The final room opened. Withdraw this temporary channel only.
        -- Closing the wall later replays the original draft.
        local cleared,err=map().packs().preview()
        if cleared then
            s.rules=nil
            s.moved,s.skipped=0,#s.source.tiles+#s.source.zones
        else why=err end
    end
    s.reason=why or 'host_error'
    s.dirty=why=='busy' or why=='stale_scan' or why=='drawing'
end

local function schedule(s,frames)
    -- Tickets also invalidate callbacks that were queued before an editor
    -- opened and resumed before the previous timeout fired.
    local ticket={}
    s.ticket=ticket
    dfhack.timeout(frames,'frames',function()
        if current~=s or s.ticket~=ticket or s.paused then return end
        s.checks=s.checks+1
        local ok=pcall(update,s)
        if current~=s or s.ticket~=ticket or s.paused then return end
        if not ok then stop('host_error');return end
        schedule(s,s.job and 1 or poll)
    end)
end

function pause(value)
    local s=current
    if not s or s.paused==value then return true end
    s.paused=value==true
    s.ticket=nil
    if s.paused then
        if s.job then cancel(s);s.dirty=true end
    else schedule(s,1) end
    return true
end

-- Called only after the studio has successfully staged a preview. It does
-- not write a project, re-enable a pack, or change any installed archive.
function start(doc)
    stop()
    if type(dfhack.timeout)~='function' then return nil,'no_scheduler' end
    local s={checks=0,scans=0,steps=0,updates=0,paused=false,dirty=false,skipped=0}
    local ok,reason=pcall(function()
        s.source=copy(doc,0)
        assert(s.source.format=='aw-fort-project-1' and s.source.layout.anchor)
        s.rules=bindings(s.source)
        s.moved=#s.source.zones+#s.source.tiles
        return observe(s)
    end)
    if not ok or reason then return nil,reason or 'invalid_project' end
    if not next(s.rules) then return true end
    current=s
    schedule(s,poll)
    return true
end
