-- Lua 5.3, isolated host double. No native calls or game data.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks,roster,objects={},{},{}
local nunit,nitem,nkind=0,0,0
local function block(x,y,z)
    assert(z==4 and y>=16 and y<32 and x>=0 and x<32)
    return blocks[x//16]
end
for i=0,1 do
    local b={items={},designation={}}
    blocks[i]=b
    for x=0,15 do
        b.designation[x]={}
        for y=0,15 do b.designation[x][y]={hidden=false} end
    end
end
local function position(o) return o.x,o.y,o.z end
local host={
    tile_block=block,unit_position=position,
    citizens=function() nunit=nunit+1;return roster end,
    is_alive=function(u) return u.alive end,
    is_active=function(u) return u.active end,
    is_citizen=function(u) return u.citizen end,
}
local items={
    position=position,
    find=function(id) nitem=nitem+1;return objects[id] end,
    live=function(o) if o and not o.removed then return o end end,
    kind=function(o) nkind=nkind+1;return o.kind end,
}
local types=setmetatable({BAR=0,[0]='BAR',WOOD=3,[3]='WOOD',NONE=-1,[-1]='NONE'},
    {__index=function() error('not an item type') end})
local env=setmetatable({
    df={item_type=types},
    dfhack={units={isVisible=function(u) return u.visible end}},
    reqscript=function(path)
        if path=='internal/anvilweave/hosts' then return host end
        assert(path=='internal/anvilweave/host-items')
        return items
    end,
}, {__index=_G})
assert(loadfile(dir..'/../markers.lua','t',env))()
for _,key in ipairs{'item.NONE','item.X','item.wood','item.BAR.x','tile.BAR','floor','resident'} do
    local fn,why,which=env.compile{rules={[key]=0}}
    assert(not fn and why=='unknown_rule' and which==key)
end
local _,code,key=env.compile{rules={['item.FAKE']=1,['item.NOPE']=0},lines={['item.NOPE']=1,['item.FAKE']=2}}
assert(code=='unknown_rule' and key=='item.NOPE')
local v={x1=14,x2=19,y1=20,y2=26,z=4}
local function citizen(id,x,y)
    local u={id=id,x=x,y=y,z=4,active=true,citizen=true,alive=true,visible=true,flags1={caged=false}}
    roster[#roster+1]=u
    return u
end
local function item(id,x,y,kind)
    local obj={x=x,y=y,z=4,kind=kind,flags={on_ground=true,hidden=false,in_inventory=false,
        in_building=false,construction=false,encased=false}}
    objects[id]=obj
    local ids=blocks[x//16].items
    ids[#ids+1]=id
    return obj
end
local u=citizen(9,14,20)
local r=citizen(5,14,20)
local bar=item(9,14,20,0)
local timber=item(1,14,20,3)
local items_only=assert(env.compile{rules={['item.BAR']=0}})
local a,d=items_only(v)
assert(#a==1 and a[1].index==0 and a[1].id=='i9' and #d==0 and nunit==0)
assert(not items_only(v))
local before=nitem
local units_only=assert(env.compile{rules={citizen=0}})
a,d=units_only(v)
assert(#a==1 and a[1].index==0 and a[1].id=='u5' and #d==0 and nitem==before)
assert(not units_only(v))

local rules={citizen=3,item=1,['item.BAR']=0}
local run=assert(env.compile{rules=rules,layer=-7,opacity=127})
rules.citizen,rules['item.BAR']=4,8
local function delta(change,remove)
    local changed,removed=run(v)
    if not change and not remove then assert(not changed and not removed);return end
    local seen={}
    for _,row in ipairs(changed) do
        local expected=assert(change[row.id],row.id)
        assert(not seen[row.id] and row.atlas=='art' and row.layer==-7 and row.opacity==127)
        assert(row.x==expected[1] and row.y==expected[2] and row.z==v.z and row.index==expected[3])
        row.x=-1 -- callback output cannot modify the next snapshot
        seen[row.id]=true
    end
    for id in pairs(change or {}) do assert(seen[id]) end
    assert(#removed==#(remove or {}))
    table.sort(removed)
    for i,id in ipairs(remove or {}) do assert(removed[i]==id) end
end
delta({u5={14,20,3}})
delta()
r.flags1.caged=true
delta({u9={14,20,3}},{'u5'})
u.active=false
delta({i9={14,20,0}},{'u9'})
u.active=true;u.citizen=false
delta()
u.citizen=true;u.alive=false
delta()
u.alive=true;u.visible=false
delta()
bar.flags.hidden=true
delta({i1={14,20,1}},{'i9'})
for _,key in ipairs{'in_inventory','in_building','construction','encased'} do
    timber.flags[key]=true
    delta(nil,{'i1'})
    timber.flags[key]=false
    delta({i1={14,20,1}})
end
timber.flags.on_ground=false
delta(nil,{'i1'})
bar.flags.hidden=false
u.visible=true;u.x=17
delta({u9={17,20,3},i9={14,20,0}})
u.x=18
delta({u9={18,20,3}})
local mask=blocks[0].designation[14][4]
for _,hidden in ipairs{true,1,'unknown'} do
    mask.hidden=hidden
    local prev=nkind
    delta(nil,{'i9'})
    assert(prev==nkind)
    mask.hidden=0
    delta({i9={14,20,0}})
end
blocks[1].designation[2][4].hidden=true
delta(nil,{'u9'})
bar.x=19 -- stale reference in the old block
delta(nil,{'i9'})
blocks[1].items={9,999,9}
delta({i9={19,20,0}})
blocks[1].designation[2][4].hidden=false
blocks[1].items=setmetatable({9},{__len=function() return 65537 end})
assert(not pcall(run,v))
blocks[1].items={9}
local lookup=items.find
items.find=function() error('host unavailable') end
assert(not pcall(run,v))
items.find=lookup
delta({u9={18,20,3}})
v.x2=17
delta(nil,{'i9','u9'})
v.x2=19
u.z,bar.z=3,3
delta()
u.z,bar.z=4,4
delta({u9={18,20,3},i9={19,20,0}})
bar.removed=true
u.y=27
delta(nil,{'i9','u9'})
delta()
print('PASS marker selectors, stack priority, visibility, movement, viewport, bounded lookup and recovery')
