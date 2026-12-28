--@ module=true
-- Camera transform and clipping for the editor's transparent map page.
-- No global game input, native writes or world data are retained.
local root='internal/anvilweave/ascii-v1/'
local work=reqscript(root..'workbench')
local layers=reqscript(root..'layers')
local function project(e,v,x,y)
    return (v.ox+x*v.cell_w)/e.scale,(v.oy+y*v.cell_h)/e.scale
end
local top=90
function allowed(e,v,mask,x,y)
    if not v or x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return false end
    if mask[(y-v.top)*v.cols+x-v.left] then return false end
    local _,py=project(e,v,x,y)
    if py<(e.page=='direct' and top or 58) then return false end
    return v.revealed(x,y,v.z)
end
-- The editing lens projects actual revealed construction cells. It never
-- rescales the host UI or changes the game's font, zoom or camera.
local function lens(e,v)
    if not v or not e.zoom or e.page~='direct' then return end
    local z=e.zoom
    local tw,th=v.cell_w*z.scale,v.cell_h*z.scale
    local l=math.max(0,v.ox+v.x1*v.cell_w)
    local t=math.max(math.ceil(top*e.scale),v.oy+v.y1*v.cell_h)
    local right,bottom=v.ox+(v.x2+1)*v.cell_w,v.oy+(v.y2+1)*v.cell_h
    local cols=math.min(25,(right-l)//tw)
    local rows=math.min(15,(bottom-t)//th)
    if cols%2==0 then cols=cols-1 end
    if rows%2==0 then rows=rows-1 end
    if cols<3 or rows<3 or v.z~=z.z then return end
    local function bound(q,a,b,n)
        return math.max(a,math.min(q-n//2,b-n+1))
    end
    return {x=(l+(right-l-cols*tw)//2)/e.scale,y=(t+(bottom-t-rows*th)//2)/e.scale,
        sx=tw/e.scale,sy=th/e.scale,cols=cols,rows=rows,step=z.scale,
        left=bound(z.x,v.x1,v.x2,cols),top=bound(z.y,math.max(v.y1,(t-v.oy+v.cell_h-1)//v.cell_h),v.y2,rows)}
end
local function focus(c,v,mask,x,y)
    local dx,dy=x-c.left,y-c.top
    if dx<0 or dy<0 or dx>=c.cols or dy>=c.rows then return end
    local idx=dy*c.cols+dx
    if not c.clips then c.clips={} end
    if c.clips[idx]==nil then
        local ok=true
        local ix=(c.px-v.ox)//v.cell_w+dx*c.step
        local iy=(c.py-v.oy)//v.cell_h+dy*c.step
        local xmax=ix+c.step-1+((c.px-v.ox)%v.cell_w>0 and 1 or 0)
        local ymax=iy+c.step-1+((c.py-v.oy)%v.cell_h>0 and 1 or 0)
        for j=iy,ymax do for i=ix,xmax do
            if mask[(j-v.top)*v.cols+i-v.left] then ok=false;break end
        end end
        c.clips[idx]=ok
    end
    if c.clips[idx] then return c.x+dx*c.sx,c.y+dy*c.sy end
end
local function transform(e,v)
    local c=lens(e,v)
    if c then c.px,c.py=math.floor(c.x*e.scale+.5),math.floor(c.y*e.scale+.5) end
    return c
end
function zoom(e,v,mask,delta,mx,my)
    if not v then e.message='map_blocked';return end
    local old=e.zoom
    if delta==0 or delta<0 and (not old or old.scale==2) then
        e.zoom=nil;e.message='direct';return
    end
    local o,s=e.origin,e.s
    local x,y=o.x+s.u+e.x,o.y+s.v+e.y
    if old then x,y=old.x,old.y end
    if mx and my then
        local n,_,_,wx,wy=point(e,v,mask,mx,my)
        if n then x,y=wx,wy end
    elseif not old and (v.z~=o.z+s.z or not allowed(e,v,mask,x,y)) then
        x,y=(v.x1+v.x2)//2,(v.y1+v.y2)//2
    end
    local factor=delta>0 and math.min(8,(old and old.scale or 1)*2) or old.scale//2
    e.zoom={x=x,y=y,z=v.z,scale=factor}
    if not lens(e,v) then e.zoom=old;e.message='map_blocked';return end
    e.message='zoom'
end
function pan(e,v,dx,dy)
    if not v or not e.zoom then return end
    local z=e.zoom
    z.x=math.max(v.x1,math.min(v.x2,z.x+dx))
    z.y=math.max(v.y1,math.min(v.y2,z.y+dy))
end
local function lensDraw(c,e,v,mask,g)
    if not g then return false end
    local o=e.origin
    local cells={}
    for n,s in ipairs(e.list) do
        local left,top=o.x+s.u,o.y+s.v
        if s.z+o.z==v.z and left<g.left+g.cols and top<g.top+g.rows then
            for y=math.max(top,g.top),math.min(top+s.h,g.top+g.rows)-1 do
                for x=math.max(left,g.left),math.min(left+s.w,g.left+g.cols)-1 do
                    local ch=work.cell(s,x-left,y-top)
                    local at=(y-g.top)*g.cols+(x-g.left)
                    if ch~='.' and (not cells[at] or work.earlier(s,cells[at].s)) then
                        cells[at]={s=s,ch=ch,dx=x-left,dy=y-top}
                    end
                end
            end
        end
    end
    local w,h=g.sx,g.sy
    for j=0,g.rows-1 do for i=0,g.cols-1 do
        local x,y=g.left+i,g.top+j
        local l,t=focus(g,v,mask,x,y)
        if l then
            c:box(l,t,w,h,0x10191e)
            local p=cells[j*g.cols+i]
            if p and allowed(e,v,mask,x,y) then
                if p.ch=='+' then
                    c:box(l,t,w,h,0x795337)
                    c:box(l+w*.45,t+h*.2,w*.1,h*.6,0xffcf72)
                    c:box(l+w*.15,t+h*.45,w*.7,h*.1,0xffcf72)
                else
                    local id=32
                    if p.ch=='#' then
                        local function edge(a,b,bit)
                            local ch=work.cell(p.s,p.dx+a,p.dy+b)
                            return (ch=='+' or ch=='#') and bit or 0
                        end
                        id=edge(0,-1,1)+edge(1,0,2)+edge(0,1,4)+edge(-1,0,8)
                    end
                    local k=p.s.id..':'..p.dx..'x'..p.dy..(id==32 and ':floor' or ':wall')
                    local theme=e.zones[p.s.id] or 'vault'
                    c:feature(l,t,w,h,theme,id)
                    local art
                    if e.previewArt then art=e:previewArt(k) else art=layers.composite(e,k) end
                    if art then c:feature(l,t,w,h,theme,id,art) end
                end
            end
            c:box(l,t,w,1,0x35454d)
            c:box(l,t,1,h,0x35454d)
            if c.mx and c.mx>=l and c.my>=t and c.mx<l+w and c.my<t+h then
                c:rim(l,t,w,h,0x76e2c3,1)
            end
        end
    end end
    return true
end

function point(e,v,mask,mx,my)
    if not v or not mx or not my then return nil,'map_blocked' end
    local x=(mx*e.scale-v.ox)//v.cell_w
    local y=(my*e.scale-v.oy)//v.cell_h
    if e.zoom and e.page=='direct' then
        local g=transform(e,v)
        if not g then return nil,'map_blocked' end
        x,y=g.left+math.floor((mx-g.x)/g.sx),g.top+math.floor((my-g.y)/g.sy)
        if not focus(g,v,mask,x,y) then return nil,'map_blocked' end
    end
    if not allowed(e,v,mask,x,y) then return nil,'map_blocked' end
    local o=e.origin
    local n,u,w=work.find(e.list,x-o.x,y-o.y,v.z-o.z)
    if not n then return nil,'no_room' end
    return n,math.floor(u),math.floor(w),x,y
end
function begin(e,v,mask,mx,my,right)
    local n,x,y=point(e,v,mask,mx,my)
    if not n then e.message=x;return end
    e:finish()
    if e.n~=n then e:select(n) end
    e.x,e.y=x,y
    if e.page=='map' then e.page='paint';e.message='located';return end
    local o,s=e.origin,e.s
    local g=transform(e,v)
    e.gate=function(i,j)
        local a,b=o.x+s.u+i,o.y+s.v+j
        return (not g or focus(g,v,mask,a,b)) and allowed(e,v,mask,a,b)
    end
    e:press('tile',x,y,right)
    if not e.drag then e.gate=nil end
end
function move(e,v,mask,held,mx,my)
    local n,x,y=point(e,v,mask,mx,my)
    if n~=e.n then e:finish();return end
    local o,s=e.origin,e.s
    local g=transform(e,v)
    e.gate=function(i,j)
        local a,b=o.x+s.u+i,o.y+s.v+j
        return (not g or focus(g,v,mask,a,b)) and allowed(e,v,mask,a,b)
    end
    work.move(e,x,y)
    if not held then e:finish() end
end
function draw(c,v,mask)
    if not v then return false end
    local e=c.e
    local o=e.origin
    if e.zoom then return lensDraw(c,e,v,mask,transform(e,v)) end
    local w,h=v.cell_w/e.scale,v.cell_h/e.scale
    -- Cache world coordinates only. HUD exclusions, visibility and zoom
    -- are evaluated against the current frame, even while idle.
    local cached=not e.drag and e.previewArt and e.mapIndex
    if not cached then
        cached={}
        local seen={}
        for _,layer in ipairs(e.layers) do
            for key in pairs(layer.tiles) do
                if not seen[key] then
                    seen[key]=true
                    local id,i,j,face=key:match('^(%d+:%d+):(%d+)x(%d+):(%a+)$')
                    local s=e.byId[id]
                    if s and face~='roof' then
                        local z=o.z+s.z
                        local row=cached[z] or {}
                        cached[z]=row
                        row[#row+1]={o.x+s.u+tonumber(i),o.y+s.v+tonumber(j),key,face=='floor' and 100 or 255}
                    end
                end
            end
        end
        if e.previewArt and not e.drag then e.mapIndex=cached end
    end
    for _,stamp in ipairs(cached[v.z] or {}) do
        local x,y,key=stamp[1],stamp[2],stamp[3]
        if allowed(e,v,mask,x,y) then
            local art
            if e.previewArt then art=e:previewArt(key) else art=layers.composite(e,key) end
            if art then
                local l,t=project(e,v,x,y)
                c:feature(l,t,w,h,'vault',0,art,stamp[4])
            end
        end
    end
    local n,x,y,a,b=point(e,v,mask,c.mx,c.my)
    if n then
        local l,t=project(e,v,a,b)
        c:rim(l,t,w,h,work.cell(e.list[n],x,y)=='+' and 0xff8977 or 0x76e2c3,1/e.scale)
    end
    return true
end
