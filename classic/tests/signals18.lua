-- Stock Lua only. Independent consumers, limits, reset and time discontinuities.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local s=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../signals.lua','t',s))()
local a=s.source{ARC=true}
local b=s.source{ARC=true,FROST=true}
local v={x1=1,y1=1,x2=32,y2=16,z=2}
local id=s.push('one','ARC',3,4,2,0)
local c=s.source{ARC=true}
assert(s.push('one','ARC',3,4,2,0)==id)
assert(s.push('two','ARC',3,4,2,0)~=id)
s.push('one','FROST',3,4,2,0)
s.push('one','ARC',0,4,2,0)
s.push('one','ARC',3,4,1,0)
local r=a(v,0)
assert(#r==2 and r[1].id==id and r[1].age==0)
r[1].x=0
assert(a(v,0)[1].x==3 and #b(v,0)==3 and #c(v,0)==1)
assert(a(v,15)[1].age==15 and #a(v,16)==0)
assert(s.push('one','ARC',3,4,2,20) and #a(v,20)==1 and #a(v,19)==0)
assert(#b(v,21)==0)
for i=1,8 do
    for x=1,32 do assert(s.push(i,'ARC',x,1,2,21)) end
    assert(s.push(i,'ARC',32,1,2,21))
    local ok,why=s.push(i,'ARC',32,2,2,21)
    assert(not ok and why=='effect_limit')
end
assert(#a(v,21)==256 and not s.push(9,'ARC',1,1,2,21))
assert(s.push(9,'ARC',1,1,2,37) and #b(v,37)==1)
s.clear()
assert(#a(v,37)==0 and #c(v,37)==0)
print('PASS 0.18 cue ownership, idempotence, view filter, activation boundary, TTL, limits and rollback')
