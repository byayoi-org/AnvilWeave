-- Verify the toolbar art with a simulated DFHack texture grid.
local available,created,rebound,lost=false,0,0,nil
local host={
    has_tiles=function() return available end,
    create_sheet=function(pixels,w,h,tw,th)
        assert(w==192 and h==36 and tw==8 and th==12 and #pixels==w*h)
        created=created+1
        local handles={}
        for i=1,72 do handles[i]=i*3 end
        return handles
    end,
    texpos=function(handle)
        if handle~=lost then return rebound+handle*2 end
    end,
}
local art=setmetatable({COLOR_WHITE=15,COLOR_YELLOW=14,COLOR_LIGHTRED=12,
    reqscript=function(k)
        assert(k=='internal/anvilweave/host-ui')
        return host
    end},{__index=_G})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/launcher-art.lua','t',art))()
local dc={}
function dc:seek(x,y)
    self.x,self.y=x,y
    return self
end
local function put(value)
    assert(dc.x>=0 and dc.x<=3 and dc.y>=0 and dc.y<=2)
    dc[dc.y*4+dc.x+1]=value
    dc.x=dc.x+1
end
function dc:tile(ch,pos,pen)
    assert(ch==32 and pen.keep_lower and pen.fg==15)
    put(pos)
end
function dc:string(s,color)
    for ch in s:gmatch('.') do
        if ch=='!' then assert(color==12) end
        put(ch)
    end
end
assert(not art.resolve() and created==0)
art.paint(dc,nil,false,false)
assert(table.concat(dc)=='+--+|AW|+--+')
art.paint(dc,nil,true,true)
assert(table.concat(dc)=='+--!|AW|+--+')
available=true
local original=assert(art.resolve())
local sheet=art.launcher_sheet
assert(sheet.width==192 and sheet.height==36 and #sheet.handles==72)
local glint,hover=0,0
for y=0,35 do
    for x=0,31 do
        local i=1+x+y*192
        local p=sheet.pixels
        if p[i]~=p[i+32] then hover=hover+1 end
        for _,j in ipairs{i,i+32} do
            if p[j+64]~=p[j+128] then assert(x>=19 and y<=10) end
            if p[j]~=p[j+64] then
                assert(x>=19 and y<=10)
                if p[j+64]==0xff4635ff then glint=glint+1 end
            end
        end
    end
end
assert(glint>0 and hover>0)
-- A temporarily unavailable handle must not result in a partial icon.
lost=sheet.handles[72]
assert(not art.resolve())
lost,rebound=nil,3000
local atlas=assert(art.resolve())
assert(original[1][1][1]~=atlas[1][1][1] and created==1)
for v=0,5 do
    art.paint(dc,atlas,v%2==1,v==2 or v==3,v>=4)
    for i=1,12 do
        local index=((i-1)//4)*24+v*4+(i-1)%4+1
        assert(dc[i]==rebound+index*6)
    end
end
print('PASS AW launcher art, six variants, one sheet, texture rebind and text fallback')
