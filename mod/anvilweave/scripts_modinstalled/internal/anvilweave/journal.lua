-- Per-map diagnostic journal. Only bounded display data crosses into history.
--@ module=true
local host_time=reqscript('internal/anvilweave/host-time')
local capacity,per_mod=256,32
local ranks={debug=1,info=2,warn=3,error=4}
local kinds={log=true,watch=true,trace=true}
local function tick()
    -- Some failures occur outside a loaded map. Logging must still work.
    local ok,value=pcall(host_time.tick)
    return ok and value or 0
end

-- Some existing clients log native DF text. Keep the console representation
-- unchanged and store a single printable UTF-8 line for the UI and report.
function line(s)
    local clipped=#s>512
    if clipped then s=s:sub(1,512) end
    s=s:gsub('%c',' ')
    local len,pos=utf8.len(s)
    if not len and clipped and pos>509 and s:byte(pos)>=194 then
        s=s:sub(1,pos-1)
    elseif not len then
        s=dfhack.df2utf and dfhack.df2utf(s) or s:gsub('[\128-\255]','?')
    end
    s=s:gsub('\237[\160-\191][\128-\191]','?')
    return clipped and s..'...' or s
end

local function ring()
    return {count=0}
end
local function push(t,row)
    t[t.count%capacity+1]=row
    t.count=t.count+1
end
local function copy(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end

function new()
    local j={revision=0,epoch=0}
    local logs,traces,watches,watch_count,stack,seq
    function j:reset()
        logs,traces,watches,watch_count,seq=ring(),ring(),{},0,0
        stack=setmetatable({},{__mode='k'})
        self.epoch,self.revision,self.tracing=self.epoch+1,self.revision+1,false
        self.trace_owner=nil
    end
    j:reset()

    local function row(owner,kind,level,existing)
        seq=seq+1
        j.revision=j.revision+1
        if existing then
            existing.seq,existing.tick=seq,tick()
            return existing
        end
        return {owner=owner,kind=kind,level=level,seq=seq,tick=tick()}
    end
    function j:log(owner,level,text)
        assert(ranks[level],'expected debug, info, warn or error')
        local r=row(owner,'log',level)
        r.message=line(text)
        local parent=stack[coroutine.running()]
        if parent then r.parent=parent.seq end
        push(logs,r)
    end

    function j:watch(owner,key,value)
        assert(#key<=96,'watch key exceeds 96 bytes')
        local t=type(value)
        assert(t=='boolean' or t=='number' and value>-math.huge and value<math.huge
            or t=='string' and #value<=240 and utf8.len(value) and not value:find('%c')
                and not value:find('\237[\160-\191]'),
            'expected a boolean, finite number or single-line UTF-8 value up to 240 bytes')
        local set=watches[owner] or {size=0,items={}}
        local prev=set.items[key]
        if prev and prev.value==value then return true end
        if not prev then
            if set.size>=per_mod or watch_count>=capacity then return false,'watch limit reached' end
            set.size,watch_count=set.size+1,watch_count+1
        end
        -- Watches retain only the latest value. Snapshots expose copies.
        local r=row(owner,'watch','info',prev)
        r.key,r.value,r.changes=key,value,prev and prev.changes+1 or 0
        set.items[key],watches[owner]=r,set
        return true
    end
    function j:unwatch(owner,key)
        local set=watches[owner]
        if not set or not set.items[key] then return false end
        set.size,watch_count,set.items[key]=set.size-1,watch_count-1,nil
        if set.size==0 then watches[owner]=nil end
        self.revision=self.revision+1
        return true
    end
    function j:clear(owner)
        if not watches[owner] then return end
        watch_count=watch_count-watches[owner].size
        watches[owner]=nil
        self.revision=self.revision+1
    end

    function j:set_trace(on,scope)
        assert(type(on)=='boolean','expected a trace switch')
        assert(on or scope==nil,'trace off takes no mod ID')
        self.trace_owner=scope
        self.tracing,self.revision=on,self.revision+1
        return on
    end

    -- Keep per-coroutine ancestry, never callback arguments or results.
    local function trace(owner,label,source,outcome,level)
        local parent=stack[coroutine.running()]
        local r=row(owner,'trace',level)
        r.label,r.source,r.outcome=line(label),source,outcome
        r.scope=j.trace_owner
        if parent then r.parent=parent.seq end
        push(traces,r)
        return r,parent
    end
    function j:begin(entry,source)
        if self.trace_owner and self.trace_owner~=entry.owner.id and self.trace_owner~=source
                and not stack[coroutine.running()] then return end
        local r,parent=trace(entry.owner.id,entry.label,source,'running','info')
        local thread=coroutine.running()
        stack[thread]=r
        return {row=r,previous=parent,start=os.clock()}
    end
    function j:finish(frame,ok)
        local r=frame.row
        stack[coroutine.running()]=frame.previous
        r.outcome,r.level=ok and 'ok' or 'failed',ok and 'info' or 'error'
        r.ms=math.max(0,(os.clock()-frame.start)*1000)
        self.revision=self.revision+1
    end
    function j:failure(entry,source,message,frame)
        local r=row(entry.owner.id,'log','error')
        r.label,r.source=line(entry.label),source
        r.message=line(message:sub(1,513):match('^[^\r\n]*'):gsub('^.*[/\\]([^/\\]+%.lua:%d+: )','%1'))
        if r.message=='' then r.message='Callback failed' end
        r.parent=frame and frame.row.seq
        push(logs,r)
    end
    function j:event(owner,label,outcome,issue,reason)
        if self.trace_owner and self.trace_owner~=owner and not stack[coroutine.running()] then return end
        local r=trace(owner,label,nil,outcome,issue and 'warn' or 'info')
        if reason then r.reason=line(reason) end
    end

    function j:snapshot(owner,opts)
        if opts==nil then opts={} end
        assert(type(opts)=='table' and not getmetatable(opts),'expected debug options')
        for k in pairs(opts) do
            assert(k=='kind' or k=='level' or k=='limit','unknown debug option')
        end
        assert(opts.kind==nil or kinds[opts.kind],'expected log, watch or trace')
        assert(opts.level==nil or ranks[opts.level],'expected debug, info, warn or error')
        local limit=opts.limit
        assert(limit==nil or math.type(limit)=='integer' and limit>0 and limit<=capacity*3,
            'expected a limit from 1 to 768')
        local entries={}
        local function add(r)
            if (not owner or owner==r.owner or r.kind=='trace' and (owner==r.source or owner==r.scope))
                    and (not opts.level or ranks[r.level]>=ranks[opts.level]) then
                entries[#entries+1]=r
            end
        end
        if not opts.kind or opts.kind=='log' then for _,r in ipairs(logs) do add(r) end end
        if not opts.kind or opts.kind=='trace' then for _,r in ipairs(traces) do add(r) end end
        if not opts.kind or opts.kind=='watch' then
            for _,set in pairs(watches) do for _,r in pairs(set.items) do add(r) end end
        end
        table.sort(entries,function(a,b) return a.seq>b.seq end)
        local n=#entries
        for i=n,1,-1 do
            if limit and i>limit then entries[i]=nil else entries[i]=copy(entries[i]) end
        end
        return {entries=entries,scope=owner,matched=n,tracing=self.tracing,trace_owner=self.trace_owner,
            revision=self.revision,
            overwritten_logs=math.max(0,logs.count-capacity),
            overwritten_traces=math.max(0,traces.count-capacity)}
    end
    return j
end
