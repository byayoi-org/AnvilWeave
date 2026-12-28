-- Exercise the new footer in the real quick menu with the real atlas and glyphs.
COLOR_GREY,COLOR_WHITE,COLOR_YELLOW,COLOR_LIGHTGREEN,COLOR_LIGHTRED=7,15,14,10,12
local window={}
function window:show() return self end
function window:raise() return self end
function window:dismiss() self:onDismiss() end
function window:addviews(children)
    for _,v in ipairs(children) do
        self.subviews[v.view_id],v.parent_view=v,self
    end
end
function window:getMousePos() return self.x,self.y end
function window:onInput() return false end
function defclass(_,base)
    local t={super=base,ATTRS=function() end}
    t.__index=t
    return setmetatable(t,{__index=base,__call=function(c,obj)
        obj.subviews={}
        setmetatable(obj,c)
        obj:init()
        return obj
    end})
end

local quick,onstate,locale,mode,alert,fortress,loaded
local queries,opened,edits=0,0,0
local modules={
    anvilweave={VERSION='1.0.0'},
    ['host-events']={on_state=function(_,f) onstate=f end},
    hosts={in_fortress=function() return fortress end},
    ['host-site']={loaded=function() return loaded end},
    ['host-ui']={
        gui=function() return {ZScreen=window} end,
        widgets=function() return {Window=window} end,
        graphics=function() return mode~='text' end,
        has_tiles=function() return mode=='tiles' end,
        interface_tile=function(x,y) return y*100+x+1 end,
        texpos=function(t) return t end,
        create_tiles=function(_,w)
            local ids={}
            for i=1,w//4 do ids[i]=i end
            return ids
        end,
    },
    launcher={
        settings=function() return {shown=true,badge=true} end,
        set=function(key) assert(key=='badge');edits=edits+1;return false end,
    },
    ['center-index']={preference=function() return locale end},
    ['compat-watch']={pending=function(auto)
        assert(auto==false and fortress and loaded)
        queries=queries+1
        if alert=='unavailable' then error('unsupported') end
        return alert
    end},
    manager={show=function(page)
        assert(page=='watch' and not quick.view)
        opened=opened+1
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
quick=reqscript('internal/anvilweave/launcher-menu')

local function render(m)
    local w,h=m.frame_body.width,m.frame_body.height
    local dc={}
    function dc:seek(x,y)
        assert(x>=0 and x<w and y>=0 and y<h)
        self.x,self.y=x,y
        return self
    end
    function dc:tile(ch)
        assert(self.x<w)
        if self.y==h-2 then self[self.x]=string.char(ch) end
        self.x=self.x+1
    end
    function dc:string(s) for i=1,#s do self:tile(s:byte(i)) end end
    function dc:fill(x,y,a,b) assert(x>=0 and y>=0 and a<w and b<h) end
    m:onRenderBody(dc)
    return dc
end
local function open(h,w)
    local m=quick.show().subviews.menu
    assert(quick.show().subviews.menu==m)
    m.frame_body={width=w,height=h}
    return m
end

mode,locale,fortress,loaded='text','en',false,true
for _,stage in ipairs{'title','no site','unsupported'} do
    fortress,loaded,alert=stage~='title',stage~='no site','unavailable'
    local m=open(17,34)
    assert(not m:onInput{CUSTOM_CTRL_W=true} and m.row_count==4 and render(m)[6]=='I')
    assert(m:onInput{LEAVESCREEN=true})
end
assert(queries==1 and opened==0)

local count=0
for _,style in ipairs{'text','tiles','fallback'} do
    for _,lang in ipairs{'en','zh-cn','zh-tw'} do
        for _,h in ipairs{14,16,17,20} do
            local w=h==17 and 34 or 29
            mode,locale,alert=style,lang,h%2==0
            local m=open(h,w)
            count=count+1
            assert(queries==count+1 and m.pending==alert)
            if style=='tiles' and lang~='en' then assert(m.labels.watchnormal and m.labels.watchgold) end
            assert(m:onInput{KEYBOARD_CURSOR_UP=true} and m.index==5)
            local frame=render(m)
            assert(frame[6]=='W' and (frame[w-6]=='!')==alert)
            assert(m:onInput{KEYBOARD_CURSOR_DOWN=true} and m.index==1)
            m.x,m.y=w-1,h-3
            assert(not m:hit())
            m.y=h-1
            assert(m:hit()==5)
            if h==17 then
                m:activate(4)
                assert(m.failed and render(m)[6]=='W')
                assert(m:onInput{KEYBOARD_CURSOR_DOWN=true} and m.index==5)
                assert(m:onInput{SELECT=true})
            elseif h==20 then assert(m:onInput{CUSTOM_CTRL_W=true})
            else assert(m:onInput{_MOUSE_L=true}) end
            assert(not quick.view and opened==count and queries==count+1)
        end
    end
end
assert(count==36 and edits==9)
local m=open(17,34)
onstate('map_unloaded')
m:activate(5)
assert(not quick.view and opened==count)
print('PASS quick menu watch, one read per open, preserved controls, 36 layouts and stale view')

-- Use the real launcher to test the gap between a preference change and
-- DFHack's next update. A hidden icon still polls the compatibility watch.
local state={config={},db={}}
local parent={width=120,height=60}
local widget={frame={l=9,t=0,w=4,h=3},frame_parent_rect=parent,getMousePos=function() end}
local function peer(id,x,y)
    local w={frame={l=x,t=y,w=4,h=3},frame_parent_rect=parent,
        viewscreens='dwarfmode',updateLayout=function() end}
    state.config[id]={enabled=true}
    state.db[id]={widget=w}
    return w
end
local overlay={get_state=function() return state end}
local gui={compute_frame_rect=function(_,_,f)
    return {x1=f.l,y1=f.t,x2=f.l+f.w-1,y2=f.t+f.h-1}
end}
local amber,refuse
modules['host-ui'].overlay=function() return overlay end
modules['host-ui'].gui=function() return gui end
modules['launcher-art']={resolve=function() end,
    paint=function(_,_,_,_,changed) amber=changed end}
modules['compat-watch'].pending=function(auto) assert(auto);return alert end
modules.registry={has_blocked=function() return false end}
modules.data={read=function() return {} end,write=function() assert(not refuse) end}
modules.launcher=nil
local launcher=reqscript('internal/anvilweave/launcher')
for i=1,48 do peer(i,20+i,0) end
local obstacle=peer('obstacle',9,4)
launcher.update(widget)
if ...=='bench' then
    for i=1,3 do
        collectgarbage('collect')
        collectgarbage('stop')
        local base=collectgarbage('count')
        local start=os.clock()
        for j=1,1000 do launcher.update(widget) end
        local ms=(os.clock()-start)*1000
        local kb=collectgarbage('count')-base
        collectgarbage('restart')
        print(('1000 launcher updates with 49 peers: %.2f KiB, %.2f ms'):format(kb,ms))
    end
end
-- A removed obstacle must not reserve its slot in a later conflict.
state.config.obstacle.enabled=false
local displaced=peer('conflict',9,0)
launcher.update(widget)
assert(displaced.frame.l==9 and displaced.frame.t==4)
state.config.obstacle.enabled=true
launcher.update(widget)
assert(displaced.frame.l==4 and displaced.frame.t==4 and obstacle.frame.l==9)
alert=true
launcher.update(widget)
launcher.draw(widget)
assert(amber)
refuse=true
assert(not launcher.set('shown',false))
launcher.draw(widget)
assert(amber and launcher.visible())
refuse=false
assert(launcher.set('shown',false) and not launcher.visible())
assert(displaced.frame.l==9 and displaced.frame.t==0)
launcher.update(widget)
assert(launcher.set('shown',true) and launcher.visible())
launcher.draw(widget)
assert(not amber,'stale compatibility badge after re-show')
launcher.update(widget)
launcher.draw(widget)
assert(amber)
assert(launcher.set('badge',false) and launcher.set('badge',true))
launcher.draw(widget)
assert(not amber,'stale compatibility badge after badge toggle')
print('PASS launcher preferences clear stale notices and preserve dynamic layout')
