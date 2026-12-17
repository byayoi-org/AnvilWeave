-- Exercise the real menu, shared artwork and glyphs without a running fortress.
COLOR_GREY,COLOR_WHITE,COLOR_YELLOW,COLOR_LIGHTGREEN,COLOR_LIGHTRED=7,15,14,10,12
local widget={}
function widget:show() return self end
function widget:raise() self.raised=true;return self end
function widget:dismiss() self:onDismiss() end
function widget:addviews(children)
    for _,child in ipairs(children) do
        self.subviews[child.view_id]=child
        child.parent_view=self
    end
end
function widget:getMousePos() return self.x,self.y end
function widget:onInput() return false end
function widget:onRenderFrame() end
function defclass(_,base)
    local cls={super=base,ATTRS=function() end}
    cls.__index=cls
    return setmetatable(cls,{__index=base,__call=function(c,o)
        o.subviews={}
        o.frame_body={width=34,height=17}
        setmetatable(o,c)
        o:init()
        return o
    end})
end

local event,graphics,tiles,lang,fail=nil,false,true,'zh-cn',false
local options={shown=true,badge=true}
local home={state={}}
function home:showStatus(i)
    assert(i==2 and self.state.status~=3)
    self.state.status,self.state.query=3,nil
end
function home:rebuild() assert(self.state.query==nil);self.rebuilt=true end
local count,opened=0,0
local modules={
    anvilweave={VERSION='1.54.1'},
    ['host-time']={},
    ['host-events']={on_state=function(_,fn) event=fn end},
    ['host-ui']={
        gui=function() return {ZScreen=widget} end,
        widgets=function() return {Window=widget} end,
        graphics=function() return graphics end,
        has_tiles=function() return tiles end,
        interface_tile=function(x,y) return y*100+x+1 end,
        texpos=function(t) return t end,
        create_tiles=function(p,w)
            assert(#p==w*24)
            local out={}
            for i=1,w//4 do count=count+1;out[i]=count end
            return out
        end,
    },
    launcher={
        settings=function() return {shown=options.shown,badge=options.badge} end,
        set=function(k,v)
            if fail then return nil,'refused' end
            assert(options[k]~=nil and options[k]~=v)
            options[k]=v
            return true
        end,
    },
    ['center-index']={preference=function() return lang end},
    manager={show=function(page)
        assert(page=='home')
        opened=opened+1
        return {subviews={home=home}}
    end},
}
function reqscript(name)
    local id=name:gsub('^internal/anvilweave/','')
    if not modules[id] then
        local env=setmetatable({},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[id]=env
    end
    return modules[id]
end

local screen=reqscript('internal/anvilweave/launcher-menu')
local function show()
    local view=screen.show()
    assert(view==screen.view and screen.show()==view and view.raised)
    return view.subviews.menu
end
local function click(m,x,y)
    m.x,m.y=x,y
    assert(m:onInput{_MOUSE_L=true})
    m.x,m.y=nil,nil
end
local function render(m,w,h)
    local dc={w=w+8,h=h+6}
    local function check(x,y) assert(x>=0 and y>=0 and x<dc.w and y<dc.h) end
    function dc:seek(x,y) check(x,y);self.x,self.y=x,y;return self end
    function dc:fill(x,y,r,b,p) check(x,y);check(r,b);assert(p.tile) end
    function dc:tile(_,id) check(self.x,self.y);self.x=self.x+1;assert(id>0) end
    function dc:string(s) check(self.x+#s-1,self.y);self[#self+1]=s end
    m.frame_body={width=w,height=h}
    m:onRenderFrame(dc,{x1=0,y1=0,x2=w+7,y2=h+5})
    dc.w,dc.h=w,h
    m:onRenderBody(dc)
    return table.concat(dc)
end
local m=show()
local text=render(m,34,17)
assert(text:find('Show toolbar icon') and text:find('Ctrl%-I'))
click(m,4,5)
assert(opened==0 and m.index==1)
assert(m:onInput{KEYBOARD_CURSOR_UP=true} and m.index==4)
assert(m:onInput{SELECT=true} and not options.badge and options.shown)
fail=true
click(m,3,9)
assert(options.shown and render(m,34,17):find('Could not save'))
fail=false
click(m,33,10)
assert(not options.shown and not m.failed)
assert(m:onInput{KEYBOARD_CURSOR_UP=true} and m.index==2)
assert(m:onInput{SELECT=true} and not screen.view and home.state.status==3)
home.state.query='other'
click(show(),10,6)
assert(not screen.view and home.rebuilt and opened==2)
click(show(),10,4)
assert(not screen.view and opened==3)

graphics=true
for _,locale in ipairs{'zh-cn','zh-tw','en'} do
    lang=locale
    m=show()
    assert((m.labels~=nil)==(locale~='en'))
    for _,size in ipairs{{34,17},{29,14},{28,13}} do
        m.x,m.y=17,7
        render(m,size[1],size[2])
    end
    render(m,34,17)
    click(m,31,1)
    assert(not screen.view)
end
lang,tiles='zh-cn',false
m=show()
assert(not m.labels and not m.atlas.hub)
render(m,34,17)
assert(m:onInput{_MOUSE_R=true} and not screen.view)
assert(show():onInput{LEAVESCREEN=true} and not screen.view)
for _,key in ipairs{'map_unloaded','map_loaded','world_unloaded'} do
    show()
    event(key)
    assert(not screen.view)
end
print('PASS AW quick menu, routing, input, persistence failures, graphics, fonts and unload')
