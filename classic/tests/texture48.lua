-- Offline Lua 5.3+. Optional arg[1] points at DFHack's json/internal.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local files,loaded,snaps={},{},{}
local json=arg[1] and assert(loadfile(arg[1]))()
local function encoder(t)
    if json then return json:encode(t) end
    snaps[#snaps+1]=t
    return tostring(#snaps)
end
local function decoder(s)
    if json then return json:decode(s) end
    return snaps[tonumber(s)]
end
local function module(id)
    local name=id:match('[^/]+$')
    if loaded[name] then return loaded[name] end
    local env=setmetatable({
        dfhack={getDFPath=function() return 'test' end,filesystem={
            exists=function(p) return files[p]~=nil end}},
        reqscript=module,require=function(k) assert(k=='json');return {encode=encoder,decode=decoder} end,
        io={open=function(p,mode)
            local h={close=function()return true end}
            if mode=='wb' then
                h.write=function(_,s) files[p]=s;return true end
            else
                h.read=function()return files[p] end
            end
            return h
        end},
        os={rename=function(p,q) files[q],files[p]=files[p],nil;return true end}
    },{__index=_G})
    loaded[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local g,b,w=module('paintbox'),module('brush'),module('workbench')
local pixels,palette={},{}
for i=0,95 do
    local pixel=string.char(i%8*31,i//8*22,i, i%3==0 and 0 or (i*31)%256)
    pixels[i+1],palette[pixel]=pixel,true
end
local source=table.concat(pixels)
local o={first=pixels[1],last=pixels[96],size=3,seed=63,style='extend',variation=65,
         density=2,source=source,aperiodic=true}
local function check(o)
    local m=assert(g.generate(o))
    assert(m.aperiodic and m.w==o.size and m.h==o.size and #m==o.size^2)
    for i,p in ipairs(m) do
        assert(p==g.at(m,(i-1)%m.w,(i-1)//m.w))
    end
    return m
end
local function image(m,x,y)
    return assert(b.pixels(g.at(m,x,y)))
end
local function px(s,x,y)
    local i=(y*8+x)*4
    return s:sub(i+1,i+4)
end
local n=0
local function check_join(cur,left,top)
    if left then
        for j=0,11 do assert(px(left,7,j)==px(cur,0,j)) end
        n=n+12
    end
    if top then
        assert(top:sub(-32)==cur:sub(1,32))
        n=n+8
    end
end
local m=check(o)
assert(m[1]==b.encode(source))
assert(g.save_preset(3,o,'Ivy'))
local saved=assert(g.recipe(g.presets()[3]))
assert(saved.aperiodic and saved.source==source and saved.seed==63)
local grid,unique,count={},{},0
for j=1,16 do
    grid[j]={}
    for i=1,32 do
        local raw=image(m,3978+i,4048+j)
        grid[j][i]=raw
        if not unique[raw] then unique[raw]=true;count=count+1 end
        for p=1,384,4 do assert(palette[raw:sub(p,p+3)]) end
        check_join(raw,grid[j][i-1],grid[j-1] and grid[j-1][i])
    end
end
assert(count>=500)
for _,seed in ipairs{0,63,255} do
    for _,v in ipairs{0,1,50,100} do
        o.variation,o.seed=v,seed
        local q=check(o)
        for _,a in ipairs{-1,0,1,4095} do for _,d in ipairs{-1,0,1,4095} do
            check_join(image(q,a,d),image(q,a-1,d),image(q,a,d-1))
        end end
        if v==0 then assert(image(q,14,8)==source) end
    end
end
o.variation,o.seed=65,64
assert(image(m,3979,4049)==grid[1][1])
assert(image(check(o),3979,4049)~=grid[1][1])
o.size,o.seed=4,63
assert(image(check(o),3979,4049)==grid[1][1])
o.opacity,o.contrast,o.bias,o.stencil=57,130,-12,source
local toned=check(o)
for y=0,11 do for x=0,7 do
    local raw=px(source,x,y)
    local out=px(image(toned,0,0),x,y)
    for c=1,3 do
        local expect=math.floor((raw:byte(c)-127.5)*1.3+127.5-30.6+.5)
        assert(out:byte(c)==math.min(255,math.max(0,expect)))
    end
    assert(out:byte(4)==(raw:byte(4)^2*57+12750)//25500)
end end
check_join(image(toned,2,2),image(toned,1,2),image(toned,2,1))
o.aperiodic='yes'
assert(select(2,g.generate(o))=='bad_brush')
o.aperiodic,o.style=true,'grain'
assert(select(2,g.generate(o))=='bad_brush')
o.style,o.size='extend',1
assert(select(2,g.generate(o))=='bad_brush')
o.aperiodic=nil
assert(g.generate(o))
-- 512 legal positions. Moving the camera, painting in reverse, changing
-- endpoints and using a differently sized motif must not move the grain.
local function scene()
    local rows={}
    for y=1,16 do rows[y]=('o'):rep(32) end
    local s={x=0,y=0,u=31,v=71,w=32,h=16,rows=rows,id='1:0'}
    return {s=s,origin={x=3948,y=3978},motif=check(saved),shared={},count=0,tool='Fill',tiles={}}
end
local e=scene()
local function key(x,y) return '1:0:'..x..'x'..y..':floor' end
local function compare()
    assert(e.count==512)
    for j=1,16 do for i=1,32 do
        assert(b.pixels(e.tiles[key(i-1,j-1)])==grid[j][i])
    end end
end
local function fill(x,y)
    local t=os.clock()
    local rows=assert(w.begin(e,'tile',x,y))
    local undo=assert(w.apply(e,rows))
    return undo,(os.clock()-t)*1000
end
local undo,cold=fill(30,7)
compare()
local redo=assert(w.apply(e,undo))
assert(e.count==0)
undo=assert(w.apply(e,redo))
compare()
assert(w.apply(e,undo))
local again,warm=fill(1,11)
compare()
assert(w.apply(e,again))
e.tool='Pave'
for j=15,0,-3 do
    assert(not w.begin(e,'tile',29,j))
    w.move(e,0,j)
    w.finish(e)
    w.begin(e,'tile',1,j)
    w.move(e,31,j)
    w.finish(e)
end
compare()
e.tool='Paint'
assert(#w.apply(e,w.begin(e,'tile',5,8))==0)
e.gate=function(x,y) return x~=6 or y~=10 end
assert(select(2,w.begin(e,'tile',5,8))=='stamp_blocked')
e.gate=nil
-- A different coordinate frame with the same absolute origin after
-- expansion must recover identical tiles.
e.origin.x,e.s.u=e.origin.x-17,e.s.u+17
assert(#w.apply(e,w.begin(e,'tile',7,3))==0)
compare()
e=scene()
e.s.h,e.s.rows[17]=17,e.s.rows[1]
assert(select(2,w.begin(e,'tile',13,7))=='too_many_tiles')
assert(e.count==0 and not next(e.tiles))
e.tool='Pave'
for j=0,12,3 do
    w.begin(e,'tile',0,j);w.move(e,31,j);w.finish(e)
end
assert(e.count==480)
w.begin(e,'tile',0,15);w.move(e,31,15)
assert(select(2,w.finish(e))=='too_many_tiles')
assert(e.count==480 and not e.tiles[key(0,15)])
print(('PASS texture48 %d joins, %d/512 distinct cells, same strokes at absolute positions, alpha, preset, overflow, 512-cell fill %.2f ms cold %.2f ms warm'):format(n,count,cold,warm))
