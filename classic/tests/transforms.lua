-- Format 10 grammar and downgrade boundary. Runs under unmodified Lua 5.3.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local m=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../manifest.lua','t',m))()
local n,invalid=0,0
local function test(rule,err,fmt)
    local a,b,c=m.parse('format='..(fmt or '10')..'\n'..rule,'rig_test')
    if err then
        assert(not a and b==err and type(c)=='string',rule..': '..tostring(b)..' '..tostring(c))
        invalid=invalid+1
    else
        assert(a,rule..': '..tostring(b)..' '..tostring(c))
        n=n+1
        return a
    end
end
local r=test([[blend=12
creature[part:body,pivot:0x16]=0:4:0:0,1:4:16:-16:180:25,2:1200:-16:16:-180:200
creature[part:weapon,parent:body,trail:4]=3
creature[part:feet,contact:ground]=4]])
assert(r.blend==12 and r.transforms==2 and r.pivots==1 and r.contacts==1 and r.trails==1)
assert(test('creature=2:1:0:0',nil,9).transforms==0)
for _,k in ipairs{'floor','ramp','stairs','ground','dry','shallow'} do
    test('creature[part:hindlegs,contact:'..k..']=0')
end
for _,k in ipairs{'creature[pivot:0x0]=0','creature[part:weapon,trail:1]=0',
    'creature[part:forelegs,contact:dry]=0','blend=0\ncreature=0','creature=0:3:0:0:0:100'} do
    test(k)
    test(k,'format_required',9)
end
for _,k in ipairs{'pivot:17x0','pivot:0x17','pivot:-1x0','pivot:8','trail:2','part:weapon,trail:0',
    'part:weapon,trail:5','part:weapon,trail:1,action:walk','part:feet,contact:water',
    'part:face,contact:dry','part:feet,pose:fly,contact:floor'} do
    test('creature['..k..']=1','invalid_condition')
end
for _,pair in ipairs{'181:100','-181:100','0:24','0:201','0:-1','0','0:0:0','4.5:100'} do
    test('creature=1:2:0:0:'..pair,'invalid_sequence')
end
for _,b in ipairs{'-1','13','0.1'} do test('blend='..b..'\ncreature=0','range') end
print(('PASS format 10 grammar: %d accepted, %d rejected'):format(n,invalid))
