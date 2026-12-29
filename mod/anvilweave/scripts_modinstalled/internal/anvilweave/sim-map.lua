--@ module=true
local hosts,host,time
function bind(env)
    hosts,host,time=env.hosts,env.native(),env.clock
end
local function index(n) return math.type(n)=='integer' and n>=0 and n<=32767 end
local function point(x,y,z)
    return index(x) and index(y) and index(z) and hosts.valid_tile(x,y,z)
end
local function bounds(a)
    if type(a)~='table' or not point(a.x1,a.y1,a.z1) or not point(a.x2,a.y2,a.z2)
        or a.x1>a.x2 or a.y1>a.y2 or a.z1>a.z2 then return nil,'invalid_area' end
    local count=(a.x2//16-a.x1//16+1)*(a.y2//16-a.y1//16+1)*(a.z2-a.z1+1)
    if count>1024 then return nil,'area_too_large' end
    return count
end
local function read(client,a,x,y,z)
    local r={id=('%d/%d/%d'):format(x,y,z),block_x=x,block_y=y,z=z,tiles={},complete=true,visible=0}
    local crop={x1=math.max(a.x1,x*16),y1=math.max(a.y1,y*16),z1=z,
        x2=math.min(a.x2,x*16+15),y2=math.min(a.y2,y*16+15),z2=z}
    local visible={}
    for j=crop.y1,crop.y2 do for i=crop.x1,crop.x2 do
        local p={x=i,y=j,z=z}
        local explored=hosts.tile_visible(i,j,z)
        local tile=explored and client:tile(p)
        if tile and tile.visible then
            visible[j*32768+i]=tile
            r.visible=r.visible+1
            r.tiles[#r.tiles+1]=tile
        else
            if explored~=false then r.complete=false;r.reason='partial_terrain' end
            r.tiles[#r.tiles+1]={pos=p,visible=false}
        end
    end end
    if r.visible>0 then
        local ok,full=pcall(host.decorate,crop,visible)
        if not ok or full~=true then r.complete=false;r.reason=r.reason or 'partial_overlays' end
    end
    r.tick=time.tick()
    return r
end
function mapBlock(client,x,y,z)
    if not (index(x) and index(y) and point(x*16,y*16,z)) then return nil,'invalid_block' end
    local w,h=hosts.dimensions()
    return read(client,{x1=0,y1=0,x2=w-1,y2=h-1},x,y,z)
end
function mapBlocks(client,a,opt)
    opt=opt or {}
    local count,err=bounds(a)
    if not count then return nil,err end
    local offset,limit,v=opt.offset or 0,opt.limit or 1,opt.view
    if not index(offset) or offset>count or not index(limit) or limit<1 or limit>4 then return nil,'invalid_page' end
    if v and not point(v.x,v.y,v.z) then return nil,'invalid_view' end
    local x1,y1,x2,y2=a.x1//16,a.y1//16,a.x2//16,a.y2//16
    local focus
    if v and v.x>=a.x1 and v.x<=a.x2 and v.y>=a.y1 and v.y<=a.y2 and v.z>=a.z1 and v.z<=a.z2 then
        focus=(v.x//16-x1)+(x2-x1+1)*((v.y//16-y1)+(y2-y1+1)*(v.z-a.z1))
    end
    local out={rows={},next_offset=math.min(offset+limit,count),total=count,complete=true,scanned=0}
    for i=offset,out.next_offset-1 do
        -- Move the requested viewport block first without sorting a map-sized array.
        local n=focus and (i==0 and focus or i<=focus and i-1 or i) or i
        local x=x1+n%(x2-x1+1)
        local y=y1+(n//(x2-x1+1))%(y2-y1+1)
        local z=a.z1+n//(x2-x1+1)//(y2-y1+1)
        local block=read(client,a,x,y,z)
        out.complete=out.complete and block.complete
        out.scanned=out.scanned+#block.tiles
        out.rows[#out.rows+1]=block
    end
    out.done=out.next_offset==count
    return out
end
function mapLayers(client,opt)
    if type(opt)~='table' then return nil,'invalid_area' end
    local page,code=mapBlocks(client,opt.area,opt)
    if not page then return nil,code end
    page.layers={}
    for _,block in ipairs(page.rows) do
        local layer=page.layers[block.z] or {}
        layer[#layer+1]=block
        page.layers[block.z]=layer
    end
    return page
end
