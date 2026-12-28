-- Offline fixtures for visibility, block-edge clipping and bounded contacts.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks,fires={},{}
local function block(x,y,z)
    assert(x>=0 and x<128 and y>=0 and y<128 and z==0)
    local key=x//16*8+y//16
    if not blocks[key] then
        local b={flows={},designation={}}
        for i=0,15 do
            b.designation[i]={}
            for j=0,15 do
                b.designation[i][j]={hidden=false,outside=false,flow_size=0,liquid_type=false}
            end
        end
        blocks[key]=b
    end
    return blocks[key]
end
local function cell(x,y)return block(x,y,0).designation[x%16][y%16] end
local function flow(x,y,kind)
    local list=block(x,y,0).flows
    local f={flags={DEAD=false},type=kind,density=40,pos={x=x,y=y,z=0}}
    list[#list+1]=f
    return f
end
local env=setmetatable({df={global={world={event={fires=fires}}},flow_type={[1]='Steam',[6]='Dragonfire',[7]='Fire'}},
    reqscript=function() return {tile_block=block,dimensions=function()return 128,128,1 end} end},{__index=_G})
assert(loadfile(dir..'/../contact.lua','t',env))()
local k='contact[kind:shade]'
for _,key in ipairs{'contact[]','contact[kind:water]','contact[kind:steam,alpha:0]','contact[kind:shade,alpha:256]',
        'contact[kind:shade,kind:steam]','contact[kind:firewater,alpha:01]','contact[kind:fire,]'} do
    assert(not env.parse(key),key)
end
assert(select(2,env.compile{format=9,rules={[k]=0}})=='unknown_rule')
assert(select(2,env.compile{format=10,rules={[k]=0,['contact[alpha:20,kind:shade]']=1}})=='duplicate_condition')
local run=assert(env.compile{format=10,layer=-2,opacity=128,rules={
    [k]=0,['contact[kind:firewater,alpha:255]']=1,['contact[kind:steam]']=2}})
local v={x1=16,y1=16,x2=16,y2=16,z=0}
local water=cell(16,16)
water.flow_size=1
cell(15,16).outside=true
local flame=flow(15,16,6)
local vapor=flow(17,16,1)
flow(15,15,7)
local function step(indices,n)
    local rows,removed=run(v)
    local seen={}
    for _,r in ipairs(rows or {}) do
        assert(r.x==16 and r.y==16 and r.z==0 and r.layer==-2 and r.contact_pass==r.index)
        assert(r.opacity==(r.index==1 and 128 or 80))
        seen[#seen+1]=r.index
    end
    table.sort(seen)
    assert(table.concat(seen)==indices and #(removed or {})==n)
    local a,b=run(v)
    assert(not a and not b)
end
step('012',0)
flame.flags.DEAD=true
vapor.density=0
step('',2)
flame.flags.DEAD=false
cell(15,16).hidden=true
step('',1)
cell(15,16).hidden=false
flame.pos.z=1
step('0',0)
fires[1]={timer=12,pos={x=16,y=16,z=0}}
step('1',0)
fires[1].timer=0
step('',1)
flow(16,17,7)
water.liquid_type=true
step('',0)
water.liquid_type=false
water.flow_size=7
step('1',0)
water.hidden=true
step('',2)
water.hidden=false
water.flow_size=0
step('0',0)
v.x2=128
step('',1)
v={x1=0,y1=0,x2=127,y2=127,z=0}
for x=0,127 do
    for y=0,127 do cell(x,y).outside=x%2==0 end
end
cell(127,127).flow_size=2
flow(127,127,1)
local edits=run(v)
assert(#edits==4096)
local found=0
for _,r in ipairs(edits) do if r.index==2 then found=found+1 end end
assert(found==1)
assert(not run(v))
print('PASS simulated contact halo, exclusions, exposure, removals, preference and 4096 budget')
