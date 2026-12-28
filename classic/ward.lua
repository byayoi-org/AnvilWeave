--@ module=true
-- Enclosed floor components have independent lifetimes even if their
-- walls touch. Geometry keys are world coordinates, never screen offsets.
local function key(x,y)return (x<<16)|y end
-- Cosmetic room tags keep the signed world-position fields out of the
-- exported sheet. They are labels, not identifiers for permissions.
local function site_tag()
    local site=reqscript('internal/anvilweave/host-site')
    local world,id=site.world_origin(),site.id()
    if type(world)~='string' or world=='' or type(id)~='number' or id<0 then return end
    local input=world..'/'..id..'/ward1'
    local hash=0xcbf29ce484222325
    for i=1,#input do hash=(hash~input:byte(i))*0x100000001b3 end
    return hash
end

function tag_source()
    local ok,salt=pcall(site_tag)
    return ok and salt or false
end

function pin(x,y,z,salt)
    if salt==nil then salt=tag_source() end
    if not salt then return end
    local n=(z<<32)|(y<<16)|x
    local h=(salt~n)*0x9e3779b97f4a7c15
    h=(h~(h>>32))*0x100000001b3
    return ('%016x'):format(h~(h>>29))
end

local function valid_pin(v)
    return v and #v==16 and v:match('^[a-f0-9]+$')
end
function parse(r,n)
    if r.style and not r.style:match('^[1-8]$') then return end
    if r.part=='zone' then
        if n~=4 or not r.style or not valid_pin(r.pin) then return end
        r.key='zone/'..r.pin
        r.alpha=255
        return r
    elseif r.part=='tile' then
        if n~=5 or not valid_pin(r.pin) or not r.at or
            not (r.face=='wall' or r.face=='floor' or r.face=='roof') then return end
        local x,y=r.at:match('^(%d%d?%d?)x(%d%d?%d?)$')
        if not x or tonumber(x)>127 or tonumber(y)>127 or
            r.at~=tonumber(x)..'x'..tonumber(y) then return end
        r.offset=key(tonumber(x),tonumber(y))
        r.key='tile/'..r.pin..'/'..r.face..'/'..r.at
        r.alpha=255
        return r
    end
    if r.style then n=n-1 end
    if r.part=='wall' or r.part=='roof' then
        local m=tonumber(r.mask)
        if n~=3 or not m or not math.tointeger(m) or m<0 or m>15 or tostring(m)~=r.mask then return end
        r.key=r.part..r.mask
    elseif r.part=='floor' and n==2 then r.key='floor'
    elseif r.part=='flag' and n==3 and (r.wind=='east' or r.wind=='west' or r.wind=='still') then
        r.key=r.wind
        r.animated=r.wind~='still'
    else return end
    if r.style then r.key=r.style..'/'..r.key end
    r.alpha=255
    return r
end

-- Compile the optional zones once. A pin can also have painted cells
-- without any zone. The original 33/36-rule pack takes no extra path.
function palette(set)
    local styles,locations={},{}
    local tagged=false
    for _,rule in pairs(set) do
        local r=rule.ward
        if r and r.pin then
            tagged=true
            local loc=locations[r.pin] or {}
            locations[r.pin]=loc
            if r.part=='zone' then loc.style=r.style
            else
                local tiles=loc[r.face] or {}
                tiles[r.offset]=rule
                loc[r.face]=tiles
            end
        elseif r and r.style then
            local s=styles[r.style] or {}
            s[r.key:sub(3)]=rule
            styles[r.style]=s
        end
    end
    for _,s in pairs(styles) do if not valid(s) then return nil end end
    for _,loc in pairs(locations) do
        if loc.style then
            loc.set=styles[loc.style]
            if not loc.set then return nil end
        end
    end
    if not tagged then return false end
    return locations
end

function valid(set)
    if not set.floor then return false end
    for i=0,15 do
        if not set['wall'..i] or not set['roof'..i] then return false end
    end
    if set.east or set.west or set.still then return set.east and set.west and set.still end
    return true
end

