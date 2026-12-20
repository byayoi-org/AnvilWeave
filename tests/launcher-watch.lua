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
