-- Pure Lua migration regression. No live save, filesystem writes, or renderer.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local api=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../rebind.lua','t',api))()
local site='deadcafe01234567'
local function room(x,y,w,h,z)
    local rows={}
    for i=1,h do rows[i]=(i==1 or i==h) and ('#'):rep(w) or '#'..('o'):rep(w-2)..'#' end
    return {x=x,y=y,z=z or 0,width=w,height=h,levels={rows}}
end
local function survey(list,x,y,z)
    return {format='aw-fort-1',width=1024,height=1024,depth=1024,buildings=list,
        anchor={site=site,x=x or 1,y=y or 1,z=z or 1}}
end
local art=('+A/0'):rep(128)
local function project(a)
    return {format='aw-fort-project-1',layout=a,
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true},
        zones={{'0:0','frost'}},tiles={{'0:0:3x0:wall',art},{'0:0:2x2:floor',art}},stamp=art}
end
local n=0
local function check(doc,target,moved,skipped)
    local out,err,stats=api.migrate(doc,target)
    assert(out and not err,err)
    assert(stats.moved==moved and stats.skipped==skipped)
    assert(out.layout==target and out.stamp==art and out.base~=doc.base)
    n=n+1
    return out
end
local function reject(doc,target,reason,bytes)
    local out,err,stats=api.migrate(doc,target,bytes)
    assert(not out and not stats and err==(reason or 'invalid_project'),err)
    n=n+1
end
local old=survey{room(0,0,7,7)}
local doc=project(old)
doc.tiles[3]={'0:0:0x3:roof',art}
local expanded=survey({room(0,30,7,7),room(0,0,9,7)},4095)
local out=check(doc,expanded,3,1)
assert(out.zones[1][1]=='1:0' and out.zones[1][2]=='frost')
assert(out.tiles[1][1]=='1:0:5x0:wall' and out.tiles[2][1]=='1:0:4x2:floor')
assert(out.tiles[2][2]==art and doc.tiles[1][1]=='0:0:3x0:wall')
check(out,old,3,0)
check(doc,survey{room(32,0,7,7)},0,4)
check(doc,survey{room(0,0,7,7,1)},0,4)
check(doc,survey{room(3,0,7,7)},0,4) -- less than half
check(doc,survey{room(0,0,4,7),room(3,0,4,7)},0,4) -- equal split
check(project(survey{room(0,0,4,7),room(3,0,4,7)}),old,0,3) -- equal merge
check(doc,survey{room(2,0,7,7)},2,2) -- surviving wall, lost floor and roof
local gate=survey{room(0,0,7,7)}
gate.buildings[1].levels[1][1]='###+###'
check(doc,gate,3,1)

-- Two floors share a bounding box. Use the occupied corner of each storey.
local tower=room(3,4,7,7,1)
tower.levels[2]={'.......','.#####.','.#ooo#.','.#ooo#.','.#ooo#.','.#####.','.......'}
local high=project(survey{tower})
high.zones={{'0:1','grove'}}
high.tiles={{'0:1:2x0:wall',art},{'0:1:2x1:floor',art}}
local upper=survey({room(0,0,5,5)},5,6,3)
out=check(high,upper,3,0)
assert(out.zones[1][1]=='0:0' and out.tiles[1][1]=='0:0:2x0:wall')
check(out,high.layout,3,0)
-- A shared pin fixes the occupied storey corner, even on the stepped
-- second level above. Every common pin must agree with the anchor delta.
local upstairs='aaaaaaaaaaaaaaaa'
tower.pins={'bbbbbbbbbbbbbbbb',upstairs}
upper.buildings[1].pins={upstairs}
check(high,upper,3,0)
for _,axis in ipairs{'x','y','z'} do
    upper.anchor[axis]=upper.anchor[axis]+1
    reject(high,upper,'inconsistent_anchor')
    upper.anchor[axis]=upper.anchor[axis]-1
