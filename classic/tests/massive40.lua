-- Deterministic stress sets. Shared read-only empty cells avoid allocating
-- a 4-million-object mock. No runtime timing thresholds are asserted.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,_,clear=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
local modules,blocks,registry={},{},{}
local function script(name)return modules[name:match('[^/]+$')] or host.reqscript(name)end
for _,name in ipairs{'ward','keep'}do
    local scope=setmetatable({reqscript=script},{__index=host})
    assert(loadfile(dir..'/../'..name..'.lua','t',scope))()
    modules[name]=scope
end
local keep=modules.keep
function map.dimensions()return 1024,1024,8 end
function buildings.all()return {}end
df.construction={get_vector=function()return registry end}

local reads=0
local d={hidden=false,flow_size=0,outside=true}
local o={building=0,item=false}
local tile,oc,des={},{},{}
local tracked=setmetatable({},{__index=function()reads=reads+1;return d end})
for i=0,15 do
    oc[i]={}
    tile[i]={}
    des[i]=tracked
    for j=0,15 do tile[i][j],oc[i][j]=1,o end
end
local empty={tiletype=tile,occupancy=oc,designation=des}
local function index(x,y,z)return z*4096+(x//16)*64+y//16 end
function map.tile_block(x,y,z)return blocks[index(x,y,z)] or empty end
local function wall(x,y,z)
    local id=index(x,y,z)
    local b=blocks[id]
    if not b then
        b={tiletype={},occupancy=oc,designation=des}
        for i=0,15 do b.tiletype[i]=tile[i] end
        blocks[id]=b
    end
    local i=x%16
    if b.tiletype[i]==tile[i] then b.tiletype[i]=setmetatable({},{__index=tile[i]}) end
    b.tiletype[i][y%16]=14
    registry[#registry+1]={pos={x=x,y=y,z=z}}
end
local function wallbox(x,y,z,n)
    for i=0,n-1 do wall(x+i,y,z);wall(x+i,y+n-1,z)end
    for j=1,n-2 do wall(x,y+j,z);wall(x+n-1,y+j,z)end
end

local rules={['keep[kind:ward,part:floor]']=32}
for i=0,15 do
    rules['keep[kind:ward,part:wall,mask:'..i..']']=i
    rules['keep[kind:ward,part:roof,mask:'..i..']']=16+i
end
local function run(name,nx,ny,nz,sx,sy,width)
    blocks,registry={},{}
    for z=1,nz do for i=0,nx-1 do for j=0,ny-1 do
        wallbox(i*sx,j*sy,z,width)
    end end end
    collectgarbage()
    reads=0
    local start=os.clock()
    local f=assert(keep.scan_fort())
    local scan=os.clock()-start
    assert(f.width==(nx-1)*sx+width and f.height==(ny-1)*sy+width and f.depth==nz)
    assert(#f.buildings==nx*ny)
    assert(reads==nx*ny*nz*width*width)
    local row=string.rep('#',width)
    local inner='#'..string.rep('o',width-2)..'#'
    for i,b in ipairs(f.buildings)do
        assert(#b.levels==nz and b.x==(i-1)%nx*sx and b.y==(i-1)//nx*sy and b.z==0)
        for _,level in ipairs(b.levels)do
            assert(#level==width)
            for j,line in ipairs(level)do assert(line==((j==1 or j==width) and row or inner)) end
        end
    end
    f=nil
    collectgarbage()
    reads=0
    local draw=assert(keep.compile{format=10,columns=16,rules=rules})
    local visible={}
    start=os.clock()
    for _,offset in ipairs{0,1,15,16,40,41,0} do
        local v={x1=offset,y1=offset,x2=offset+149,y2=offset+65,z=nz}
        local add,remove=draw(v)
        for _,id in ipairs(remove or {})do assert(visible[id]);visible[id]=nil end
        for _,p in ipairs(add or {})do visible[p.id]=p end
        local count=0
        for _,p in pairs(visible) do
            count=count+1
            assert(p.z==nz and p.x>=v.x1 and p.x<=v.x2 and p.y>=v.y1 and p.y<=v.y2)
            assert(p.x%sx<width and p.y%sy<width)
        end
        local expected=0
        for x=v.x1,v.x2 do for y=v.y1,v.y2 do
            if x%sx<width and y%sy<width then expected=expected+1 end
        end end
        assert(count==expected,count..' vs '..expected)
    end
    local elapsed=os.clock()-start
    print(('PASS massive40 %s %dx%dx%d %d rooms %d constructions, scan %.1f ms, 7 pans %.1f ms, %d designation reads'):format(
        name,(nx-1)*sx+width,(ny-1)*sy+width,nz,nx*ny,#registry,scan*1000,elapsed*1000,reads))
end
run('dense',32,16,4,12,12,11)
run('sparse',32,16,4,32,65,9)
run('long',4,4,1,128,128,128)

