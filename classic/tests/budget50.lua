-- Adaptive budget and actual studio previews. Optional argument is a
-- verified eight-layer, 512-position mixed floor/roof project.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={['anvilweave-ascii']={},follow={},collection={},shelf={},pigment={},onsite={}}
local Editor={ATTRS=function()end}
local function module(path)
    local name=path:match('[^/]+$')
    if not modules[name] then
        local m=setmetatable({reqscript=module,defclass=function()return Editor end,
            require=function(n) assert(n=='gui' or n=='json'); return {} end},{__index=_G})
        modules[name]=m
        assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    end
    return modules[name]
end
local canvas=module('canvas')
local h={}
for i=1,9 do canvas.stepBudget(h,16,1,false,6) end
assert(h.ms==6)
assert(canvas.stepBudget(h,35,0,false,6)==3)
assert(canvas.stepBudget(h,16,6,false,6)==1)
for i=1,2 do assert(canvas.stepBudget(h,15,0,false,6)==1) end
assert(canvas.stepBudget(h,15,0,false,6)==2)
for i=1,18 do canvas.stepBudget(h,17,1,false,8) end
assert(h.ms==8)
assert(canvas.stepBudget(h,1000,0,false,8)==8)
assert(canvas.stepBudget(h,15,0,true,8)<=2)
for n=1,36000 do
    local busy=n%50<=5
    local limit=n%7==0 and 8 or 6
    local ms=canvas.stepBudget(h,n%127==0 and 52 or 15,n%41==0 and 12 or 0,busy,limit)
    assert(math.tointeger(ms) and ms>=1 and ms<=(busy and 2 or limit))
end
assert(h.high==8 and h.low==1)
print('PASS adaptive budget, 36000 intervals, recovery, pointer cap, overrun and focus gap')
local slow={ms=1}
for i=1,30 do canvas.stepBudget(slow,20,slow.ms,false,6) end
assert(slow.ms==4 and canvas.stepBudget(slow,35,5,false,6)==2)
print('PASS 50 Hz recovers after a slow frame without overrunning the interactive budget')
if not arg[1] then return end
local fp=assert(io.open(arg[1],'rb'));local bytes=fp:read('*a');fp:close()
local layout=assert(module('stream').decode(bytes)).layout
modules.ward={tag_source=function()return 1 end,pin=function()return layout.anchor.site end}
module('studio')
local e=setmetatable({sliced=true,path=arg[1],page='paint'},{__index=Editor})
local j=canvas.job(function(check)e:loadProject(layout,check);return true end,'open')
local seen={plan=0,roof=0}
local count=0
local all={}
while true do
    local done,ok,why=j:step(3)
    if done then assert(ok,why);break end
    if j.phase=='preview' then
        local p=e.openPreview
        assert(p and #p.cells>=4 and #p.cells<=180 and not e.doc)
        if p.room==11 then
            local kind=p.roof and 'roof' or 'plan'
            seen[kind]=math.max(seen[kind],#p.cells)
            for _,cell in ipairs(p.cells) do
                local x,y=cell[1],cell[2]
                assert(x>=0 and x<30 and y>=0 and y<6)
                local key=p.id..' '..x..' '..y
                if all[key] then assert(all[key]==cell[3]) end
                all[key]=cell[3]
            end
        end
        count=count+1
    end
    assert(j.steps<5000)
end
assert(not e.openPreview and e.complete and e:usedSpace()==512)
assert(count==e.detail.previews and seen.plan>=140 and seen.roof>=140)
assert(module('layers').deferredCount(e.layers)==7)
print('PASS interleaved floor/roof preview, no editable draft before validation',count,seen.plan,seen.roof)
