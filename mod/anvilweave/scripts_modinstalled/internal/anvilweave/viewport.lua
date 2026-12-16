--@ module=true
-- The UI grid and the map grid are independent in graphics mode. Only expose
-- fresh Lua values, never the live Viewport or a pointer to DF's map.
local ui=reqscript('internal/anvilweave/host-ui')
local hosts=reqscript('internal/anvilweave/hosts')

local function integer(n)
    return type(n)=='number' and math.tointeger(n)~=nil
end

local function map_rect()
    local v=ui.viewport()
    local w,h,d=hosts.dimensions()
    if not (v and integer(v.x1) and integer(v.y1) and integer(v.x2) and integer(v.y2)
        and integer(v.z) and v.x1<=v.x2 and v.y1<=v.y2 and v.z>=0 and v.z<d) then return end
    return {x1=v.x1,y1=v.y1,x2=v.x2,y2=v.y2,z=v.z,width=v.x2-v.x1+1,
        height=v.y2-v.y1+1,map_width=w,map_height=h}
end

function read()
    local ok,w,h=pcall(ui.window_size)
    if not ok or not integer(w) or not integer(h) or w<=0 or h<=0 then return end
    local left,top,width,height=0,0,w,h
    local valid,r=pcall(ui.interface_rect)
    if valid and r and integer(r.x1) and integer(r.y1) and integer(r.width) and integer(r.height) then
        left,top=math.max(0,r.x1),math.max(0,r.y1)
        width,height=math.min(w,r.x1+r.width)-left,math.min(h,r.y1+r.height)-top
        if width<=0 or height<=0 then return end
    end
    local available,map=pcall(map_rect)
    return {width=width,height=height,left=left,top=top,screen_width=w,screen_height=h,
        graphics=ui.graphics(),map=available and map or nil}
end

local function inside(m,x,y)
    return x>=0 and y>=0 and x<m.map_width and y<m.map_height and
        x>=m.x1 and y>=m.y1 and x<=m.x2 and y<=m.y2
end

function project(v,p)
    local m=v and v.map
    if m and p and integer(p.x) and integer(p.y) and p.z==m.z and inside(m,p.x,p.y) then
        return {x=p.x-m.x1,y=p.y-m.y1}
    end
    return nil
end

function unproject(v,x,y)
    local m=v and v.map
    if m and integer(x) and integer(y) and x>=0 and x<m.width and y>=0 and y<m.height
            and inside(m,x+m.x1,y+m.y1) then
        return {x=x+m.x1,y=y+m.y1,z=m.z}
    end
    return nil
end
