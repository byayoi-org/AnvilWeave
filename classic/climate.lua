--@ module=true
-- Two outdoor colour planes, plus the visible loss of deposited powder
-- water. Reads only. Never infer melting from temperature, weather or season.
local root='internal/anvilweave/'
local seasons={'spring','summer','autumn','winter'}
local allowed={spring=true,summer=true,autumn=true,winter=true,thaw=true}
local THAW_LIFE,THAW_MAX=12,2048
local TINT_MAX=32768-THAW_MAX
local function uint(v)
    return type(v)=='number' and v>=0 and math.tointeger(v)~=nil
end

function parse(key)
    local body=type(key)=='string' and key:match('^climate%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and allowed[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then
        r.alpha=r.alpha or (r.kind=='thaw' and 200 or 38)
        return r
    end
end

-- One turn of the calendar has four intervals. Quantise the crossfade to
-- 240 steps per interval. A changed clock need not dirty every visible cell.
local function phase(rules,t)
    if not uint(t) then return end
    local i=(t//100800)%4
    local b=(t%100800+210)//420
    return rules[seasons[i+1]],240-b,rules[seasons[(i+1)%4+1]],b
end

local function enum(values,name)
    local n=values[name]
    if uint(n) and (values[n]==nil or values[n]==name) then return n end
end
local function kinds()
    return enum(df.block_square_event_type,'material_spatter'),
           enum(df.builtin_mats,'WATER'),enum(df.matter_state,'Powder')
end
local function read_time(fn)
    local ok,v=pcall(fn)
    if ok and uint(v) then return v end
end

-- An incomplete observation is unknown, not zero. In particular an
-- oversized or unavailable event vector must never trigger a thaw.
local function powders(block,c)
    local events=block.block_events
    if not events or #events>c.remaining then return end
    c.remaining=c.remaining-#events
    local amounts={}
    for _,e in ipairs(events) do
        if e:getType()==c.spatter and e.mat_type==c.water and e.mat_state==c.powder then
            if not e.amount or #amounts>=4 then return end
            amounts[#amounts+1]=e.amount
        end
    end
    return amounts
end

local function sum(amounts,i,j)
    local total=0
    for n=1,#amounts do
        local column=amounts[n][i]
        local a=column and column[j]
        if not uint(a) or a>255 then return end
        total=total+a
    end
    return total
end

-- The sparse history holds only positive amounts and unexpired responses.
-- Keys are local to the current elevation and drop out on camera exit.
local function update(c,k,amount)
    if amount==nil then return end
    if amount>0 then c.amounts[k]=amount end
    local old=c.previous[k] or 0
    local since=c.fading[k]
    if amount<old then since=c.now
    elseif amount>old then since=nil end
    if since and c.now-since<THAW_LIFE and c.count<THAW_MAX then
        c.starts[k]=since
        c.count=c.count+1
    end
end

local function scan(host,v,tint,c)
    local w,h,depth=host.dimensions()
    local x1,y1,x2,y2,z=v.x1,v.y1,v.x2,v.y2,v.z
    if not (uint(w) and uint(h) and uint(depth) and uint(x1) and uint(y1)
        and uint(x2) and uint(y2) and uint(z)) or w>65536 or h>65536 or depth>65536
        or x1>x2 or y1>y2 or x2>=w or y2>=h or z>=depth or (x2-x1+1)*(y2-y1+1)>65536
        or (x2//16-x1//16+1)*(y2//16-y1//16+1)>1024 then return end
    local cells=tint and {} or nil
    for bx=x1//16,x2//16 do
        for by=y1//16,y2//16 do
            if not cells and not c then return end
            local b=host.tile_block(bx*16,by*16,z)
            if b and b.designation then
                local amounts
                if c then
                    local ok,list=pcall(powders,b,c)
                    if ok and list and (#list>0 or c.tracking) then amounts=list end
                end
                if cells or amounts then
                    local ya,yb=math.max(y1,by*16),math.min(y2,by*16+15)
                    for x=math.max(x1,bx*16),math.min(x2,bx*16+15) do
                        local col=b.designation[x%16]
                        for y=ya,yb do
                            local d=col and col[y%16]
                            if d and (d.hidden==false or d.hidden==0) then
                                local k=(x<<16)|y
                                if cells and (d.outside==true or d.outside==1) then
                                    if #cells==TINT_MAX then cells=nil else cells[#cells+1]=k end
                                end
                                if amounts and d.flow_size==0 then update(c,k,sum(amounts,x%16,y%16)) end
                            end
                        end
                    end
                end
            end
        end
    end
    return cells
end

function compile(spec)
    local keys,lines,rules={},spec.lines or {},{}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x~=y then return x<y end
        return a<b
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if spec.format~=10 or not r then return nil,'unknown_rule',k end
        if rules[r.kind] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host,clock=reqscript(root..'hosts'),reqscript(root..'host-time')
    local layer,thaw=spec.layer or 0,rules.thaw
    local prev_time,prev_z,prev_kind,snow,starts
    local last={}
    local function project(v)
        local a,u,b,w=phase(rules,read_time(clock.year_tick))
        local c
        if thaw and thaw.opacity>0 then
            local now=read_time(clock.tick)
            local ok,spatter,water,powder=pcall(kinds)
            if now and ok and spatter and water and powder then
                local signature=spatter..'/'..water..'/'..powder
                local keep=signature==prev_kind and prev_z==v.z and prev_time and now>=prev_time and now-prev_time<=THAW_LIFE
                c={now=now,signature=signature,spatter=spatter,water=water,powder=powder,remaining=8192,
                    previous=keep and snow or {},fading=keep and starts or {},amounts={},starts={},count=0}
                c.tracking=next(c.previous) or next(c.fading)
            end
        end
        local current,edits={},{}
        local cells=scan(host,v,(a and a.opacity>0) or (b and b.opacity>0),c)
        local function add(k,pass,r,opacity)
            local id=(pass<<48)|(v.z<<32)|k
            -- A single integer records both the season and opacity.
            local state=r.tag*256+opacity
            current[id]=state
            if last[id]~=state then
                edits[#edits+1]={id='g'..id,atlas='art',variant_id=tostring(k),x=k>>16,y=k&65535,
                    z=v.z,index=r.index,opacity=opacity,layer=layer,climate_pass=pass}
            end
        end
        if c then
            for k,since in pairs(c.starts) do
                local opacity=(thaw.opacity*(THAW_LIFE-c.now+since)+THAW_LIFE//2)//THAW_LIFE
                if opacity>0 then add(k,0,thaw,opacity) end
            end
        end
        if cells then
            -- Keep a uniform tint. Never cover only the first part of a map.
            if #cells>TINT_MAX//2 then
                if w>=u then a,u=nil,0;w=240 else b,w=nil,0;u=240 end
            end
            local function paint(r,weight,pass)
                if not r then return end
                local opacity=(r.opacity*weight+120)//240
                if opacity>0 then for _,k in ipairs(cells) do add(k,pass,r,opacity) end end
            end
            paint(a,u,1)
            paint(b,w,2)
        end
        return current,edits,c
    end
    for i,name in ipairs(seasons) do if rules[name] then rules[name].tag=i end end
    if thaw then thaw.tag=0 end
    return function(v)
        local ok,current,edits,c=pcall(project,v)
        if not ok then current,edits,c={},{},nil end
        prev_time,prev_z,prev_kind=c and c.now,v.z,c and c.signature
        snow,starts=c and c.amounts,c and c.starts
        local removed={}
        for id in pairs(last) do if not current[id] then removed[#removed+1]='g'..id end end
        last=current
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
