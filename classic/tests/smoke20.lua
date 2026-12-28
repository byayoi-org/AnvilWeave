-- Stock Lua. Synthetic flows and visibility masks only.
local path=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local W,H=128,96
local v={x1=0,y1=0,x2=W-1,y2=H-1,z=1}
local types={[0]='Mist','Smoke','Steam',Mist=0,Smoke=1,Steam=2}
local frame,reads,blocks=0,0,{}
local function block(x,y)
    local k=x//16*4096+y//16
    if not blocks[k] then
        local b={flows={},designation={}}
        for i=0,15 do
            b.designation[i]={}
            for j=0,15 do b.designation[i][j]={hidden=false} end
        end
        blocks[k]=b
    end
    return blocks[k]
end
local function hide(x,y,value) block(x,y).designation[x%16][y%16].hidden=value end
local function flow(x,y,kind,density)
    local t=block(x,y).flows
    local f={pos={x=x,y=y,z=1},type=types[kind],flags={DEAD=false},density=density or 23}
    t[#t+1]=f
    return f
end
local host={
    dimensions=function()return W,H,4 end,
    tile_block=function(x,y,z)
        assert(x>=0 and x<W and y>=0 and y<H and z>=0 and z<4)
        reads=reads+1
        return block(x,y)
    end,
}
local mods={hosts=host,['host-time']={tick=function()return frame end}}
for _,name in ipairs{'smoke','patterns'} do
    local m=setmetatable({df={flow_type=types},
        reqscript=function(k)return assert(mods[k:match('([^/]+)$')]) end},{__index=_G})
    assert(loadfile(path..name..'.lua','t',m))()
    mods[name]=m
end
local parse,compile=mods.smoke.parse,mods.smoke.compile
local mist='smoke[kind:Mist]'
local r=assert(parse(mist))
assert(r.kind=='Mist' and r.count==3 and r.life==8 and r.rise==2 and r.wind==0 and r.alpha==180)
for _,bad in ipairs{'','kind:mist','kind:Fire','kind:Steam,','kind:Mist,kind:Steam','wind:0',
    'kind:Smoke,delay:0','kind:Mist,life:1','kind:Smoke,life:17','kind:Steam,rise:4',
    'kind:Mist,count:0','kind:Steam,count:9','kind:Smoke,life:01','kind:Smoke,wind:-0',
    'kind:Mist,wind:3','kind:Mist,wind:-3','kind:Mist,rise:0','kind:Steam,alpha:0',
    'kind:Smoke,alpha:256','kind:Mist,wind:0,wind:0','kind:Smoke,wind:.1'} do
    assert(not parse('smoke['..bad..']'),bad)
end
local overlap='smoke[count:7,kind:Mist]'
local fn,why,bad=compile{format=10,rules={[overlap]=1,[mist]=3},lines={[mist]=3,[overlap]=7}}
assert(not fn and why=='duplicate_condition' and bad==overlap)
assert(not compile{format=9,rules={[mist]=0}})
types[0]='Steam'
assert(not compile{format=10,rules={[mist]=2}})
types[0]='Mist'

local function setup(rules,lines,effects)
    local spec={id='aw_wisp',format=10,layer=42,opacity=219,effects=effects or {},lines=lines}
    local selectors,wrap=mods.patterns.prepare(spec,rules)
    spec.rules=selectors
    local delta=assert(compile(spec))
    if wrap then delta=wrap(delta) end
    local live={}
    return function(view)
        reads=0
        local edits,removed=delta(view)
        local touched={}
        for _,id in ipairs(removed or {}) do
            assert(not touched[id] and live[id])
            live[id]=nil
            touched[id]=true
        end
        for _,p in ipairs(edits or {}) do
            assert(not touched[p.id] and p.id:match('^[%w_.%-]+$') and #p.id<=64)
            assert(p.atlas=='art' and p.layer==42 and p.z==view.z)
            assert(p.x>=view.x1 and p.x<=view.x2 and p.y>=view.y1 and p.y<=view.y2)
            assert(p.dx>=-8 and p.dx<8 and p.dy>=-8 and p.dy<8)
            assert(p.opacity>0 and p.opacity<=255 and p.cut>=0 and p.cut<=7)
            live[p.id]=p
            touched[p.id]=true
        end
        local count=0
        for _ in pairs(live) do count=count+1 end
        assert(count<=1024 and reads<=48)
        local a,b=delta(view)
        assert(not a and not b,'paused plume changed without a source or mask update')
        return live,count,edits,removed
    end
end

-- Independent segment/square intersection. A corner touching fog counts
-- as hidden even when the particle centre skips that square entirely.
local function interval(delta,cell)
    if delta==0 then return 0,1 end
    local a,b=(cell-.5)/delta,(cell+.5)/delta
    return math.min(a,b),math.max(a,b)
end
local function clear(x,y,u,w,view)
    for a=math.min(x,u),math.max(x,u) do
        for b=math.min(y,w),math.max(y,w) do
            local l,r=interval(u-x,a-x)
            local t,h=interval(w-y,b-y)
            if math.max(l,t)<=math.min(r,h) then
                if a<view.x1 or a>view.x2 or b<view.y1 or b>view.y2 then return false end
                local hidden=block(a,b).designation[a%16][b%16].hidden
                if hidden~=0 and hidden~=false then return false end
            end
        end
    end
    return true
end
local total,crossed,occluded,cuts=0,0,0,0
local function expect(live,x,y,view,index,n,wind,rise,life,alpha)
    local seed=(73856093*x ~ 19349663*y ~ 83492791) % 2147483648
    local count=0
    for i=0,n-1 do
        local p=live['s'..(x*65536+y)..'.'..i]
        local u=((frame+seed+math.floor(i*life/n))%life)/life
        local dx=math.floor(u*(wind*16+(math.floor(seed/17)+7*i)%17-8)+.5)
        local dy=math.floor(-u*rise*16+.5)
        local a,b=x+math.floor(dx/16+.5),y+math.floor(dy/16+.5)
        local opacity=math.floor(math.floor(219*alpha/255+.5)*(1-u)+.5+1e-9)
        if clear(x,y,a,b,view) and opacity>0 then
            assert(p and p.x==a and p.y==b and p.index==index)
            assert(p.dx==dx-16*(a-x) and p.dy==dy-16*(b-y))
            assert(p.opacity==opacity and p.trail_age==(8-i)/8)
            local h,k=a+(p.dx<0 and -1 or 1),b+(p.dy<0 and -1 or 1)
            local side=p.dx~=0 and clear(x,y,h,b,view)
            local top=p.dy~=0 and clear(x,y,a,k,view)
            local corner=side and top and clear(x,y,h,k,view)
            assert(p.cut==(side and 0 or 1)+(top and 0 or 2)+(corner and 0 or 4))
            if p.dx~=0 and not side or p.dy~=0 and not top then cuts=cuts+1 end
            if x~=a or y~=b then crossed=crossed+1 end
            total,count=total+1,count+1
        else
            assert(not p)
            occluded=occluded+1
        end
    end
    return count
end
local smoke='smoke[kind:Smoke,wind:2,rise:3,life:16,count:8,alpha:255]'
local steam='smoke[kind:Steam,wind:-2,rise:1,life:9,count:6,alpha:123]'
local run=setup({[smoke]=0,[steam]=1,[mist]=2},{[mist]=1,[smoke]=2,[steam]=3})
local a=flow(15,16,'Smoke')
local b=flow(33,17,'Steam')
local c=flow(21,3,'Mist')
flow(15,16,'Smoke',5)
flow(15,16,'Mist',4)
flow(18,1,'Mist',0)
flow(18,1,'Steam').flags.DEAD=true
flow(18,1,'Steam').pos.z=2
flow(15,16,'Steam',100).pos.x=16 -- stale block membership
flow(15,16,'Steam',100).flags=nil -- malformed native sample
flow(21,3,'Steam',99).flags.DEAD=1
for t=0,199 do
    frame=t
    hide(16,16,t%5==1)
    hide(16,15,t%3==1)
    hide(32,17,t%4==1 and 1 or 0)
    hide(21,3,t%6==3)
    local view=t%11==7 and {x1=15,x2=33,y1=2,y2=18,z=1} or v
    local rows,n=run(view)
    local count=expect(rows,15,16,view,0,8,2,3,16,255)
        +expect(rows,33,17,view,1,6,-2,1,9,123)
        +expect(rows,21,3,view,2,3,0,2,8,180)
    assert(n==count)
end
assert(total>1000 and crossed>500 and occluded>0 and cuts>0)
local function empty(view)
    local _,n=run(view or v)
    assert(n==0)
end
empty{x1=0,x2=127,y1=0,y2=95,z=3}
empty{x1=0,x2=128,y1=0,y2=95,z=1}
empty{x1=36,x2=52,y1=0,y2=95,z=1}
frame=nil
empty()
frame=3
assert(next((run(v))))
local saved=host.tile_block
host.tile_block=function()error('map unloaded')end
empty()
host.tile_block=saved
assert(next((run(v))))
blocks={}
empty()

local m=flow(64,40,'Mist',30)
local s=flow(64,40,'Smoke',30)
local function check(index,n)
    local rows,count=run(v)
    assert(count==n)
    for _,p in pairs(rows)do assert(p.index==index) end
end
check(2,3) -- tie favours earlier manifest line
local list=block(64,40).flows
list[1],list[2]=list[2],list[1]
check(2,3)
s.density=31
check(0,8)
s.flags.DEAD=1
check(2,3)
hide(64,40,true)
empty()
hide(64,40,false)
check(2,3)
m.density=0
empty()
m.density=50
local palette=setup({[mist]=2},nil,{[mist]={frames={2,4,9}}})
local rows,n=palette(v)
assert(n==3)
for _,p in pairs(rows) do assert(p.index==2 or p.index==4 or p.index==9) end

-- Dense path. Even an oversize list cannot starve a small second block.
blocks={}
for i=1,8400 do flow(0,5,'Smoke') end
flow(65,63,'Mist')
local sparse=setup({[mist]=1})
local _,size=sparse(v)
assert(size==3)
blocks={}
for x=0,W-1 do for y=0,H-1 do flow(x,y,'Smoke') end end
local dense=setup({[smoke]=0})
for t=1,8 do
    frame=t
    local live,num=dense(v)
    assert(num==1024)
    local quadrants={}
    for id,p in pairs(live) do
        assert(id:sub(-2)=='.0')
        quadrants[p.x//64*2+p.y//48]=true
    end
    for i=0,3 do assert(quadrants[i]) end
end
blocks={}
local _,left,_,removed=dense(v)
assert(left==0 and #removed==1024)
print(('PASS %d simulated plume particles, %d crossings, %d occluded, %d clipped, flow priority, pause, recovery and dense budget'):format(total,crossed,occluded,cuts))
