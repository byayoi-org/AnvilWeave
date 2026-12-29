--@ module=true
-- Passive scalar reads. Vectors and native objects are borrowed within one page.
local lib='internal/anvilweave/'
local hosts,time,units,buildings,jobs,items,ui
local building_reader,job_reader
function bind(env)
    hosts,time,units,ui=env.hosts,env.clock,env.units,env.ui
    buildings,jobs,items=env.buildings,env.jobs,env.items
    job_reader=env.jobflow
end
local function optional(fn,...)
    local ok,v=pcall(fn,...)
    if ok then return v end
end
local function paused() return df.global.pause_state end
function state()
    local now=time.tick()
    local year,clock=time.calendar()
    return {id=0,tick=now,year=year,year_tick=clock,paused=optional(paused)}
end
function counts()
    local w=df.global.world
    local function count(v) return #v end
    local function squads() return #df.historical_entity.find(df.global.plotinfo.group_id).squads end
    return {active_units=#w.units.active,buildings=#buildings.all(),items_in_play=#items.in_play(),
        orders=optional(function()return count(w.manager_orders.all)end),squads=optional(squads)}
end
function rates()
    local fps,gfps=ui.simulation_rates()
    return {simulation_fps=fps,render_fps=gfps,source='host_calculated',paused=optional(paused)}
end
local function identity(raw)
    return optional(hosts.instance_stamp,raw)
end
local function first(v) return type(v)=='table' and not v[0] and 1 or 0 end
local function position(u)
    local x,y,z=hosts.unit_position(u)
    if x and y and z and hosts.valid_tile(x,y,z) and hosts.tile_visible(x,y,z) then return {x=x,y=y,z=z} end
end
local function unit(u,which,client)
    if not hosts.sim_visible(u) then return end
    if which=='animals' then
        if not hosts.sim_animal(u) then return end
    elseif which~='units' and not hosts.is_citizen(u) then return end
    local job=units.current_job(u)
    local row={id=u.id,histfig_id=units.figure_id(u),race=u.race,profession=u.profession,
        pos=position(u),job_id=job and job.id,alive=hosts.is_alive(u)}
    if which=='mood' then
        row.stress=optional(client.stress,client,u.id)
        row.emotion=optional(client.latestEmotion,client,u.id)
    end
    return row
end
local function building(b,which)
    local kind=df.building_type[buildings.kind(b)]
    if which=='workshops' and kind~='Workshop' and kind~='Furnace' then return end
    building_reader=building_reader or reqscript(lib..'buildings')
    return building_reader.describe(b)
end
function page(client,which,offset,budget)
    local is_job=which=='jobs' or which=='hauls'
    local out={rows={},tags={},scanned=0,skipped=0,next_offset=offset}
    local build=which=='buildings' or which=='workshops'
    local v,base,read,iterator
    if is_job then
        -- DF 53.18 exposes a linked list. Never hold its links across a yield.
        iterator=jobs.each()
        for i=1,offset do
            local j=iterator()
            if not j then out.shifted=true;break end
            if i==offset then out.previous=j.id end
        end
        job_reader=job_reader or reqscript(lib..'jobs')
        local describe=job_reader.describe
        read=function(j)
            local row=describe(j)
            -- A point read has no lifetime evidence. Its first_tick is
            -- always "now" and would produce a spurious delta every poll.
            row.first_tick=nil
            if which=='jobs' or row.hauling then return row end
        end
    else
        v=build and buildings.all() or df.global.world.units.active
        out.size,base=#v,first(v)
        if offset>0 and offset<=#v then out.previous=v[base+offset-1].id end
        read=build and building or unit
    end
    for i=offset,offset+budget-1 do
        local raw
        if is_job then raw=iterator() elseif i<#v then raw=v[base+i] end
        if not raw then out.done=true;break end
        out.last=raw.id
        out.scanned=out.scanned+1
        out.next_offset=i+1
        local ok,row=pcall(read,raw,which,client)
        if not ok then out.skipped=out.skipped+1
        elseif row then
            out.rows[#out.rows+1]=row
            out.tags[row.id]=identity(raw)
        end
    end
    if v then out.done=out.next_offset>=out.size else out.done=not not out.done end
    return out
end
function item_tag(id)
    local o=items.live(items.find(id))
    if o then return identity(o) end
end
function military()
    local g=df.global.plotinfo.group_id
    local ids=df.historical_entity.find(g).squads
    local out={rows={},done=true,skipped=0,scanned=0}
    for _,id in ipairs(ids) do
        if out.scanned==128 then out.truncated=true;break end
        local s=df.squad.find(id)
        if s and s.entity_id==g then
            out.rows[#out.rows+1]={id=id,positions=#s.positions,orders=#s.orders}
        else out.skipped=out.skipped+1 end
        out.scanned=out.scanned+1
    end
    return out
end

-- Read tile details only after the terrain module has checked fog of war.
function decorate(a,visible)
    local complete=true
    local ok,box=pcall(hosts.sim_box,a)
    if ok and box then
        for _,u in ipairs(box) do
            local x,y,z=hosts.unit_position(u)
            local row=x and z==a.z1 and visible[y*32768+x]
            if row and hosts.sim_visible(u) then
                row.units=row.units or {}
                if #row.units<64 then row.units[#row.units+1]=u.id else complete=false end
            end
        end
    else complete=false end
    local block=hosts.tile_block(a.x1,a.y1,a.z1)
    if block then
        local ids=block.items
        for i=0,math.min(#ids,512)-1 do
            local id=ids[first(ids)+i]
            local it=items.live(items.find(id))
            if it and it.flags.on_ground and not it.flags.hidden then
                local p=it.pos
                local tile=p.z==a.z1 and visible[p.y*32768+p.x]
                if tile then
                    tile.items=tile.items or {}
                    tile.items[#tile.items+1]=id
                end
            end
        end
        if #ids>512 then complete=false end
    end
    for _,r in pairs(visible) do
        local p=r.pos
        local b=buildings.at(p.x,p.y,p.z)
        if b then r.building_id=b.id end
        local plant=hosts.plant_at(p.x,p.y,p.z)
        if plant then r.plant_material=plant.material end
    end
    return complete
end
