-- Stock Lua 5.3. Read-only host double for the Classic block observer.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local x,y,z=16,32,4
local full={size=16,x1=x,y1=y,x2=x+15,y2=y+15,z=z}
local w,h=32,48
local calls=0
local b={tiletype={},designation={},occupancy={}}
local host={}
function host.dimensions() return w,h,5 end
function host.tile_block(a,c,d)
    assert(a==x and c==y and d==z)
    calls=calls+1
    return b
end
local mod=setmetatable({
    reqscript=function(path)
        assert(path=='internal/anvilweave/hosts')
        return host
    end,
}, {__index=_G})
assert(loadfile(dir..'/../terrain.lua','t',mod))()
local snap=mod.snapshot
local rejected=0
local function reject(r)
    local data,why=snap(r)
    assert(not data and why=='terrain_unavailable')
    rejected=rejected+1
end

local expected={string.char(16,16)}
for i=0,15 do
    local t,d,o={},{},{}
    b.tiletype[i],b.designation[i],b.occupancy[i]=t,d,o
    for j=0,15 do
        local tt=i*16+j+256
        t[j],o[j],d[j]=tt,{building=0},{hidden=false,flow_size=0}
        expected[#expected+1]=string.char(0,0,tt%256,tt//256)
    end
end
local original=assert(snap(full))
assert(original==table.concat(expected) and #original==1026 and calls==1)
assert(snap(full)==original and calls==2)
local a,c=11,7
local d=b.designation[a][c]
local t=b.tiletype[a][c]
local o=b.occupancy[a][c]
local signatures={[original]=true}
local function different()
    local data=assert(snap(full))
    assert(not signatures[data])
    signatures[data]=true
    return data
end
d.liquid_type=1
assert(snap(full)==original)
d.outside=true
local open_sky=different()
assert(#open_sky==#original)
d.outside=1
assert(snap(full)==open_sky)
d.outside=0
assert(snap(full)==original)
d.outside=false
assert(snap(full)==original)
d.outside='yes'
reject(full)
d.outside=false
for i=1,7 do
    d.flow_size=i
    d.liquid_type=true
    local magma=different()
    d.liquid_type=1
    assert(snap(full)==magma)
    d.outside=true
    different()
    d.outside=false
    d.liquid_type=false
    local water=different()
    d.liquid_type=0
    assert(snap(full)==water)
    d.outside=1
    different()
    d.outside=0
end
d.flow_size=0
b.tiletype[a][c]=t+1
different()
b.tiletype[a][c]=t
o.building=2
different()
o.building=0
assert(snap(full)==original)

-- Changing concealed terrain leaves no evidence. Accessing a concealed
-- property or column is a test failure even if a pcall catches the error.
d.hidden=true
local fog=different()
assert(#fog==1023)
d.outside=1
assert(snap(full)==fog)
d.outside=0
b.tiletype[a][c]=t-1
d.flow_size=7
o.building=4
assert(snap(full)==fog)
d.hidden=1
assert(snap(full)==fog)
local reads=0
local trap={__index=function() reads=reads+1;error('unexpected read') end}
b.designation[a][c]=setmetatable({hidden=true},trap)
b.tiletype[a][c],b.occupancy[a][c]=nil,nil
setmetatable(b.tiletype[a],trap)
setmetatable(b.occupancy[a],trap)
assert(snap(full)==fog and reads==0)
setmetatable(b.tiletype[a],nil)
setmetatable(b.occupancy[a],nil)
b.designation[a][c],b.tiletype[a][c],b.occupancy[a][c]=d,t,o
d.hidden,d.flow_size,o.building=0,0,0
assert(snap(full)==original)

-- A partial map edge must never access beyond the supplied rectangle.
local edge={size=16,x1=x,y1=y,x2=x+1,y2=y+2,z=z}
w,h=x+2,y+3
reject(full)
local all=b
b=setmetatable({designation={}},trap)
for i=0,1 do
    b.designation[i]=setmetatable({[0]={hidden=1},{hidden=true},{hidden=true}},trap)
end
assert(snap(edge)==string.char(2,3)..string.rep(string.char(255),6) and reads==0)
b=nil
reject(edge)
b=all
w,h=32,48
local before=calls
for k,v in pairs{x1=x+1,y1=y-16,x2=x+16,y2=y-1,z=5,size=15} do
    local r={}
    for key,value in pairs(full) do r[key]=value end
    r[k]=v
    reject(r)
end
reject(nil)
reject({size=16,x1=0,y1=0,x2=1.5,y2=15,z=0})
assert(calls==before)
for k,v in pairs{hidden='false',flow_size=8,liquid_type=2} do
    d.hidden,d.flow_size,d.liquid_type=false,1,true
    d[k]=v
    reject(full)
end
d.hidden,d.flow_size=false,0
o.building=nil
reject(full)
o.building=0
b.tiletype[a][c]=0.5
reject(full)
b.tiletype[a][c]=t
local lookup=host.tile_block
host.tile_block=function() error('unavailable') end
reject(full)
host.tile_block=lookup
assert(snap(full)==original)
print(('PASS terrain snapshots, all liquid depths, occupancy, reveal, edge, %d rejected reads'):format(rejected))
