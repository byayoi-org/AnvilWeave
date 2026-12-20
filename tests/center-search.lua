-- Exercise the home editor with simulated DFHack input and a fixed menu.
-- All strings, matching, positions and drawing are handled by the real UI.
COLOR_WHITE,COLOR_GREY,COLOR_YELLOW,COLOR_LIGHTGREEN,COLOR_LIGHTRED=15,7,14,10,12
local rows={}
for _,id in ipairs{'conflicts','repair','plans','impact','watch','diagnostics',
                    'discovery','compat','plugins','lifecycle','storage'} do
    rows[#rows+1]={id=id,page=id}
end
local overview={id='overview',rows={},filters={{},{rows={}},{rows={}},{rows={}}}}
local info={registered=0,blocked=0,warnings=0,groups={overview,{id='health',rows=rows}}}
local widget={onInput=function() return false end}
local host={
    widgets=function() return {Window=widget} end,
    graphics=function() return true end,
    interface_tile=function(x,y) return 1+x+64*y end,
    has_tiles=function() return true end,
    create_tiles=function(_,width)
        local ids={}
        for i=1,width//4 do ids[i]=i+10000 end
        return ids
    end,
    texpos=function(handle) return handle end,
}
function defclass(_,base) return {super=base,ATTRS=function() end} end
local modules={['host-ui']=host,['host-time']={},glyphs={},
    ['center-index']={snapshot=function() return info end}}
function reqscript(path)
    local id=path:match('^internal/anvilweave/(.+)$')
    if not modules[id] then
        local env=setmetatable({},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..path..'.lua','t',env))()
        modules[id]=env
    end
    return modules[id]
end
local home=reqscript('internal/anvilweave/center-home')
local atlas=assert(modules['center-art'].resolve())
local h=setmetatable({state={group=2,lang='en'},frame_body={width=92,height=36}},
                     {__index=home.Home})
function h:getMousePos() return self.x,self.y end
h:reload()
local function press(k) assert(h:onInput{[k]=true},k) end
local function type_text(s)
    for i=1,#s do assert(h:onInput{_STRING=s:byte(i)}) end
end
local function click(x,y)
    h.x,h.y=x,y
    press('_MOUSE_L')
    h.x,h.y=nil,nil
end
local function render(w,height)
    local dc={cells={},tiles={}}
    h.frame_body={width=w,height=height}
    function dc:seek(x,y)
        assert(0<=x and x<w and 0<=y and y<height)
        self.x,self.y=x,y
        return self
    end
    function dc:tile(ch,tile)
        assert(self.x<w)
        local pos=self.y*w+self.x
        self.cells[pos],self.tiles[pos]=string.char(ch),tile
        self.x=self.x+1
    end
    function dc:string(s) for i=1,#s do self:tile(s:byte(i)) end end
    function dc:fill(x,y,right,bottom)
        assert(0<=x and x<=right and right<w and 0<=y and y<=bottom and bottom<height)
    end
    h:onRenderBody(dc)
    return h:geometry(),dc
end

for query,page in pairs{chongtuzhongxin='conflicts',['Chong Tu Zhong Xin']='conflicts',
        yilaizhenduan='diagnostics',lianhexiufu='plans',banbenxunjian='watch',
        xiufujianyi='repair',['version watch']='watch'} do
    press('CUSTOM_CTRL_F')
    type_text(query)
    assert(#h.rows==1 and h.rows[1].page==page,query)
    press('LEAVESCREEN')
end
press('CUSTOM_CTRL_F')
type_text('reair')
press('CUSTOM_HOME')
press('KEYBOARD_CURSOR_LEFT')
press('KEYBOARD_CURSOR_RIGHT')
press('KEYBOARD_CURSOR_RIGHT')
type_text('p')
assert(h.state.query=='repair' and h.state.group==2)
local b,dc=render(90,34)
assert(table.concat(dc.cells,'',b.field+1,b.field+7)=='rep|air')
click(b.field+2,1)
press('CUSTOM_DELETE')
assert(h.state.query=='rpair')
type_text('e')
click(b.field+6,0) -- after the displayed "a", accounting for the caret cell
assert(h:onInput{_STRING=0} and h.state.query=='repir')
type_text('a')
press('CUSTOM_END')
press('KEYBOARD_CURSOR_RIGHT')
press('CUSTOM_DELETE')
assert(h.state.query=='repair' and h:geometry().pos==6)
press('CUSTOM_CTRL_END')
assert(h.index==#h.rows)
press('KEYBOARD_CURSOR_LEFT')
assert(h.index==#h.rows and h.state.group==2)
press('LEAVESCREEN')

press('CUSTOM_CTRL_F')
for key,digit in pairs{KEYBOARD_CURSOR_LEFT=4,KEYBOARD_CURSOR_RIGHT=6,KEYBOARD_CURSOR_UP=8,
                      KEYBOARD_CURSOR_DOWN=2,STANDARDSCROLL_PAGEUP=9,STANDARDSCROLL_PAGEDOWN=3} do
    local q=h.state.query
    assert(h:onInput{_STRING=48+digit,[key]=true})
    assert(h.state.query==q..digit and h.state.group==2)
end
press('LEAVESCREEN')
local long=string.rep('01234567',8)
for _,graphics in ipairs{false,true} do
    h.state.atlas=graphics and atlas or nil
    h:reload()
    for _,size in ipairs{{68,26},{68,25},{46,17}} do
        b,dc=render(table.unpack(size))
        local x,y=b.w-1,b.top+b.count*b.step-1
        assert(b.scrollable and h:hit(x,y,b)=='down')
        if graphics then assert(dc.tiles[y*b.w+x]==atlas.scroll[3][2])
        else assert(dc.cells[y*b.w+x]=='v') end
        local i=h.index
        click(x,y)
        assert(h.index==i+1)
    end
    press('CUSTOM_CTRL_F')
    type_text(long..'!') -- 64-byte cap
    assert(h.state.query==long)
    for _,w in ipairs{46,90,155,68} do
        press('CUSTOM_END')
        b,dc=render(w,26)
        assert(table.concat(dc.cells,'',b.field+1,b.find-2)==long:sub(-b.capacity))
        click(b.field+1,1)
        assert(h:geometry().pos==#long-b.capacity)
        press('CUSTOM_HOME')
        b,dc=render(w,26)
        assert(table.concat(dc.cells,'',b.field+2,b.find-1)==long:sub(1,b.capacity))
        if graphics then assert(dc.tiles[b.field+1]==atlas.hub.field[1][3])
        else assert(dc.cells[b.field+1]=='|') end
    end
    press('LEAVESCREEN')
end
press('KEYBOARD_CURSOR_LEFT')
assert(h.state.group==1)
print('PASS home search, editing, pinyin, mixed digit events, cursor clipping and compact scroll')
