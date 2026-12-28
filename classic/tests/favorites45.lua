-- No game required. Simulate a shifted / scaled viewport and shared HUD.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local loaded={}
local function module(id)
    local name=id:match('[^/]+$')
    if loaded[name] then return loaded[name] end
    local env=setmetatable({reqscript=module},{__index=_G})
    loaded[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local s,brush=module('shelf'),module('brush')
local function fixture()
    local p={name='锦绣地砖_2x2.png',w=2,h=2,category='floor',cells={}}
    for i=1,4 do p.cells[i]=string.rep(string.char(i),384) end
    p.raw=p.cells[1]
    return p
end
local fake={}
local empty={format='aw-brush-favorites-1',items={}}
local f=assert(s.favorites(empty))
local src={items={fixture()}}
local doc,why=s.toggle(fake,f,src,1)
assert(why=='starred' and f.count==0 and #doc.items==1)
local one=assert(s.favorites(doc))
local p={name='#32  floor',category='floor',w=1,h=1,raw=string.rep('Q',384),index=32}
local pack={items={p},pack='aw_sample44'}
local more=assert(s.toggle(fake,one,pack,1))
if arg[1] then
    local json=assert(loadfile(arg[1]))()
    more=json:decode(json:encode(more))
end
local two=assert(s.favorites(more))
assert(two.count==5 and #two.list==2)
local function page(q,f) return s.page(fake,1,'all',nil,q,f or two,true) end
local a=page('AW_sample44 #32')
assert(a.total==1 and a.items[1].raw==p.raw and a.items[1].starred)
assert(page('floor').total==2 and page('.*').total==0)
local b=page('2x2 地砖')
assert(b.total==1 and b.items[1].starred and b.counts.large==1)
assert(s.pick(fake,b,1).cells[4]==src.items[1].cells[4])
local fewer,status=s.toggle(fake,two,b,1)
assert(status=='unstarred' and #fewer.items==1 and #more.items==2)
assert(not s.favorites{format=empty.format,items={false}})
assert(not s.favorites{format=empty.format,items={doc.items[1],doc.items[1]}})
local data=doc.items[1].data
data[1]='invalid'
assert(not s.favorites(doc))
local max={format=empty.format,items={}}
for i=1,128 do
    local r=fixture();r.name=i..'.png'
    r.data={};for n=1,4 do r.data[n]=brush.encode(r.cells[n]) end
    max.items[i]=r
end
assert(select(2,s.toggle(fake,assert(s.favorites(max)),src,1))=='favorites_limit')
print('PASS favorites copy, reload, CJK and token filters, local and atlas, removal, malformed and 512-cell cap')

