-- Exercise the editor's room-local tools without any game or display.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local wb=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../workbench.lua','t',wb))()
local function room(id,u,v,w,h,z)
    local rows={('.'):rep(w+3)}
    for i=1,h do
        local row=(i==1 or i==h) and ('#'):rep(w) or '#'..('o'):rep(w-2)..'#'
        rows[i+1]='..'..row..'.'
    end
    return {id=(id-1)..':0',i=id,u=u,v=v,x=2,y=1,w=w,h=h,z=z or 2,rows=rows}
end
local left=room(1,22,10,7,7)
local right=room(2,28,10,7,7)
local high=room(3,22,10,7,7,3)
local list={right,high,left}
left.rows[5]='..+ooooo#.'
assert(wb.cell(left,0,0)=='#' and wb.cell(left,0,3)=='+' and wb.cell(left,5,5)=='o')
assert(wb.cell(left,-1,0)=='.' and wb.cell(left,7,0)=='.' and wb.cell(left,0,7)=='.')
local index,u,v=wb.find(list,28,12,2)
assert(index==3 and u==6 and v==2) -- shared wall belongs to the western room
assert(wb.find(list,28,12,3)==2 and wb.find(list,29,12,2)==1)
assert(not wb.find(list,28,12,4) and not wb.find(list,35,10,2))
local north=room(4,28,4,7,7)
assert(wb.find({left,north},28,10,2)==2)
local inner=room(5,22,10,6,6)
assert(wb.find({left,inner},22,10,2)==2 and wb.find({left,inner},28,10,2)==1)
assert(wb.find({left,room(8,22,10,7,7)},22,10,2)==1)
local A,B='A','B'
local empty=('\0'):rep(384)
local function state(s)
    return {s=s or left,tiles={},shared={},count=0,roof=false,tool='Paint',ink=A,
        stamp=empty,pen='\1\123\230\255'}
end
local function count(e,n)
    local total=0
    for _,p in pairs(e.tiles) do assert(p==A or p==B);total=total+1 end
    assert(total==e.count and total==n,total..' counted '..e.count..' expected '..n)
end
local function stroke(e,x1,y1,x2,y2,erase)
    wb.begin(e,'tile',x1,y1,erase)
    wb.move(e,x2,y2)
    return wb.finish(e)
end
local function command(e,op,x,y)
    e.tool=op
    local rows,err=wb.begin(e,'tile',x,y)
    assert(not e.drag)
    if not rows then return nil,err end
    return wb.apply(e,rows)
