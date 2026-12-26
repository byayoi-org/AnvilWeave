--@ module=true
-- Optional Classic region observer. Only snapshot bytes leave this function.
local host=reqscript('internal/anvilweave/hosts')
local pack,integer=string.pack,math.tointeger
local HIDDEN=string.char(255)

local function coord(n)
    return type(n)=='number' and integer(n) and n>=0 and n<=32767
end

local seasons={[0]='spring','summer','autumn','winter'}
local function current() return df.global.cur_season end
function season()
    local ok,n=pcall(current)
    if ok and type(n)=='number' then return seasons[n] end
end

-- Prefix-free encoding. Hidden cells contribute one flag only.
local function append(parts,b,left,top,right,bottom)
    for i=left,right do
        local designations=b.designation[i]
        local tiles,occupancy
        for j=top,bottom do
            local d=designations[j]
            local hidden=d.hidden
            if hidden==true or hidden==1 then
                parts[#parts+1]=HIDDEN
            elseif hidden==false or hidden==0 then
                if not tiles then tiles,occupancy=b.tiletype[i],b.occupancy[i] end
                local t,building,flow=tiles[j],occupancy[j].building,d.flow_size
                if type(t)~='number' or type(building)~='number'
                    or type(flow)~='number' or flow<0 or flow>7 then return end
                -- A dry tile can retain an irrelevant liquid type bit.
                if flow>0 then
                    local kind=d.liquid_type
                    if kind==true or kind==1 then flow=flow+8
                    elseif kind~=false and kind~=0 then return end
                end
                -- Reuse a spare bit so the revision changes when a roof is
                -- removed without increasing the size of any cell snapshot.
                local outside=d.outside
                if outside==true or outside==1 then flow=flow+16
                elseif outside~=false and outside~=0 and outside~=nil then return end
                -- pack also rejects fractional values and enum overflow.
                parts[#parts+1]=pack('<BBi2',flow,building,t)
            else
                return
            end
        end
    end
    return true
end

-- Read facing strips, and only for 8-way rules the four corner cells.
-- An unavailable neighbor has no disclosed material.
local function strip(parts,x,y,z,dx,dy)
    local b=host.tile_block(x-x%16,y-y%16,z)
    if not b then
        parts[#parts+1]=HIDDEN:rep(dx+dy+1)
        return true
    end
    return append(parts,b,x%16,y%16,x%16+dx,y%16+dy)
end

local function read(r,neighbors)
    if type(r)~='table' or getmetatable(r) or r.size~=16 then return end
    local x,y,z,x2,y2=r.x1,r.y1,r.z,r.x2,r.y2
    if not (coord(x) and coord(y) and coord(z) and coord(x2) and coord(y2))
        or x%16~=0 or y%16~=0 or x2<x or y2<y or x2-x>=16 or y2-y>=16 then return end
    local w,h,depth=host.dimensions()
    if x2>=w or y2>=h or z>=depth then return end
    local b=host.tile_block(x,y,z)
    if not b then return end

    local dx,dy=x2-x,y2-y
    local parts={pack('BB',dx+1,dy+1)}
    if not append(parts,b,0,0,dx,dy) then return end
    if neighbors then
        if y>0 and not strip(parts,x,y-1,z,dx,0) then return end
        if x2+1<w and not strip(parts,x2+1,y,z,0,dy) then return end
        if y2+1<h and not strip(parts,x,y2+1,z,dx,0) then return end
        if x>0 and not strip(parts,x-1,y,z,0,dy) then return end
        if neighbors==8 then
            if x>0 and y>0 and not strip(parts,x-1,y-1,z,0,0) then return end
            if x2+1<w and y>0 and not strip(parts,x2+1,y-1,z,0,0) then return end
            if x2+1<w and y2+1<h and not strip(parts,x2+1,y2+1,z,0,0) then return end
            if x>0 and y2+1<h and not strip(parts,x-1,y2+1,z,0,0) then return end
        end
    end
    return table.concat(parts)
end

local function capture(r,neighbors)
    local ok,data=pcall(read,r,neighbors)
    if not ok or not data then return nil,'terrain_unavailable' end
    return data
end

function snapshot(r) return capture(r,false) end
function snapshot4(r) return capture(r,true) end
function snapshot8(r) return capture(r,8) end
