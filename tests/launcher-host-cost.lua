-- Offline count of host pen conversions. Compare the fast path with the
-- clipped Painter path, including changing background and texture bindings.
local root='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
local calls,parses,output=0,0,{}
local function parse(parent,spec)
    parses=parses+1
    if type(spec)=='table' then return spec end
    return {fg=spec,bg=parent.bg}
end
local function put(p,x,y,value,map)
    calls=calls+1
    output[calls]=table.concat({x,y,p.fg,p.bg or '-',tostring(p.keep_lower),value,tostring(map)},',')
end
local screen={paintString=put,paintTile=function(p,x,y,ch,pos,map)
    assert(ch==32 and pos)
    put(p,x,y,pos,map)
end}
local Painter={}
function Painter:seek(x,y) self.x,self.y=x+self.x1,y+self.y1 return self end
function Painter:string(s,c) put(parse(self.cur_pen,c),self.x,self.y,s,self.to_map) end
function Painter:tile(ch,pos,c)
    screen.paintTile(parse(self.cur_pen,c),self.x,self.y,ch,pos,self.to_map)
    self.x=self.x+1
end
local dc=setmetatable({x1=3,y1=4,cur_pen={bg=0},to_map=false},{__index=Painter})
local host=setmetatable({dfhack={pen={parse=parse},screen=screen},
    package={loaded={gui={Painter=Painter}}}},{__index=_G})
assert(loadfile(root..'host-ui.lua','t',host))()
local art=setmetatable({COLOR_WHITE=15,COLOR_LIGHTRED=12,COLOR_YELLOW=14,
    reqscript=function() return host end},{__index=_G})
assert(loadfile(root..'launcher-art.lua','t',art))()
local atlas={}
for i=1,6 do
    atlas[i]={}
    for y=1,3 do
        local row={}
        for x=1,4 do row[x]=i*100+y*10+x end
        atlas[i][y]=row
    end
end
local function draw(a,v,left,top)
    calls,parses,output=0,0,{}
    art.paint(dc,a,v%2==1,v==2 or v==3,v>=4,left,top)
    return table.concat(output,'|')
end
for i=0,23 do
    local v=i%6
    dc.cur_pen.bg=i%8
    dc.x1,dc.y1=i+6,i+9
    atlas[v+1][1][1]=2000+i
    local text=draw(nil,v)
    assert(parses==calls)
    local tiles=draw(atlas,v)
    assert(parses==12 and calls==12)
    dc.x1,dc.y1=3,4
    assert(draw(nil,v,i+3,i+5)==text)
    assert(parses==((v==2 or v==3 or v==4) and 2 or 1))
    assert(draw(atlas,v,i+3,i+5)==tiles and parses==(i==0 and 1 or 0))
end
-- Bypass optimization for maps, custom painters, and hosts without parsing.
dc.to_map=true
draw(atlas,0,0,0)
assert(parses==12)
dc.to_map=false
dc.string=function(self,...) return Painter.string(self,...) end
draw(nil,0,0,0)
assert(parses==3)
dc.string=nil
host.dfhack.pen.parse=nil
draw(atlas,0,0,0)
assert(parses==12)
local colors={}
screen.paintString=function(p,_,_,s)
    assert(p.fg==s%8 and p.bold==(s>=8))
    if colors[s] then assert(colors[s]==p) end
    colors[s]=p
end
for _=1,2 do for c=0,15 do host.text(0,0,c,c) end end
print('PASS launcher host calls, output parity, palette reuse and painter fallback')