end
local e=state()
assert(not wb.lookup(e,0,3))
assert(wb.lookup(e,1,1)=='0:0:1x1:floor' and wb.lookup(e,3,0)=='0:0:3x0:wall')
-- A sparse sequence of mouse samples produces continuous strokes in all
-- octants, and repeated visits do not generate two undo records.
for dx=-2,2 do for dy=-2,2 do
    wb.begin(e,'tile',3,3)
    wb.move(e,3+dx,3+dy)
    wb.move(e,3+dx,3+dy)
    local undo,kind,n=wb.finish(e)
    local size=1+math.max(math.abs(dx),math.abs(dy))
    assert(kind=='painted' and #undo==n and n==size)
    count(e,size)
    assert(e.tiles[wb.lookup(e,3,3)]==A and e.tiles[wb.lookup(e,3+dx,3+dy)]==A)
    local redo=wb.apply(e,undo);count(e,0)
    assert(wb.apply(e,redo));count(e,size)
    assert(wb.apply(e,undo));count(e,0)
end end
wb.begin(e,'tile',0,3)
wb.move(e,3,3);wb.move(e,-1,2);wb.move(e,6,3);wb.move(e,1,3)
local undo,kind,n=wb.finish(e)
assert(#undo==6 and n==6 and kind=='painted' and not e.drag)
count(e,6)
assert(not wb.finish(e))
local same,why=stroke(e,1,3,6,3)
assert(#same==0 and why=='unchanged')
e.ink=B
local recolor=stroke(e,2,3,4,3)
assert(#recolor==3);count(e,6)
local erase=stroke(e,6,3,2,3,true)
count(e,1)
wb.apply(e,erase);count(e,6)
assert(e.tiles['0:0:3x3:floor']==B)
wb.apply(e,recolor);count(e,6)
assert(e.tiles['0:0:3x3:floor']==A)
wb.apply(e,undo);count(e,0)
-- Pixel strokes touch RGBA quads only and can be undone as one action.
wb.begin(e,'dot',0,0)
wb.move(e,7,0);wb.move(e,7,11);wb.move(e,8,11)
undo,kind=wb.finish(e)
assert(kind=='brush' and #undo==1 and #e.stamp==384)
for i=0,95 do
    assert(e.stamp:sub(4*i+1,4*i+4)==((i<8 or i%8==7) and e.pen or '\0\0\0\0'))
end
local initial=e.stamp
wb.begin(e,'dot',7,11,true)
wb.move(e,7,0)
local recover=wb.finish(e)
assert(e.stamp==e.pen:rep(7)..('\0'):rep(356))
wb.apply(e,recover);assert(e.stamp==initial)
wb.apply(e,undo);assert(e.stamp==empty)
-- Four-connected, material-aware fill respects existing painted barriers.
e=state()
stroke(e,3,1,3,5)
count(e,5)
e.ink=B
undo=assert(command(e,'Fill',1,1))
assert(#undo==10 and not e.tiles['0:0:4x2:floor'])
count(e,15)
assert(#assert(command(e,'Fill',1,2))==0)
assert(#assert(command(e,'Fill',3,1))==5)
count(e,15)
assert(#assert(command(e,'Fill',0,0))==23)
count(e,38)
local failed
failed,why=command(e,'Fill',0,3)
assert(not failed and why=='blocked')
e.roof=true
assert(#assert(command(e,'Fill',1,3))==25)
count(e,63)
assert(e.tiles['0:0:1x3:roof']==B and not e.tiles['0:0:0x1:roof'])
assert(not wb.lookup(e,0,3))
-- Reverse selection, cross-room paste, original offsets, clipped cells,
-- protected shared edges, doors and mismatched surface all-or-nothing.
e=state()
failed,why=command(e,'Paste',1,1);assert(not failed and why=='empty_box')
e.tool='Box'
failed,why=stroke(e,5,4,1,1)
assert(not failed and why=='empty_box' and not e.clip)
e.tool='Paint'
stroke(e,1,0,1,0)
e.ink=B
stroke(e,2,1,2,1)
e.tool='Box'
failed,why,n=stroke(e,3,1,1,0)
assert(not failed and why=='copied' and n==2 and e.tool=='Paste')
assert(e.clip.w==3 and e.clip.h==2 and not e.clip.roof)
count(e,2)
e.s=right
undo=assert(command(e,'Paste',3,0))
assert(#undo==2 and e.tiles['1:0:3x0:wall']==A and e.tiles['1:0:4x1:floor']==B)
count(e,4)
assert(#assert(command(e,'Paste',3,0))==0)
wb.apply(e,undo);count(e,2)
for _,bad in ipairs{{5,0},{6,0},{7,3},{1,1},{0,5}} do
    failed,why=command(e,'Paste',bad[1],bad[2])
    assert(not failed and why=='face_mismatch')
    count(e,2)
end
e.shared[3]=true
assert(not wb.lookup(e,3,0))
failed,why=command(e,'Paste',3,0)
assert(not failed and why=='face_mismatch')
failed,why=command(e,'Fill',3,0)
assert(not failed and why=='blocked')
e.shared={}
e.roof=true
failed,why=command(e,'Paste',3,0)
assert(not failed and why=='face_mismatch')
e.roof=false
e.s=left
failed,why=command(e,'Paste',0,3)
assert(not failed and why=='face_mismatch')
assert(#assert(command(e,'Paste',3,0))==2)
count(e,4)
-- Enforce the whole-project 512-cell cap even when a second room fits
-- alone. Fill and paste reject without edits, freehand stops at the cap.
local big=room(1,0,0,34,18) -- 32 x 16 interior cells
e=state(big)
undo=assert(command(e,'Fill',1,1));count(e,512)
e.ink=B
assert(#assert(command(e,'Fill',1,1))==512)
e.s=right
failed,why=command(e,'Fill',1,1)
assert(not failed and why=='too_many_tiles')
e.clip={roof=false,w=1,h=1,{0,0,'o',A}}
failed,why=command(e,'Paste',1,1)
assert(not failed and why=='too_many_tiles')
count(e,512)
e.s=big
e.tool='Erase'
stroke(e,1,1,1,1)
count(e,511)
e.s=right
e.tool='Paint'
undo,why,n=stroke(e,1,1,4,1)
assert(n==1 and why=='too_many_tiles')
count(e,512)
wb.apply(e,undo);count(e,511)
e=state(room(1,0,0,35,18))
failed,why=command(e,'Fill',1,1)
assert(not failed and why=='too_many_tiles')
count(e,0)
print('PASS workbench42 synthetic map hit, shared walls, 25 strokes, pixels, fill, selection, paste, undo and 512-cell cap')