-- The neighboring row must cover the entire span, either with solid
-- cells or with bounded gaps. Visit only the intersecting gaps. Never
-- allocate a per-floor flood-fill table over a 128x128 room or a void.
local function left(row,x)
    local lo,hi=0,#row+1
    while hi-lo>1 do
        local i=(lo+hi)//2
        if row[i]<=x then lo=i else hi=i end
    end
    return lo
end

local function link(q,row,a,b)
    if not row then return false end
    local i=left(row,a)
    local closed=i>0 and row[#row]>=b
    if i==0 then i=1 end
    while i<#row and row[i]<b do
        local gap=row[i+1]-row[i]
        if gap>1 then
            local s=row.spans[i]
            if not s then closed=false
            elseif not s.seen then s.seen=true;q[#q+1]=s end
        end
        i=i+1
    end
    return closed
end

local function materialize(q,rows,grid,sample,view,work)
    local walls,floors={},{}
    local south,flags=-1,{}
    local function wall(x,y)
        local k=(x<<16)|y
        if walls[k] then return end
        if grid[k]=='G' then walls[k]='+';return end
        walls[k]='#'
        if y>=south then
            if y>south then flags={};south=y end
            flags[#flags+1]=k
        end
    end
    for _,r in ipairs(q) do
        local y,a,b=r.y,r.a,r.b
        if work then work:charge('rooms',b-a+1) end
        wall(a-1,y);wall(b+1,y)
        -- The entire 8-neighbor perimeter is needed for flag positions and
        -- shared walls even when only a small fraction is on screen.
        for j=y-1,y+1,2 do
            local row=rows[j]
            local i=left(row,a-2)+1
            while i<=#row and row[i]<=b+1 do
                wall(row[i],j)
                i=i+1
            end
        end
        if not view or y>=view.y1-1 and y<=view.y2+1 then
            if view then a,b=math.max(a,view.x1-1),math.min(b,view.x2+1) end
            for x=a,b do
                local k=(x<<16)|y
                if grid[k] or sample and sample(k) then floors[#floors+1]=k end
            end
        end
    end
    -- A wall-only crop still needs proof of a valid room. Never infer
    -- one from completely hidden, flooded, burning, or missing floors.
    if #floors==0 and view then
        for _,r in ipairs(q) do
            if work then work:charge('rooms',r.b-r.a+1) end
            for x=r.a,r.b do
                local k=(x<<16)|r.y
                if grid[k] or sample and sample(k) then floors[1]=k;break end
            end
            if floors[1] then break end
        end
    end
    if #floors>0 then
        table.sort(flags)
        return walls,floors,flags[(#flags+1)//2]
    end
end

-- Only gaps between actual wall pairs can be indoors. Traverse consecutive
-- horizontal spans, joining vertically across sector and map-block edges.
function split(grid,frame,sample,view,work)
    local rows={}
    local n=0
    for p in pairs(frame) do
        if work then
            if n%256==0 then work:charge('rooms',256) end
            n=n+1
        end
        local y=p%65536
        local row=rows[y] or {}
        row[#row+1]=p>>16
        rows[y]=row
    end
    local spans={}
    for y,row in pairs(rows) do
        table.sort(row)
        row.spans={}
        for i=2,#row do
            if work and (i-2)%256==0 then work:charge('rooms',math.min(256,#row-i+1)) end
            local a,b=row[i-1]+1,row[i]-1
            if a<=b and b-a<126 then
                local run={y=y,a=a,b=b}
                spans[#spans+1]=run
                row.spans[i-1]=run
            end
        end
    end
    local result={}
    for i,seed in ipairs(spans) do
        if work and (i-1)%256==0 then work:charge('rooms',math.min(256,#spans-i+1)) end
        if not seed.seen then
            local q,closed={seed},true
            local x1,x2,y1,y2=seed.a,seed.b,seed.y,seed.y
            seed.seen=true
            for _,r in ipairs(q) do
                if work then work:charge('rooms',r.b-r.a+1) end
                x1,x2=math.min(x1,r.a),math.max(x2,r.b)
                y1,y2=math.min(y1,r.y),math.max(y2,r.y)
                if not link(q,rows[r.y-1],r.a,r.b) then closed=false end
                if not link(q,rows[r.y+1],r.a,r.b) then closed=false end
            end
            if closed and x2-x1<126 and y2-y1<126 and (not view or
                x1<=view.x2+2 and y1<=view.y2+2 and x2>=view.x1-2 and y2>=view.y1-2) then
                local walls,floors,flag=materialize(q,rows,grid,sample,view,work)
                if walls then
                    -- More rooms than the entire export can hold on one
                    -- level cannot be reduced by any vertical grouping.
                    if work and not view and #result>=512 then return nil,'scan_limit' end
                    result[#result+1]={x=x1-1,y=y1-1,right=x2+1,bottom=y2+1,
                        floors=floors,walls=walls,flag=flag}
                end
            end
        end
    end
    -- Within one layer, the northwestern room wins ownership of common
    -- wall cells. The same order keeps reloads and cropped views stable.
    table.sort(result,function(a,b)
        if a.y~=b.y then return a.y<b.y end
        if a.x~=b.x then return a.x<b.x end
        if a.bottom~=b.bottom then return a.bottom<b.bottom end
        return a.right<b.right
    end)
    return result
end

local function coverage(parts,tagged)
    local points,flags={},{}
    local owners=tagged and {} or nil
    for _,p in ipairs(parts) do
        for k in pairs(p.walls) do
            points[k]=true
            if owners and not owners[k] then owners[k]=p end
        end
        for _,k in ipairs(p.floors) do
            points[k]=true
            if owners then owners[k]=p end
        end
        if p.flag then flags[p.flag]=true end
    end
    return points,flags,owners
end

function surfaces(grid,frame,below,lower,show,sample,subsample,view,tagged,work)
    local here,flags,owners=coverage(split(grid,frame,sample,view,work),tagged)
    local roof,unused,roofOwners={}
    if show then roof,unused,roofOwners=coverage(split(below,lower,subsample,view,work),tagged) end
    return here,flags,roof,owners,roofOwners
end


-- Link only unique, mutual best overlaps. Ambiguous splits/merges and
-- oversized combined boxes start independent runs, preserving all levels.
local function prefer(t,a,b,n)
    local m=t[a]
    if not m or n>m.n then t[a]={n=n,b=b}
    elseif n==m.n then m.b=nil end
end
local function builder(t,p,z)
    local b={x=p.x,y=p.y,z=z,right=p.right,bottom=p.bottom,parts={p}}
    t[#t+1]=b
    return b
end
local function extend(b,p)
    if not b or #b.parts>=4 then return end
    local x,y=math.min(p.x,b.x),math.min(p.y,b.y)
    local right,bottom=math.max(p.right,b.right),math.max(p.bottom,b.bottom)
    if right-x>=128 or bottom-y>=128 then return end
    b.x,b.y,b.right,b.bottom=x,y,right,bottom
    b.parts[#b.parts+1]=p
    return b
end

-- Keep the original per-room masks and level matches. Group two runs
-- only across a completed door between opposite usable floor cells. Both
-- jambs must be solid. Shared walls, exterior doors, floodgates and
-- diagonally adjacent rooms alone never imply a common building.
local function group_rooms(levels,doors,all,buildings,work)
    if not doors or not next(doors) then return end
    local parent={}
    local function root(b)
        while parent[b] do b=parent[b] end
        return b
    end
    local function connect(k,a,b,axis)
        if not a or not b or a==b then return end
        if a.walls[k]~='+' or b.walls[k]~='+' then return end
        if a.walls[k-axis]~='#' or a.walls[k+axis]~='#' or
           b.walls[k-axis]~='#' or b.walls[k+axis]~='#' then return end
        local u,v=root(a.run),root(b.run)
        if u~=v then parent[u]=v end
    end
    for z,cells in pairs(doors) do
        if levels[z] and #levels[z]>1 then
            local room={}
            for _,p in ipairs(levels[z]) do
                for i,k in ipairs(p.floors) do
                    if work and (i-1)%256==0 then work:charge('export',math.min(256,#p.floors-i+1)) end
                    room[k]=p
                end
            end
            for k in pairs(cells) do
                if work then work:charge('export',1) end
                connect(k,room[k-65536],room[k+65536],1)
                connect(k,room[k-1],room[k+1],65536)
            end
        end
    end
    if not next(parent) then return end
    -- Canonical IDs depend only on sorted geometry, independent of the
    -- order in which a host walks its buildings and z levels.
    local ids,count={},0
    for i,b in ipairs(all) do
        local r=root(b)
        if not ids[r] then count=count+1;ids[r]=count end
        buildings[i].group=ids[r]
    end
end


function export(levels,doors,work)
    local all,last,prev={},{},-2
    local zs={}
    for z in pairs(levels) do zs[#zs+1]=z end
    table.sort(zs)
    for _,z in ipairs(zs) do
        local prevAt,up,down={},{},{}
        if prev==z-1 then
            for _,p in ipairs(last) do for i,k in ipairs(p.floors) do
                if work and (i-1)%256==0 then work:charge('export',math.min(256,#p.floors-i+1)) end
                prevAt[k]=p
            end end
        end
        for _,p in ipairs(levels[z]) do
            local count={}
            for i,k in ipairs(p.floors) do
                if work and (i-1)%256==0 then work:charge('export',math.min(256,#p.floors-i+1)) end
                local below=prevAt[k]
                if below then count[below]=(count[below] or 0)+1 end
            end
            for below,n in pairs(count) do prefer(up,below,p,n);prefer(down,p,below,n) end
        end
        for _,p in ipairs(levels[z]) do
            local q=down[p] and down[p].b
            local b=q and up[q].b==p and extend(q.run,p)
            p.run=b or builder(all,p,z)
            if #all>512 then return nil,'scan_limit' end
        end
        last,prev=levels[z],z
    end
    if #all==0 then return nil,'no_enclosed_floor' end
    local ox,oy,oz,ex,ey,ez=65536,65536,65536,0,0,0
    local buildings,area={},0
    local salt=tag_source()
    for _,b in ipairs(all) do
        local w,h=b.right-b.x+1,b.bottom-b.y+1
        area=area+w*h*#b.parts
        if area>262144 then return nil,'scan_limit' end
        ox,oy,oz=math.min(ox,b.x),math.min(oy,b.y),math.min(oz,b.z)
        ex,ey,ez=math.max(ex,b.right),math.max(ey,b.bottom),math.max(ez,b.z+#b.parts-1)
        local data={width=w,height=h,levels={}}
        buildings[#buildings+1]=data
        for _,p in ipairs(b.parts) do
            local rows,inside={},{}
            for i,k in ipairs(p.floors) do
                if work and (i-1)%256==0 then work:charge('export',math.min(256,#p.floors-i+1)) end
                inside[k]=true
            end
            for y=b.y,b.bottom do
                if work then work:charge('export',w) end
                local row={}
                for x=b.x,b.right do
                    local k=key(x,y)
                    row[#row+1]=p.walls[k] or (inside[k] and 'o' or '.')
                end
                rows[#rows+1]=table.concat(row)
            end
            data.levels[#data.levels+1]=rows
            local id=pin(p.x,p.y,b.z+#data.levels-1,salt)
            if id then
                data.pins=data.pins or {}
                data.pins[#data.pins+1]=id
            end
        end
    end
    for i,b in ipairs(all) do
        buildings[i].x,buildings[i].y,buildings[i].z=b.x-ox,b.y-oy,b.z-oz
    end
    group_rooms(levels,doors,all,buildings,work)
    local data={format='aw-fort-1',width=ex-ox+1,height=ey-oy+1,depth=ez-oz+1,buildings=buildings}
    if salt then
        data.anchor={site=pin(0,0,0,salt),x=(ox+(salt&4095))%4096,
            y=(oy+((salt>>12)&4095))%4096,z=(oz+((salt>>24)&4095))%4096}
    end
    local ok,purpose=pcall(reqscript,'internal/anvilweave/ascii-v1/purpose')
    if ok and purpose and purpose.annotate then purpose.annotate(data,ox,oy,oz,work) end
    return data,nil,{x=ox,y=oy,z=oz}
end

