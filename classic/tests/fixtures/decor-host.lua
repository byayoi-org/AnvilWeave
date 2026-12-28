-- Shared simulated host for the decor projectors. No process or game files.
local dir=...
local function enum(names)
    local t={}
    for k in names:gmatch('%S+') do t[#t+1]=k;t[k]=#t end
    return t
end
local zones={}
local world={units={active={}},event={fires={}},buildings={other={ACTIVITY_ZONE=zones}}}
local b={tiletype={},occupancy={},designation={}}
local sites={}
local constructions={}
local function reset()
    world.units.active,world.event.fires={},{}
    for k in pairs(zones) do zones[k]=nil end
    for k in pairs(constructions) do constructions[k]=nil end
    sites={}
    for x=0,15 do
        b.tiletype[x],b.occupancy[x],b.designation[x]={},{},{}
        for y=0,15 do
            b.tiletype[x][y]=1
            b.occupancy[x][y]={building=0,item=false}
            b.designation[x][y]={hidden=false,flow_size=0,outside=false}
        end
    end
end
local df={
    global={world=world},
    tiletype_shape=enum('FLOOR WALL RAMP'),
    tiletype_material=enum('STONE SOIL FROZEN_LIQUID CONSTRUCTION GRASS_LIGHT LAVA_STONE FEATURE MINERAL TREE'),
    tiletype={attrs={}},
    civzone_type=enum('Bedroom DiningHall Dormitory Office Tomb Barracks MeetingHall Pen'),
    item_type=enum('FOOD PLANT DRINK FISH MEAT SEEDS'),
    job_type=enum('PrepareMeal Eat Drink DrinkItem ConstructBuilding Dig Rest Sleep'),
    job_role_type={Reagent=1},building_item_role_type={PERM=1,TEMP=0},
    building_type=enum('Chair Cabinet Table Workshop Furnace Bed Stockpile TradeDepot FarmPlot Bridge RoadPaved RoadDirt'),
    workshop_type=enum('Kitchen Still Loom'),
    construction={find=function(p) return constructions[p.x*16+p.y] end},
}
for i,m in ipairs(df.tiletype_material) do
    df.tiletype.attrs[i]={shape=1,material=i}
    df.tiletype.attrs[i+10]={shape=2,material=i}
end
df.tiletype.attrs[21]={shape=3,material=1}
local deps={
    hosts={dimensions=function()return 16,16,3 end,tile_block=function(x,y,z)return z==1 and b end,
        unit_position=function(u)return u.pos.x,u.pos.y,u.pos.z end,
        is_active=function(u)return not u.off end,is_alive=function(u)return not u.dead end,
        is_citizen=function(u)return not u.visitor end},
    ['host-buildings']={at=function(x,y)return sites[b.occupancy[x][y].building] end,
        complete=function(x)return not x.planned end,is_actual=function(x)return not x.abstract end,
        kind=function(x)return df.building_type[x.kind] end,subtype=function(x)return df.workshop_type[x.subtype] end,
        contains=function(o,x,y)return (not o.holes or not o.holes[x*16+y])
            and x>=o.x1 and x<=o.x2 and y>=o.y1 and y<=o.y2 end},
    ['host-items']={live=function(i)return i and not i.removed and i end,kind=function(i)return df.item_type[i.kind] end,
        quality=function(i)return i.quality end,holder=function(i)return i.owner end,
        decode=function(t,i)return {material={flags={[({'IS_STONE','WOOD','IS_METAL','IS_GLASS','IS_GEM'})[i]]=true}}} end},
    ['host-jobs']={kind=function(j)return df.job_type[j.kind] end,
        worker=function(j)return j.worker end,holder=function(j)return j.holder end},
    ['host-units']={assigned=function(u,j)return u.current==j end,current_job=function(u)return u.current end},
}
local m=setmetatable({df=df,dfhack={units={isVisible=function(u)return not u.hidden end},
    items={getHolderBuilding=function(i)return i.building end}},
    reqscript=function(k)return assert(deps[k:match('[^/]+$')])end},{__index=_G})
assert(loadfile(dir..'/../decor.lua','t',m))()
local function build(name,x,y,radius)
    local id=x*16+y+1
    local o={id=id,kind=name,centerx=x,centery=y,x1=x-radius,y1=y-radius,x2=x+radius,y2=y+radius,z=1,
        contained_items={},jobs={}}
    sites[id]=o
    for i=o.x1,o.x2 do for j=o.y1,o.y2 do b.occupancy[i][j].building=id end end
    return o
end
local function attach(owner,name,role,quality)
    local list=owner.contained_items
    local i={id=#list+1,kind=name,quality=quality,building=owner,
        flags={hidden=false,spider_web=false,on_ground=false,in_job=true}}
    table.insert(list,{item=i,use_mode=role})
    return i
end
local function zone(kind,id)
    local z={x1=1,y1=1,x2=10,y2=10,z=1,spec_sub_flag={active=true},id=id,
        type=df.civzone_type[kind],contained_buildings={},holes={}}
    table.insert(zones,z)
    return z
end
local dirs={{6,5},{7,6},{6,7},{5,6}}

return df,world,m,b,reset,build,zone,attach,dirs,zones,constructions
