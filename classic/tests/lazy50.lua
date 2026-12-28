-- Compare complete write results, including the flattened view, with an
-- eager editor. Optional argument: path to DFHack's json/internal.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local json=arg[1] and assert(loadfile(arg[1]))()
local modules={}
local function module(path)
    local name=path:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module},{__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local layers,brush,work=module('layers'),module('brush'),module('workbench')
local function equal(a,b)
    if type(a)~='table' then assert(a==b);return end
    assert(type(b)=='table')
    for k,v in pairs(a) do equal(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function key(i) return ('0:0:%dx%d:floor'):format((i-1)%32+1,(i-1)//32+1) end
local function tile(n,a)
    return brush.encode(string.char(n%256,n//256,13,a or 255):rep(96))
end
local function pair(doc,i)
    local function editor(lazy)
        return {layers=layers.open(doc,lazy),layer=i or 1,count=0}
    end
    return editor(false),editor(true)
end
local compared=0
local function compare(e,l)
    local a,b=assert(layers.write(e,{})),assert(layers.write(l,{}))
    equal(a,b)
    if json then
        local bytes=json:encode(b)
        assert(bytes==json:encode(a))
        equal(assert(layers.write({layers=layers.open(json:decode(bytes),true)},{})),a)
    end
    compared=compared+1
    return b
end
local flat={tiles={{key(1),tile(1,0)},{key(2),tile(2)}}}
local e,l=pair(flat)
assert(layers.deferredCount(l.layers)==1 and layers.count(l)==2)
layers.activate(l.layers[1])
assert(layers.deferredCount(l.layers)==0)
equal(compare(e,l),flat)
local legacy={tiles=flat.tiles,layers={{tiles=flat.tiles,visible=true,opacity=100},
    {tiles={{key(3),tile(3)}},visible=true,opacity=100},{tiles={},visible=true,opacity=100}}}
e,l=pair(legacy)
assert(layers.deferredCount(l.layers)==2)
local old=compare(e,l)
assert(old.layers and not old.stack and #old.tiles==3)
local masked={tiles=flat.tiles,stack={
    {tiles=flat.tiles,visible=true,opacity=100},
    {tiles={{key(2),tile(33,100)}},visible=true,opacity=75,
        mask={{key(2),('44'):rep(96)},{key(4),('00'):rep(96)}}},
    {tiles={{key(3),tile(4)}},visible=false,opacity=100,mask={{key(3),('26'):rep(96)}}},
    {tiles={{key(4),tile(5)}},visible=true,opacity=0},
    {tiles={{key(5),tile(6)}},visible=true,opacity=100,group=1,group_hidden=true}}}
e,l=pair(masked,2)
assert(layers.count(l)==5 and layers.deferredCount(l.layers)==5)
local indices=l.layers[2].tiles
layers.activate(l.layers[2])
assert(indices==l.layers[2].tiles and layers.deferredCount(l.layers)==5)
assert(layers.mask_read(l.layers[2],key(2))==layers.mask_value(68))
assert(layers.deferredCount(l.layers)==4)
for i=1,5 do assert(layers.composite(l,key(i))==layers.composite(e,key(i))) end
assert(layers.deferredCount(l.layers)==3) -- hidden, zero opacity, hidden group
local saved=compare(e,l)
assert(#saved.tiles==2 and #saved.stack==5)
for _,op in ipairs{'mask_clear','mask_invert','duplicate','delete','rename'} do
    e,l=pair(saved,2)
    local function change(editor)
        local prior=editor.layers
        local after,j=layers.edit(editor,op,op=='rename' and 'New' or nil)
        assert(after,op..' '..tostring(j))
        local undo=assert(work.apply(editor,{{editor,'layers',after}}))
        if op=='duplicate' then
            local target=after[j]
            assert(target.mask~=prior[2].mask and target.tiles~=prior[2].tiles)
            target.mask[key(2)],target.tiles[key(2)]=nil,tile(91)
            assert(prior[2].tiles[key(2)]==tile(33,100) and prior[2].mask[key(2)]==layers.mask_value(68))
        elseif op=='rename' then
            assert(prior[2].tiles==after[j].tiles and prior[2].mask==after[j].mask)
        end
        return undo
    end
    local a,b=change(e),change(l)
    local changed=compare(e,l)
    a,b=assert(work.apply(e,a)),assert(work.apply(l,b))
    equal(compare(e,l),saved)
    assert(work.apply(e,a) and work.apply(l,b))
    equal(compare(e,l),changed)
end
-- Two editors share a verified source. Deleting an entry on a still
-- deferred map and undoing through an old reference must stay private.
e,l=pair(saved)
local other=layers.open(saved,true)
local function stroke(editor)
    local p=editor.layers[2]
    return assert(work.apply(editor,{{p.tiles,key(2),nil},{p.mask,key(4),nil},{p.tiles,key(3),tile(8)}}))
end
local a,b=stroke(e),stroke(l)
compare(e,l)
assert(other[2].tiles[key(2)]==tile(33,100) and other[2].mask[key(4)]==layers.mask_value(0))
assert(work.apply(e,a) and work.apply(l,b))
equal(compare(e,l),saved)
print('PASS legacy, alpha, hidden, zero opacity, group, mask-only, duplicate, delete, shared references, undo/redo')

local big={stack={},tiles={}}
for i=1,8 do
    local p={tiles={},mask={},visible=i==1,opacity=100}
    for k=1,512 do
        p.tiles[k]={key(k),tile(i*512+k)}
        p.mask[k]={key(k),('%02x'):format(k%255):rep(96)}
    end
    big.stack[i]=p
end
local function bench(lazy)
    collectgarbage('collect')
    local start=os.clock()
    for i=1,10 do
        local planes=layers.open(big,lazy)
        assert(layers.count({layers=planes})==512)
        if lazy then assert(layers.deferredCount(planes)==8) end
    end
    return (os.clock()-start)*100
end
local eager,lazy=bench(false),bench(true)
e,l=pair(big)
local ok,why=work.apply(l,{{l.layers[8].mask,key(513),layers.mask_value(1)}})
assert(not ok and why=='too_many_tiles' and not l.layers[8].mask[key(513)])
compare(e,l)
print(('PASS %d equal full writes%s, 8x512 masks, overflow rollback, open + count mean %.3f ms eager %.3f ms lazy')
    :format(compared,json and ' with JSON' or '',eager,lazy))

