-- Exercise the journal with a memory filesystem. An optional argument is
-- DFHack's json/internal.lua, solely for running the same cases with JSON.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local real=arg[1] and assert(loadfile(arg[1]))()
local files,docs,mods={},{},{}
local function encode(v)
    if real then return real:encode(v) end
    docs[#docs+1]=v
    return tostring(#docs)
end
local function decode(bytes)
    if real then return real:decode(bytes) end
    return assert(docs[tonumber(bytes)])
end
local writes=0
local function open(path,mode)
    if mode=='rb' then
        local s=files[path]
        if not s then return end
        local offset=0
        return {read=function(_,n)
                if offset>=#s then return nil end
                local data=s:sub(offset+1,offset+n)
                offset=offset+#data
                return data
            end,
            seek=function(_,whence,n)
                local start=({set=0,cur=offset,['end']=#s})[whence or 'cur']
                offset=assert(start)+(n or 0)
                return offset
            end,close=function()return true end}
    end
    assert(mode=='wb' and not files[path])
    writes=writes+1
    return {write=function(_,s)files[path]=s;return true end,close=function()return true end}
end
local function mod(name)
    name=name:match('[^/]+$')
    if not mods[name] then
        local env=setmetatable({reqscript=mod,io={open=open},
            os={rename=function(a,b)
                    assert(not files[b]);files[b],files[a]=assert(files[a]),nil;return true
                end,remove=function(path)files[path]=nil;return true end},
            dfhack={filesystem={exists=function(p)return files[p]~=nil end}},
            require=function(n)assert(n=='json');return {encode=encode,decode=decode}end},{__index=_G})
        mods[name]=env
        assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    end
    return mods[name]
end
local journal,planes,ui,brush=mod('revisions'),mod('layers'),mod('revision-ui'),mod('brush')
local site='abc1234567890def'
local path='t/aw-studio-'..site..'.json'
local rows={('#'):rep(66)}
for i=1,8 do rows[i+1]='#'..('o'):rep(64)..'#' end
rows[10]=rows[1]
local layout={format='aw-fort-1',width=66,height=10,depth=1,
    buildings={{x=0,y=0,z=0,width=66,height=10,levels={rows}}},
    anchor={site=site,x=20,y=32,z=4}}
local function sample(n)
    local doc={layout=layout,format='aw-fort-project-1',tiles={},zones={{'0:0',n==1 and 'vault' or 'frost'}},
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
    local stack=planes.open(doc)
    for i=4,8 do stack[i]={tiles={},mask={},opacity=100,visible=true} end
    local function art(j)return brush.encode(string.char(j%256,j//256,49,255):rep(96))end
    doc.stamp=art(n)
    for j=0,511 do
        local k=('0:0:%dx%d:floor'):format(j%64+1,j//64+1)
        local v=art(j)
        if not (j==1 and n==1 or j==2 and n==2) then
            stack[1].tiles[k]=(j==3 and n==1) and art(900) or v
        end
        if j==27 then
            stack[8].tiles[k]=art(n)
            stack[8].mask[k]=string.char(40+n):rep(96)
        end
    end
    stack[8].name='Hidden'
    stack[8].visible=false
    stack[8].brightness=10*n
    stack[8].warmth=-10*n
    assert(planes.write({layers=stack},doc))
    return doc
end
local old,new=sample(1),sample(2)
local a,b=encode(old),encode(new)
local function run(fn,hook)
    local count,committed=0,false
    local co=coroutine.create(function()
        return fn(function(stage)
            assert(not committed,'unexpected yield after commit')
            if stage=='commit' then committed=true end
            count=count+1
            coroutine.yield(stage)
        end)
    end)
    while true do
        local ok,val,why=coroutine.resume(co)
        assert(ok,val)
        if coroutine.status(co)=='dead' then return val,why,count,committed end
        if hook then hook(count,val) end
    end
end
files[path]=a
local ok,why,steps,committed=run(function(check)return journal.save(path,a,b,false,check) end,
    function()assert(writes==0 and files[path]==a)end)
assert(ok and committed and steps>10 and files[path]==b and files[path..'.bak']==a,why)
assert(journal.record(path,b,'draft'))
local e={doc=new,path=path,page='backups',copies=journal.list(path),selected=2}
local wrote=writes
local function action(name,value,hook)
    local handled,_,steps,commit=run(function(check)return journal.inspect(e,name,value,check) end,hook)
    assert(handled and not commit and wrote==writes and files[path]==b)
    return steps
end
local displays=0
local function display()
    for _,zh in ipairs{false,true} do
        e.zh=zh
        local buttons={}
        local c={W=1152,H=752,e=e,painted=0}
        function c:box(x,y,w,h)
            assert(x>=0 and y>=0 and w>0 and h>0 and x+w<=self.W and y+h<=self.H)
        end
        local function width(str)
            local n=0
            for _,cp in utf8.codes(str)do n=n+(cp<128 and 8 or 16)end
            return n
        end
        function c:text(x,y,str,color,max)self:box(x,y,math.min(width(str),max or 9999),16) end
        function c:feature(x,y,w,h,theme,id,art)
            self:box(x,y,w,h)
            assert(brush.pixels(art))
            self.painted=self.painted+1
        end
        local function center(c,x,y,w,h,str)
            c:box(x,y,w,h)
            assert(width(str)<=w,str)
        end
        local function button(c,x,y,w,str,op,value,on,h)
            c:box(x,y,w,h)
            assert(width(str)<=w,str)
            for _,r in ipairs(buttons)do
                assert(x>=r.x+r.w or r.x>=x+w or y>=r.y+r.h or r.y>=y+h,op)
            end
            buttons[#buttons+1]={x=x,y=y,w=w,h=h}
        end
        ui.render(c,button,center)
        assert(c.painted<=512)
        displays=displays+1
    end
end
display()
assert(action('copyView')>10)
assert(not e.inspection.compare and e.inspection.depthB==8 and e.inspection.layers[0].target==511)
display()
action('copyClose')
action('copyPin')
e.selected=1
display()
assert(action('copyView')>10)
local v=e.inspection
assert(v.changedLayers==2 and v.zones==1 and v.brush and v.base==0)
local flat=v.layers[0]
assert(flat.added==1 and flat.removed==1 and flat.changed==1 and #flat.pages>=2)
assert(flat.pages[1].diff==3)
assert(v.layers[8].settings==2 and v.layers[8].masks==1 and v.layers[8].changed==1)
local function pages()
    local n=0
    for _,p in ipairs(v.layers[v.plane].pages) do
        n=n+#p
        assert(#p<=256)
        display()
        action('copyPage',1)
    end
    assert(v.page==1)
    return n
end
assert(pages()==512)
action('copyLayer',8)
assert(pages()==1)
assert(v.layers[8].params[1].key=='brightness' and v.layers[8].params[1].a==10)
action('copyPage','settings')
assert(v.layers[8].setting==2 and v.layers[8].params[2].b==-20)
display()
action('copyLayer',4)
display()
action('copyClose')
assert(not e.inspection and e.copyBase==2)
local selected=path..'.awb1'
local original=files[selected]
action('copyView',nil,function(n)
    if n==12 then files[selected]=original:sub(1,-2)..'!' end
end)
assert(not e.inspection and e.message=='backup_changed',e.message)
action('copyView')
assert(not e.inspection and e.message=='invalid_backup',e.message)
files[selected]=original
e.selected=3
action('copyView')
assert(e.inspection.compare and e.inspection.changedLayers==0)
display()
local last=writes
-- Interference after the final yield must not mutate any original slot.
local success,err=run(function(check)return journal.save(path,b,a,false,check)end,
    function(_,stage)if stage=='commit' then files[path]='external edit' end end)
assert(not success and err=='project_changed' and writes==last and files[path]=='external edit')
files[path]=b
local draft=path..'.awb7'
local saved=files[draft]
success,err=run(function(check)return journal.record(path,a,'draft',check)end,
    function(_,stage)if stage=='commit' then files[draft]=nil end end)
assert(not success and err=='backup_changed' and writes==last and saved)
print('PASS journal preview & comparison: 512 cells, mask and hidden art changes, races, legacy copy, slicing, bilingual views',displays)
