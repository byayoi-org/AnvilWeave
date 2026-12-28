-- Offline. Pass DFHack's json/internal.lua to exercise its on-disk encoding.
-- No file on the developer's or player's machine is changed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local files,fail={},nil
local function copy(t)
    if type(t)~='table' then return t end
    local a={}
    for k,v in pairs(t) do a[k]=copy(v) end
    return a
end
local codec={}
if arg[1] then
    local real=assert(loadfile(arg[1]))()
    function codec.encode(t) return real:encode(t) end
    function codec.decode(s) return real:decode(s) end
else
    local memory={}
    function codec.encode(t)
        memory[#memory+1]=copy(t)
        return 'snapshot'..#memory
    end
    function codec.decode(s) return copy(assert(memory[tonumber(s:match('^snapshot(%d+)$'))])) end
end
local modules={}
local function module(id)
    local name=id:match('[^/]+$')
    if modules[name] then return modules[name] end
    local env=setmetatable({
        dfhack={getDFPath=function() return 'Q:/offline' end,filesystem={
            exists=function(path) return files[path]~=nil end}},
        reqscript=module,require=function(k) assert(k=='json');return codec end,
        io={open=function(path,mode)
            if mode=='rb' then
                if not files[path] then return end
                return {read=function(_,n)return files[path]:sub(1,n) end,close=function()return true end}
            end
            assert(mode=='wb' and path:match('^Q:/offline/dfhack%-config/aw%-brush%-preset%-%d%d%.json%.awtmp$'))
            assert(not files[path])
            return {write=function(_,data) files[path]=data;return true end,close=function()
                if fail=='stale' then files[path:sub(1,-7)]='newer bytes' end
                return fail~='write'
            end}
        end},
        os={remove=function(path)
            assert(files[path])
            if fail=='remove' then return nil end
            files[path]=nil
            return true
        end,rename=function(a,b)
            assert(files[a] and not files[b])
            if fail=='rename' then return nil end
            files[b],files[a]=files[a],nil
            return true
        end}
    },{__index=_G})
    modules[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local gen,b=module('paintbox'),module('brush')
local samples,colors={},{}
for i=0,95 do
    local px=string.char(i,255-i,(3*i)%256,(i*47)%256)
    colors[px]=true
    samples[i+1]=px
end
local raw=table.concat(samples)
local o={first=string.char(20,32,90,255),last=string.char(250,240,130,90),size=4,seed=17,
    density=2,style='extend',source=raw,variation=0}
local function generate()
    local m=assert(gen.generate(o))
    local tiles,unique={},{}
    for i,v in ipairs(m) do tiles[i]=b.pixels(v);unique[v]=true end
    local distinct=0
    for _ in pairs(unique) do distinct=distinct+1 end
    return tiles,distinct
end
local tiles,distinct=generate()
assert(distinct==1 and #tiles==16 and tiles[1]==raw)
local tests,joins,min4=0,0,16
for _,n in ipairs{2,3,4} do
    for _,seed in ipairs{0,1,17,195,255} do
        for _,v in ipairs{1,65,100} do
            o.size,o.seed,o.variation=n,seed,v
            local row,count=generate()
            assert(#row==n*n and row[1]==raw and count>1)
            assert(table.concat(row)==table.concat((generate())))
            if n==4 and v>=65 then min4=math.min(min4,count) end
            for i,tile in ipairs(row) do
                for p=1,384,4 do assert(colors[tile:sub(p,p+3)]) end
                local c,r=(i-1)%n,(i-1)//n
                local right=row[r*n+(c+1)%n+1]
                local below=row[((r+1)%n)*n+c+1]
                for j=0,11 do
                    assert(tile:sub(j*32+29,j*32+32)==right:sub(j*32+1,j*32+4))
                end
                assert(tile:sub(-32)==below:sub(1,32))
                joins=joins+20
            end
            tests=tests+1
        end
    end
end
assert(min4>=12,min4)
o.seed=16
local prior=table.concat((generate()))
o.seed=17
assert(prior~=table.concat((generate())))
assert(o.source==raw)
o.size,o.contrast,o.bias,o.opacity=1,0,-10,50
local tone=generate()[1]
for p=1,384,4 do
    local r,g,blue,a=tone:byte(p,p+3)
    assert(r==102 and g==102 and blue==102 and a==(raw:byte(p+3)+1)//2)
end
local snapshot=copy(o)
for k,v in pairs{source='bad',first='',opacity=101,bias=-101,contrast=201,variation=.5} do
    local q=copy(o);q[k]=v
    assert(select(2,gen.generate(q))=='bad_brush')
end
o.source=('\0'):rep(384)
assert(select(2,gen.generate(o))=='empty_source')
o=snapshot
o.size,o.contrast,o.bias,o.opacity=3,120,12,85
local expected=gen.png(gen.generate(o))
assert(#gen.presets()==12)
assert(not gen.save_preset(0,o))
assert(not gen.save_preset(13,o))
assert(not gen.save_preset('A',o))
assert(not gen.save_preset(1,o,'\0'))
assert(not gen.save_preset(1,o,('文'):rep(25)))
assert(gen.save_preset(1,o,'手绘石阶'))
assert(select(2,gen.save_preset(1,o))=='preset_exists')
local path='Q:/offline/dfhack-config/aw-brush-preset-01.json'
local saved=files[path]
assert(saved and not saved:find('Q:/',1,true))
local stored=codec.decode(saved)
assert(stored.recipe.source==b.encode(o.source))
o.source=nil
modules.paintbox=nil
gen=module('paintbox')
local row=gen.presets()[1]
assert(row.name=='手绘石阶' and row.recipe.source==raw)
local restored=assert(gen.recipe(row))
assert(gen.png(gen.generate(restored))==expected)
restored.seed=18
assert(gen.recipe(row).seed==17)
files[path]=('x'):rep(4097)
assert(gen.presets()[1].error=='invalid_preset' and select(2,gen.remove_preset(row))=='preset_changed')
assert(select(2,gen.recipe(row))=='preset_changed')
for _,bad in ipairs{'not json',''} do
    files[path]=bad
    assert(gen.presets()[1].error=='invalid_preset')
end
for k,v in pairs{contrast=201,variation=-1,seed=256,filename='user.png',source='bad',first='zzzzzzzz'} do
    local damaged=copy(stored)
    damaged.recipe[k]=v
    files[path]=codec.encode(damaged)
    local broken=gen.presets()[1]
    assert(broken.error=='invalid_preset' and not gen.remove_preset(broken))
end
files[path]=saved
fail='remove';assert(not gen.remove_preset(row) and files[path]==saved)
fail=nil;assert(gen.remove_preset(row) and not files[path])
assert(not gen.remove_preset(row))
for _,kind in ipairs{'write','rename','stale'} do
    fail=kind
    assert(not gen.save_preset(1,restored))
    assert(not files[path..'.awtmp'])
    assert(files[path]==(kind=='stale' and 'newer bytes' or nil))
end
fail=nil
o.style,o.stencil='diagonal',raw
assert(gen.save_preset(12,o))
assert(gen.recipe(gen.presets()[12]).stencil==raw)
print(('PASS %d expansions, %d seam pairs, at least %d/16 distinct tiles, tones, presets, stale and malformed slots'):format(tests,joins,min4))
