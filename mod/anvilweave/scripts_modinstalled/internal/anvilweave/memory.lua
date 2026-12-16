-- One bounded, site-local timeline per producer. A pair shares a single record.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')
local host_site=reqscript('internal/anvilweave/host-site')

local stats=reqscript('internal/anvilweave/stats')
local data=reqscript('internal/anvilweave/data')
local prefix='anvilweave.memory/v1/'
local directory=prefix..'sources'
local year_ticks,capacity=403200,128
local max_id=2147483647
local function integer(v,maximum)
    return type(v)=='number' and math.tointeger(v) and v>=0 and v<=maximum
end
local function token(s)
    assert(type(s)=='string' and #s<=64 and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'expected a memory identifier of at most 64 letters, digits, _, . or -')
    return s
end
local function fields(t,allowed)
    assert(type(t)=='table' and not getmetatable(t),'expected plain memory options')
    for k in pairs(t) do assert(allowed[k],'unknown memory field '..tostring(k)) end
end
local function date(year,tick)
    assert(integer(year,max_id) and integer(tick,year_ticks-1),'invalid memory date')
    return year*year_ticks+tick
end
local function identity(target)
    local id=stats.unit_id(target)
    local u=host_api.find_unit(id)
    if not u or u.id~=id or not integer(host_units.figure_id(u),max_id) then return end
    return id,host_units.figure_id(u)
end

local stored={actor_id=true,actor_hf=true,target_id=true,target_hf=true,kind=true,tick=true,tag=true,value=true}
local function validate(r)
    fields(r,stored)
    token(r.kind)
    if r.tag~=nil then token(r.tag) end
    assert(integer(r.actor_id,max_id) and integer(r.actor_hf,max_id) and
        integer(r.tick,(max_id+1)*year_ticks-1) and
        (r.value==nil or integer(r.value,max_id)) and
        ((r.target_id==nil and r.target_hf==nil) or
         (integer(r.target_id,max_id) and integer(r.target_hf,max_id) and
          r.actor_id~=r.target_id and r.actor_hf~=r.target_hf)), 'invalid memory record')
end
local function check_list(list)
    local count=0
    assert(type(list)=='table' and not getmetatable(list),'invalid memory timeline')
    for i in pairs(list) do
        assert(integer(i,capacity) and i>0,'invalid memory index')
        count=count+1
    end
    for i=1,count do
        validate(list[i])
        assert(i==1 or list[i].tick<=list[i-1].tick,'invalid memory order')
    end
end
local function same(a,b)
    for k in pairs(stored) do if a[k]~=b[k] then return false end end
    return true
end
local function role(r,id,hf)
    if r.actor_id==id and r.actor_hf==hf then return 'actor',r.target_id,r.target_hf end
    if r.target_id==id and r.target_hf==hf then return 'target',r.actor_id,r.actor_hf end
end
local function snapshot(r,source,id,hf,now)
    local side,other,other_hf=role(r,id,hf)
    local out={source=source,unit_id=id,role=side,other_id=other,other_hf=other_hf,
        year=r.tick//year_ticks,year_tick=r.tick%year_ticks,age=now-r.tick}
    for k,v in pairs(r) do out[k]=v end
    return out
end

local write_fields={other=true,year=true,year_tick=true,tag=true,value=true}
local query_fields={source=true,kind=true,role=true,other=true,tag=true,max_age=true,min_age=true,limit=true}
function new()
    local book={}
    local sources,cache,site,last
    function book:clear()
        sources,cache,site,last=nil,nil,nil,nil
    end
    local function clock()
        assert(host_site.loaded(),'AnvilWeave: load a fortress site first')
        local now=date(host_time.calendar())
        local current=host_site.id()
        assert(integer(current,max_id),'invalid fortress site')
        if current~=site or last and now<last then book:clear() end
        site,last=current,now
        if not sources then
            local index=data.read(directory,{})
            assert(type(index)=='table' and not getmetatable(index),'invalid memory sources')
            for id,enabled in pairs(index) do token(id);assert(enabled==true,'invalid memory source') end
            sources,cache=index,{}
        end
        return now
    end
    local function timeline(owner)
        if not cache[owner] then
            local list=data.read(prefix..'mod/'..owner,{})
            check_list(list)
            cache[owner]=list
        end
        return cache[owner]
    end
    local function commit(owner,list)
        -- Publish the directory first. An interrupted first write can leave
        -- an empty timeline, never a hidden record or a false cache hit.
        if not sources[owner] then
            local index={[owner]=true}
            for id in pairs(sources) do index[id]=true end
            data.write(directory,index)
            sources=index
        end
        data.write(prefix..'mod/'..owner,list)
        cache[owner]=list
    end
    function book:add(owner,target,kind,opts)
        token(owner)
        token(kind)
        if opts==nil then opts={} end
        fields(opts,write_fields)
        local now=clock()
        local at=now
        if opts.year~=nil or opts.year_tick~=nil then at=date(opts.year,opts.year_tick) end
        assert(at<=now,'cannot remember a future event')
        local id,hf=identity(target)
        if not id then return nil,'unknown_unit' end
        local r={actor_id=id,actor_hf=hf,kind=kind,tick=at,tag=opts.tag,value=opts.value}
        if opts.other~=nil then
            r.target_id,r.target_hf=identity(opts.other)
            if not r.target_id then return nil,'unknown_other' end
        end
        validate(r)
        local list,inserted={},false
        for _,old in ipairs(timeline(owner)) do
            if old.tick<=now then
                if same(old,r) then return snapshot(old,owner,id,hf,now),false end
                if not inserted and old.tick<=at then
                    list[#list+1]=r
                    inserted=true
                end
                list[#list+1]=old
            end
        end
        if not inserted then
            if #list>=capacity then return nil,'too_old' end
            list[#list+1]=r
        end
        list[capacity+1]=nil
        commit(owner,list)
        return snapshot(r,owner,id,hf,now),true
    end
    function book:query(target,opts,latest)
        if opts==nil then opts={} end
        fields(opts,query_fields)
        if opts.source~=nil then token(opts.source) end
        if opts.kind~=nil then token(opts.kind) end
        if opts.tag~=nil then token(opts.tag) end
        assert(opts.role==nil or opts.role=='actor' or opts.role=='target','invalid memory role')
        if latest~=nil then
            token(latest)
            assert(opts.kind==nil and opts.limit==nil,'lastMemory already sets kind and limit')
        end
        local kind=latest or opts.kind
        local limit=latest and 1 or opts.limit
        assert(limit==nil or integer(limit,capacity) and limit>0,'invalid memory limit')
        local lo,hi=opts.min_age,opts.max_age
        assert((lo==nil or integer(lo,max_id)) and (hi==nil or integer(hi,max_id)) and
            (not lo or not hi or lo<=hi),'invalid memory age window')
        local now=clock()
        local id,hf=identity(target)
        if not id then return {} end
        local peer,peer_hf
        if opts.other~=nil then
            peer,peer_hf=identity(opts.other)
            if not peer then return {} end
        end
        local matches={}
        local function collect(owner)
            for i,r in ipairs(timeline(owner)) do
                local age=now-r.tick
                if hi and age>hi then break end
                local side,other,other_hf=role(r,id,hf)
                if side and age>=(lo or 0) and (not kind or kind==r.kind) and
                    (not opts.role or opts.role==side) and (not opts.tag or opts.tag==r.tag) and
                    (not peer or peer==other and peer_hf==other_hf) then
                    matches[#matches+1]={row=r,source=owner,index=i}
                    if limit==1 then break end
                end
            end
        end
        if opts.source then
            if sources[opts.source] then collect(opts.source) end
        else
            for source in pairs(sources) do collect(source) end
        end
        table.sort(matches,function(a,b)
            if a.row.tick~=b.row.tick then return a.row.tick>b.row.tick end
            if a.source~=b.source then return a.source<b.source end
            return a.index<b.index
        end)
        local out={}
        for i=1,math.min(#matches,limit or capacity) do
            local x=matches[i]
            out[i]=snapshot(x.row,x.source,id,hf,now)
        end
        return out
    end
    function book:forget(owner,target,kind)
        token(owner)
        token(kind)
        clock()
        local id,hf=identity(target)
        if not id or not sources[owner] then return 0 end
        local keep,n={},0
        for _,r in ipairs(timeline(owner)) do
            if r.kind==kind and role(r,id,hf) then n=n+1 else keep[#keep+1]=r end
        end
        if n>0 then commit(owner,keep) end
        return n
    end
    return book
end