end
local disagree=survey{room(3,4,7,7,1),room(25,0,5,5)}
disagree.buildings[1].pins={tower.pins[1]}
disagree.buildings[2].pins={upstairs}
reject(high,disagree,'inconsistent_anchor')
disagree.buildings[2].pins={'cccccccccccccccc'}
check(high,disagree,0,3)
local ab=survey{room(3,0,7,7),room(0,0,4,7)}
local shared=project(ab)
shared.tiles[3]={'1:0:3x1:wall',art}
check(shared,ab,4,0)
shared.tiles[3][1]='0:0:0x1:wall'
reject(shared,ab)
local lone=project(survey{room(3,0,7,7)})
lone.tiles[3]={'0:0:0x1:wall',art}
check(lone,ab,3,1)

-- No offset alias into another row, and no fallback to shape or pin on a
-- different site. Project decoding is bounded before processing any artwork.
check(doc,survey({room(0,1,7,7)},4092),0,4)
local foreign=survey{room(0,0,7,7)}
foreign.anchor.site='feedface01234567'
reject(doc,foreign,'different_site')
foreign.anchor=nil
reject(doc,foreign,'missing_anchor')
reject(doc,old,nil,8388609)
assert(api.migrate(doc,old,8388608))
for _,corrupt in ipairs{
    function(p)p.format='other' end,
    function(p)p.stamp=art:sub(2) end,
    function(p)p.base.id='../test' end,
    function(p)p.base.color='##bad' end,
    function(p)p.zones[1][2]='no_theme' end,
    function(p)p.zones[2]=p.zones[1] end,
    function(p)p.tiles[1][1]='0:0:03x0:wall' end,
    function(p)p.tiles[1][1]='0:0:0x0:floor' end,
    function(p)p.tiles[1][1]='0:0:77x77:roof' end,
    function(p)p.tiles[1][2]=('='):rep(512) end,
    function(p)p.tiles[3]=p.tiles[1] end,
    function(p)p.tiles[4]=p.tiles[1] end,
    function(p)for i=1,513 do p.tiles[i]=p.tiles[1] end end,
    function(p)p.layout.anchor.site='invalid' end,
    function(p)p.layout.anchor.x=4096 end,
    function(p)p.layout.buildings[2]=p.layout.buildings[1] end,
    function(p)p.layout.buildings[1].levels[1][1]='###.###' end,
    function(p)p.layout.buildings[1].uses={'Unknown','Temple'} end,
    function(p)p.layout.buildings[1].pins={'n/a'} end,
    function(p)p.layout.buildings[1].levels[1][1]='###?###' end,
    function(p)p.layout.buildings[1].width=129 end,
    function(p)p.unexpected='extra' end,
} do
    local p=project(survey{room(0,0,7,7)})
    corrupt(p)
    reject(p,old)
end

-- Maximum legal survey area. The enclosing 1024³ volume must never be
-- materialized. Check the legacy boundary and the 2048-tile cap.
local full=project(survey{})
full.zones,full.tiles={},{}
for i=0,3 do
    local b=room(i*160,32,128,128,1)
    full.layout.buildings[i+1]=b
    for j=0,3 do
        b.levels[j+1]=b.levels[1]
        local id=i..':'..j
        full.zones[#full.zones+1]={id,'frost'}
        for x=0,31 do full.tiles[#full.tiles+1]={id..':'..x..'x0:wall',art} end
    end
end
check(full,full.layout,528,0)
full.tiles[513]={'0:0:32x0:wall',art}
check(full,full.layout,529,0)
for i=0,3 do
    for j=0,3 do
        for x=(i+j==0 and 33 or 32),127 do
            full.tiles[#full.tiles+1]={i..':'..j..':'..x..'x0:wall',art}
        end
    end
end
check(full,full.layout,2064,0)
full.tiles[2049]={'0:0:0x1:wall',art}
reject(full,full.layout)
full.tiles[2049]=nil
full.layout.buildings[5]=room(0,0,3,3)
reject(full,full.layout)
print('pass rebind41 simulated '..n)
