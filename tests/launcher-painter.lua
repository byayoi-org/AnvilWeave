-- Model the overlay's visibility, input and painting phases independently.
local scripts='mod/anvilweave/scripts_modinstalled/'
local prefix='internal/anvilweave/'
local focused,text_mode,graphics=true,false,false
local polls,focus_reads,input_reads,mouse_reads,opens,fallback=0,0,0,0,0,0
local changed
local parent={}
function parent:render(dc)
    fallback=fallback+1
    assert(dc.is_parent)
end
local modules={
    ['host-ui']={
        default_focus=function() focus_reads=focus_reads+1;return focused end,
        input_allowed=function() input_reads=input_reads+1;return focused and not text_mode end,
        overlay=function() return {OverlayWidget=parent} end,
        has_tiles=function() return graphics end,
        create_sheet=function()
            local handles={}
            for i=1,72 do handles[i]=i end
            return handles
        end,
        texpos=function(handle) return handle end,
    },
    ['host-site']={loaded=function() return true end},
    ['host-events']={on_state=function(_,f) changed=f end},
    hosts={in_fortress=function() return true end},
    data={read=function() return {} end,write=function() end},
    ['compat-watch']={pending=function() polls=polls+1 end},
    registry={has_blocked=function() return false end},
    manager={show=function() opens=opens+1 end},render={},
}
local function stub(_,base)
    local class={super=base,subviews={}}
    function class.ATTRS(attrs) for k,v in pairs(attrs) do class[k]=v end end
    return class
end
local function load(name)
    local env=setmetatable({defclass=stub,COLOR_WHITE=15,COLOR_YELLOW=14,
        reqscript=function(path) return assert(modules[path:match('[^/]+$')],path) end},
        {__index=_G})
    assert(loadfile(scripts..name..'.lua','t',env))()
    return env
end
modules['launcher-art']=load(prefix..'launcher-art')
modules.launcher=load(prefix..'launcher')
local w=load('anvilweave-render').OVERLAY_WIDGETS.launcher
assert(w.viewscreens=='dwarfmode')
local function inside(r,x,y)
    return x>=r.clip_x1 and x<=r.clip_x2 and y>=r.clip_y1 and y<=r.clip_y2
end
local function move(x,y)
    w.frame_body={x1=x,y1=y,x2=x+3,y2=y+2,width=4,height=3,
        clip_x1=x,clip_y1=y,clip_x2=x+3,clip_y2=y+2,inClipGlobalXY=inside}
end
local hot=false
function w:getMousePos()
    mouse_reads=mouse_reads+1
    if hot then return 0,0 end
end
local dc={is_parent=true,x1=17,y1=6,x=84,y=44,
    clip_x1=17,clip_y1=6,clip_x2=120,clip_y2=60,inClipGlobalXY=inside}
local cells
function dc:seek(x,y) self.x,self.y=self.x1+x,self.y1+y;return self end
function dc:tile(ch,pos)
    local b=w.frame_body
    assert(inside(self,self.x,self.y) and inside(b,self.x,self.y))
    assert(self.x==b.x1+#cells%4 and self.y==b.y1+#cells//4)
    cells[#cells+1]=pos or ch
    self.x=self.x+1
end
function dc:string(s) for i=1,#s do self:tile(s:sub(i,i)) end end
local function draw()
    cells={}
    if w.visible() then w:render(dc) end
    assert(dc.x==84 and dc.y==44)
    return #cells
end
move(26,6)
assert(draw()==12 and table.concat(cells)=='+--+|AW|+--+')
move(48,23)
assert(draw()==12)
focused=false
w:overlay_onupdate()
assert(draw()==0 and polls==0 and mouse_reads==2)
focused=true
assert(not w:onInput{SELECT=true} and mouse_reads==2)
assert(not w:onInput{_MOUSE_L=true} and input_reads==0)
hot=true
text_mode=true
assert(not w:onInput{_MOUSE_L=true} and opens==0)
text_mode=false
assert(w:onInput{_MOUSE_L=true} and opens==1)
focused=false
assert(not w:onInput{_MOUSE_L=true} and opens==1)
focused=true
assert(modules.launcher.set('shown',false))
local before=focus_reads
for i=1,100 do assert(draw()==0) end
assert(focus_reads==before)
w:overlay_onupdate()
assert(polls==1)
changed('map_unloaded')
graphics=true
changed('map_loaded')
assert(draw()==12 and cells[1]==5 and cells[12]==56)
dc.clip_x2=49
assert(draw()==0 and fallback==1)
dc.clip_x2=120
w.frame_body.clip_y1=24
assert(draw()==0 and fallback==2)
move(105,40)
w.subviews[1]={}
assert(draw()==0 and fallback==3)
w.subviews[1]=nil
assert(draw()==12 and fallback==3)
print('PASS launcher parent painter, translated origin, clipping, movement, focus and hidden icon')
