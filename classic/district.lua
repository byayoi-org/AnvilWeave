--@ module=true
-- A district consists of registered, co-located storeys. The editor only
-- emits data: each sector describes its cells and a rectangle in one PNG.
local function key(x,y)return (x<<16)|y end
local function pair(s,limit)
    if type(s)~='string' then return end
    local x,y=s:match('^(%d%d?)x(%d%d?)$')
    if not x or s~=tonumber(x)..'x'..tonumber(y) then return end
    x,y=tonumber(x),tonumber(y)
    if x<=limit and y<=limit then return x,y end
end

function parse(r,count)
    if not r.group or not r.group:match('^[0-7]$') then return end
    r.district,r.alpha=true,255
    if r.kind=='ridge' then
        local w,h=pair(r.size,32)
        if count~=3 or not w or w<3 or h<3 then return end
        r.w,r.h,r.key=w,h,r.group
    else
        local x,y=pair(r.at,31)
        if not x or not r.level or not r.level:match('^[1-4]$') then return end
        r.x,r.y,r.z=x,y,tonumber(r.level)
        r.key=r.group..'/'..r.level..'/'..r.at
        if r.kind=='sector' then
            local w,h=pair(r.size,8)
            if r.split then
                if r.split~='1' then return end
                count=count-1
            end
            if count~=6 or not w or w*h==0 or x%8~=0 or y%8~=0 then return end
            if not r.shape or #r.shape~=(w*h+1)//2 or r.shape:find('[^0-9a-f]') then return end
            r.w,r.h,r.codes=w,h,{}
            for i=1,#r.shape do
                local n=tonumber(r.shape:sub(i,i),16)
                if n>=12 or n%4==3 or (w*h%2==1 and i==#r.shape and n%4~=0) then return end
                r.codes[i*2-1],r.codes[i*2]=n//4,n%4
            end
        elseif r.kind=='vane' then
            if count~=5 or r.wind~='east' and r.wind~='west' and r.wind~='still' then return end
            r.key=r.key..'/'..r.wind
            r.animated=r.wind~='still'
        else return end
    end
    return r
end

-- Compute an exterior flood from all open boundary cells. Only walls and
-- completed gates stop it. The same definition applies to editor imports.
local function exterior(w,h,walls)
    local seen,q={},{}
    local function add(x,y)
        local k=key(x,y)
        if not walls[k] and not seen[k] then q[#q+1]=k;seen[k]=true end
    end
    for x=0,w-1 do add(x,0);add(x,h-1) end
    for y=0,h-1 do add(0,y);add(w-1,y) end
    for _,k in ipairs(q) do
        local x,y=k>>16,k%65536
        if x>0 then add(x-1,y) end
        if x+1<w then add(x+1,y) end
        if y>0 then add(x,y-1) end
        if y+1<h then add(x,y+1) end
    end
    return seen
end

local function assemble(g)
    local w,h=g.w,g.h
    if g.mixed or w<3 or h<3 or g.n<1 then return end
    if g.roof and (w~=g.roof.w or h~=g.roof.h) then return end
    for level=1,g.n do
        local f=g[level]
        if not f then return end
        f.wall,f.gap,f.points,f.border={},{},{},{}
        local walls,rooms={},{}
        for y=0,h-1 do for x=0,w-1 do
            local k=key(x,y)
            local block=f.parts[key(x-x%8,y-y%8)]
            if not block or block.w~=math.min(8,w-block.x) or block.h~=math.min(8,h-block.y) then return end
            local c=block.codes[1+y%8*block.w+x%8]
            if c==1 then
                f.wall[#f.wall+1]=k
                walls[k]=true
                if x==0 then f.border[-65536+y]=true end
                if x==w-1 then f.border[w*65536+y]=true end
                if y==0 then f.border[x*65536-1]=true end
                if y==h-1 then f.border[x*65536+h]=true end
            else
                f.gap[#f.gap+1]=k
                if c==2 then rooms[#rooms+1]=k end
            end
            if c~=0 then
                f.points[k]={label=block.key,dx=x%8,dy=y%8,roof=g.id,x=x,y=y,flag=f.flags[k]}
            end
        end end
        if #rooms==0 or #f.wall==0 then return end
        local open=exterior(w,h,walls)
        for _,k in ipairs(rooms) do if open[k] then return end end
        for k,v in pairs(f.flags) do
            if not walls[k] or not (v.east and v.west and v.still) then return end
        end
        f.first=f.wall[1]
        f.parts=nil
    end
    return true
end

function collect(groups,r,name)
    local g=groups[r.group]
    if not g then g={w=0,h=0,n=0,id=r.group,name=name};groups[r.group]=g end
    if r.kind=='ridge' then g.roof=r;return end
    local f=g[r.z] or {parts={},flags={}}
    g[r.z]=f
    g.n=math.max(g.n,r.z)
    local offset=key(r.x,r.y)
    if r.kind=='sector' then
        if g.split~=nil and g.split~=(r.split=='1') then g.mixed=true end
        g.split=r.split=='1'
        g.w,g.h=math.max(g.w,r.x+r.w),math.max(g.h,r.y+r.h)
        f.parts[offset]=r
    else
        local flag=f.flags[offset] or {}
        flag[r.wind]=r.key
        f.flags[offset]=flag
    end
end

function compile(groups)
    local ordered={}
    for i=0,7 do
        local g=groups[tostring(i)]
        if g then
            if not assemble(g) then return nil,'invalid_district',g.name end
            ordered[#ordered+1]=g
        end
    end
    return ordered
end

-- The first wall has no north or west neighbour. Check the current
-- elevation first; only a matching outline can trigger cross-Z reads.
local function starts(frame,all)
    local rows={}
    for k in pairs(frame) do
        if all or not frame[k-65536] and (k%65536==0 or not frame[k-1]) then rows[#rows+1]=k end
    end
    table.sort(rows)
    return rows
end

function project(groups,v,width,height,depth,frame,lower,read,roofs)
    local layouts,tops={},{}
    local seeds=starts(frame)
    local under=roofs and starts(lower) or {}
    local joined,joinedUnder
    local memo={}
    local function solid(k,z)
        if z==v.z then return frame[k] end
        if z==v.z-1 then return lower[k] end
        local id=(z<<32)|k
        if memo[id]==nil then memo[id]=read(k,z) or false end
        return memo[id]
    end
    local function hit(f,x,y,origin,z,split)
        for _,k in ipairs(f.wall) do if not solid(origin+k,z) then return false end end
        for _,k in ipairs(f.gap) do if solid(origin+k,z) then return false end end
        if split then return true end
        for delta in pairs(f.border) do
            local p=origin+delta
            if p>=0 and p>>16<width and p%65536<height and
                not (y==0 and p%65536==65535) and solid(p,z) then return false end
        end
        return true
    end
    local function match(g,i,base,anchors,dest)
        if base<0 or base+g.n>depth then return end
        local f=g[i]
        for _,a in ipairs(anchors) do
            local x,y=(a>>16)-(f.first>>16),a%65536-f.first%65536
            if x>=0 and y>=0 and x+g.w<=width and y+g.h<=height and x<=v.x2 and y<=v.y2
                and x+g.w>v.x1 and y+g.h>v.y1 then
                local origin=key(x,y)
                local ok=hit(f,x,y,origin,base+i-1,g.split)
                if ok then
                    for j=1,g.n do
                        if i~=j and not hit(g[j],x,y,origin,base+j-1,g.split) then ok=false;break end
                    end
                end
                if ok then
                    for k,p in pairs(f.points) do
                        local addr=origin+k
                        if not dest[addr] then dest[addr]=p end
                    end
                end
            end
        end
    end
    for _,g in ipairs(groups) do
        if g.split and not joined then
            joined=starts(frame,true)
            joinedUnder=roofs and starts(lower,true) or {}
        end
        local a,b=g.split and joined or seeds,g.split and joinedUnder or under
        for i=1,g.n do match(g,i,v.z-i+1,a,layouts) end
        if g.roof and #b>0 then match(g,g.n,v.z-g.n,b,tops) end
    end
    return layouts,tops
end

function direction()
    local ok,amount=pcall(function()return reqscript('internal/anvilweave/ascii-v1/wind').sample()end)
    if not ok or type(amount)~='number' or amount==0 then return 'still' end
    return amount>0 and 'east' or 'west'
end

-- Convert only visible building geometry to a relative, anonymous plan.
-- Never write unit data, global positions, world/site names or time.
function extract(box,levels,load)
    local ox,oy=box.x1,box.y1
    local width,height=box.x2-ox+1,box.y2-oy+1
    local left,right,top,bottom=width,-1,height,-1
    local data={}
    for level=1,levels do
        local grid,frame=load(level)
        if not grid then return nil,'no_map' end
        local walls,rows={},{}
        for x=0,width-1 do for y=0,height-1 do
            local world=key(ox+x,oy+y)
            if frame[world] then
                if x==0 and frame[world-65536] or x==width-1 and frame[world+65536]
                    or y==0 and oy>0 and frame[world-1] or y==height-1 and frame[world+1] then
                    return nil,'cut_wall'
                end
                walls[key(x,y)]=true
                left,right=math.min(left,x),math.max(right,x)
                top,bottom=math.min(top,y),math.max(bottom,y)
            end
        end end
        local open=exterior(width,height,walls)
        local has_room=false
        for y=0,height-1 do
            local row={}
            for x=0,width-1 do
                local k=key(x,y)
                local kind=grid[key(ox+x,oy+y)]
                if walls[k] then row[x+1]=kind=='G' and '+' or '#'
                elseif not open[k] and kind then row[x+1]='o';has_room=true
                else row[x+1]='.' end
            end
            rows[y+1]=table.concat(row)
        end
        if not has_room then return nil,'no_enclosed_floor' end
        data[level]=rows
    end
    local output={format='aw-layout-1',width=right-left+1,height=bottom-top+1,levels={}}
    for i,rows in ipairs(data) do
        local trimmed={}
        for j=top+1,bottom+1 do trimmed[#trimmed+1]=rows[j]:sub(left+1,right+1) end
        output.levels[i]=trimmed
    end
    return output
end

