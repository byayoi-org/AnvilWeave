--@ module=true
-- Cooperative work on immutable values. A budget limits both wall time and
-- the number of checkpoints so even a coarse timer cannot stall the menu.
local root='internal/anvilweave/ascii-v1/'
local layers=reqscript(root..'layers')
local Job={}
Job.__index=Job
local micro
if dfhack and dfhack.getTickCount then
    local ok,m=pcall(reqscript,'anvilweave-ascii')
    if ok and m then micro=m.studioClockUs end
end
local function now()
    local t=micro and micro()
    if t then return t/1000 end
    return dfhack and dfhack.getTickCount and dfhack.getTickCount() or os.clock()*1000
end
local function elapsed(start) return (now()-start)%4294967296 end
-- Separate hysteresis per editor. Sudden pressure reduces work at once.
-- Three uncongested frames are needed to win back each millisecond.
function stepBudget(state,frameMs,lastCostMs,interactive,ceiling)
    local cap=math.max(1,math.min(8,math.floor(ceiling or 6)))
    local n=math.min(cap,state.ms or math.min(4,cap))
    local dt,cost=frameMs or 0,lastCostMs or 0
    if dt>250 then dt=0 end -- resumed focus or debugger break
    if interactive or dt>31 or cost>n+2 then
        n=math.max(1,n//2)
        if interactive then n=math.min(2,n) end
        state.good=0
    elseif dt>23 or cost>n+1.25 then
        n=math.max(1,n-1)
        state.good=0
    elseif dt<=18 or dt<=22 and n<4 then
        -- A 50 Hz host presents every 20 ms even when completely idle.
        -- Let it recover up to 4 ms instead of staying at 1 ms forever.
        state.good=(state.good or 0)+1
        if state.good>=3 then n=math.min(cap,n+1);state.good=0 end
    else state.good=0 end
    state.ms=n
    state.low=math.min(state.low or n,n)
    state.high=math.max(state.high or n,n)
    return n
end
function clockMs() return now() end
function job(fn,phase)
    local j=setmetatable({phase=phase or 'draw',steps=0,elapsed=0,peak=0,index=0,total=0},Job)
    local function checkpoint(p,i,n)
        if j.committed then return end
        if p=='commit' then j.committed=true;return end
        if p then j.phase,j.index,j.total=p,i or 0,n or 0 end
        j.work=j.work+1
        if p=='preview' or j.work>=192 or elapsed(j.start)>=j.ms then coroutine.yield() end
    end
    j.co=coroutine.create(function()return fn(checkpoint)end)
    return j
end
function Job:cancel()
    if not self.co or self.committed then return false end
    if self.file then self.file:close();self.file=nil end
    self.co=nil;self.reason='cancelled';return true
end
function Job:step(ms)
    if not self.co then return true,self.result,self.reason end
    self.start,self.ms,self.work=now(),math.max(1,math.min(16,ms or 6)),0
    self.steps=self.steps+1
    local co=self.co
    local ok,result,why=coroutine.resume(co)
    local dt=elapsed(self.start)
    self.peak,self.elapsed=math.max(self.peak,dt),self.elapsed+dt
    if self.file and (not ok or coroutine.status(co)=='dead') then
        self.file:close()
        self.file=nil
    end
    if not ok then
        self.co=nil;self.reason='job_failed'
        return true,nil,self.reason
    end
    if coroutine.status(co)~='dead' then return false end
    self.co,self.result,self.reason=nil,result,why
    return true,result,why
end

-- Convert a world rectangle to inclusive survey bounds. The native camera
-- already supplies the clipped corners. No camera data enters the project.
local function bounds(origin,v)
    if type(origin)~='table' or type(v)~='table' then return end
    local ox,oy,oz=math.tointeger(origin.x),math.tointeger(origin.y),math.tointeger(origin.z)
    local x,y,z=math.tointeger(v.x1 or v.x),math.tointeger(v.y1 or v.y),math.tointeger(v.z)
    if not (x and y and z and ox and oy and oz) then return end
    local right,bottom=math.tointeger(v.x2),math.tointeger(v.y2)
    if not right and math.tointeger(v.w) then right=x+v.w-1 end
    if not bottom and math.tointeger(v.h) then bottom=y+v.h-1 end
    if not right or not bottom or right<x or bottom<y then return end
    return x-ox,y-oy,right-ox,bottom-oy,z-oz
end

-- Score real floor cells, not the bounding area of a courtyard or a
-- different storey. Equal scores prefer the nearer centre, then scan order.
function visibleRoom(layout,origin,view)
    local l,t,r,b,z=bounds(origin,view)
    if not l or not layout or not layout.buildings then return end
    local best,box,score,distance=nil,nil,0,math.huge
    for i,building in ipairs(layout.buildings) do
        local j=z-building.z+1
        local rows=building.levels[j]
        local x,y=building.x,building.y
        if rows and x<=r and x+building.width>l and y<=b and y+building.height>t then
            local n=0
            local x1,y1=math.max(0,l-x),math.max(0,t-y)
            local x2,y2=math.min(building.width-1,r-x),math.min(#rows-1,b-y)
            for k=y1+1,y2+1 do
                local _,count=rows[k]:sub(x1+1,x2+1):gsub('o','')
                n=n+count
            end
            if n>0 and n>=score then
                -- Keys use the occupied corner of this level, including
                -- walls, so skip any padding before the first occupied row.
                local u,v,right,bottom=building.width,#rows,0,0
                for k,line in ipairs(rows) do
                    local first=line:find('[^.]')
                    if first then
                        u,v=math.min(u,first-1),math.min(v,k-1)
                        right,bottom=math.max(right,#line:gsub('%.+$','')-1),k-1
                    end
                end
                local dx,dy=2*x+u+right-l-r,2*y+v+bottom-t-b
                local d=dx*dx+dy*dy
                if n>score or d<distance then
                    score,distance,best=n,d,(i-1)..':'..(j-1)
                    x1,y1=math.max(u,x1),math.max(v,y1)
                    box={x=x1-u,y=y1-v,w=math.min(right,x2)-x1+1,h=math.min(bottom,y2)-y1+1}
                end
            end
        end
    end
    return best,box
end

-- Cache only the validated pixels for the current document. Empty positions
-- do not need a negative cache entry. Neighbour filters consume local ink,
-- never the finished colour of another cell, so the halo is exactly one.
local function all(e)
    local set={}
    for _,p in ipairs(e.layers) do
        for k in pairs(p.tiles) do set[k]=true end
    end
    return set
end
local function owner(e,t)
    for _,p in ipairs(e.layers) do
        if p.tiles==t or p.mask==t then return p end
    end
end
local function area(set,k,near,preview)
    set[k]=true
    if preview then preview[k]=nil end
    if not near then return end
    local prefix,x,y,suffix=k:match('^(%d+:%d+:)(%d+)x(%d+)(:%a+)$')
    if not prefix then return end
    x,y=tonumber(x),tonumber(y)
    for j=math.max(y-1,0),y+1 do
        for i=math.max(x-1,0),x+1 do
            local id=prefix..i..'x'..j..suffix
            set[id]=true
            if preview then preview[id]=nil end
        end
    end
end
function touch(d,k,p)
    if (p.seam or 0)>0 or (p.transition or 'off')~='off' then
        d.affected=d.affected or {}
        area(d.affected,k,true,d.preview)
    elseif d.preview then d.preview[k]=nil end
end
function prime(e,doc)
    if e.paintJob then e.paintJob:cancel() end
    e.paintJob,e.mapIndex,e.inkCount,e.todo,e.artCache=nil,nil,nil,nil,{}
    for _,row in ipairs(doc.tiles) do e.artCache[row[1]]=row[2] end
    e.complete=true
end
-- Only reorder work that has not started. A multilevel composite may
-- yield halfway through a cell, and must finish that same cell on resume.
local function prioritize(e,j)
    local room=e.s
    local direct=e.page=='map' or e.page=='direct'
    local roof=not direct and e.roof==true
    local l,t,r,b,z
    if direct then
        l,t,r,b,z=bounds(e.origin,e.priorityView)
    elseif e.page=='effects' and room and room.w and room.h then
        l=math.max(0,math.min(room.w-6,e.x-3))
        t=math.max(0,math.min(room.h-4,e.y-2))
        r,b=l+5,t+3
    elseif e.board then
        local board=e.board
        l,t=board.left,board.top
        r,b=l+board.w//board.sx-1,t+board.h//board.sy-1
    end
    local zoom=z and e.zoom
    local zx,zy
    if zoom and zoom.z==e.priorityView.z then zx,zy=zoom.x-e.origin.x,zoom.y-e.origin.y end
    if j.sorted and j.room==room and j.roof==roof and j.left==l and j.top==t
        and j.right==r and j.bottom==b and j.z==z and j.zx==zx and j.zy==zy then return end
    j.sorted,j.room,j.roof,j.left,j.top,j.right,j.bottom,j.z,j.zx,j.zy=true,room,roof,l,t,r,b,z,zx,zy
    local rank={}
    for _,k in ipairs(j.order) do
        local id,x,y,face=k:match('^(%d+:%d+):(%d+)x(%d+):(%a+)$')
        local here=room and id==room.id
        local sameFace=(face=='roof')==roof
        local score=here and (sameFace and 2 or 1) or 0
        if l and sameFace then
            local s=z and e.byId and e.byId[id] or here and room
            if s and (not z or s.z==z) then
                x,y=tonumber(x),tonumber(y)
                if z then x,y=x+s.u,y+s.v end
                if x>=l and x<=r and y>=t and y<=b then
                    score=here and 4 or 3
                    if zx then score=5+1/(1+math.abs(zx-x)+math.abs(zy-y)) end
                end
            end
        end
        rank[k]=score
    end
    -- Pop from the end without shifting the remaining queue.
    table.sort(j.order,function(a,b)
        if rank[a]~=rank[b] then return rank[a]<rank[b] end
        return a>b
    end)
end
function refresh(e,rows)
    local cache=e.artCache or {}
    local todo=e.todo or {}
    local full=not rows or not e.artCache
    if rows and not full then
        for i,row in ipairs(rows) do
            if i>(e.capacity==4096 and 4096 or e.capacity==2048 and 2048 or 512) then full=true;break end
            local t,k=row[1],row[2]
            local p=owner(e,t)
            if p then
                area(todo,k,(p.seam or 0)>0 or (p.transition or 'off')~='off')
            elseif t~=e.zones and not (t==e and k~='layers') then
                full=true;break
            end
        end
    end
    if not full then
        local n=0
        for _ in pairs(todo) do
            n=n+1
            if n>(e.capacity==4096 and 4096 or e.capacity==2048 and 2048 or 512) then full=true;break end
        end
    end
    if full then
        todo=all(e)
        for k in pairs(cache) do if not todo[k] then cache[k]=nil end end
    end
    if not next(todo) then
        if full then
            if e.paintJob then e.paintJob:cancel() end
            e.paintJob,e.todo,e.artCache,e.complete=nil,nil,cache,true
        end
        return
    end
    if e.paintJob then e.paintJob:cancel() end
    local keys={}
    for k in pairs(todo) do keys[#keys+1]=k end
    local total=#keys
    e.todo,e.artCache,e.complete=todo,cache,false
    local j=job(function(check)
        for i=1,total do
            local k=table.remove(keys)
            cache[k]=layers.composite(e,k,check)
            todo[k]=nil
            check('draw',i,total)
        end
        return true
    end)
    j.total,j.order=total,keys
    prioritize(e,j)
    e.paintJob=j
end
function advance(e,budget)
    local j=e.paintJob
    if not j or e.drag then return end
    prioritize(e,j)
    local done,ok=j:step(budget)
    if done then
        e.lastPaint={steps=j.steps,ms=j.elapsed,peak=j.peak,tiles=j.total}
        e.paintJob,e.todo=nil,nil
        if ok then e.complete=true
        else e.complete,e.artCache=nil,nil;e.message='job_failed' end
    end
end
-- During a drag the core edits in place. Never resume a partially read
-- composite on mutated layers, including gestures aborted for capacity.
function discard(e)
    if e.paintJob then e.paintJob:cancel() end
    e.paintJob,e.todo,e.complete,e.artCache,e.mapIndex,e.inkCount=nil,nil,nil,nil,nil,nil
end

