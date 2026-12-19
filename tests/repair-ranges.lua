-- Compare symbolic interval operations with the public declaration matcher.
local function module(name)
    local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
    local root='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
    assert(loadfile(root..name..'.lua','t',env))()
    return env
end
local versions=module('versions')
local intersect=module('repair-ranges').intersect
local function check(required,excluded,...)
    local expected={...}
    for _,ranges in ipairs{required,excluded} do
        for _,s in ipairs(ranges) do versions.check_range(s) end
    end
    local got=intersect(required,excluded)
    assert(#got==#expected,table.concat(got,' | ')..' expected '..table.concat(expected,' | '))
    for i,s in ipairs(got) do
        assert(s==expected[i],s..' expected '..expected[i])
        versions.check_range(s)
    end
end

check({},{},'*')
check({'  *  ','>=0.0.0'},{'<0.0.0'},'*')
check({},{'*'})
check({'<0.0.0'},{})
check({'<=0.0.0'},{},'=0.0.0')
check({},{'=0.0.0'},'>=0.0.1')
check({'^0.0.0','~0.0.0'},{},'=0.0.0')
check({'^0.0.9'},{},'=0.0.9')
check({'^0.9.9'},{},'>=0.9.9 <0.10.0')
check({'~0.0.8'},{},'>=0.0.8 <0.1.0')
check({'^9.8.0','~9.9.4','>9.8.300'},{},'>=9.9.4 <9.10.0')
check({'^1.2.3','>=2.0.0'},{})
check({'1.4.0','>=1.0.0','<=1.4.0'},{'<1.4.0'},'=1.4.0')
check({'1.2.3','1.2.4'},{})
check({'>1.0.0 <1.0.1'},{})
check({'>1.0.0','<=1.0.1'},{},'=1.0.1')
check({'>0.9.9\t<1.0.0'},{},'>=0.9.10 <1.0.0')
check({'<=9.9.99'},{},'<9.9.100')
check({},{'>1.0.0 <=1.0.0','1.0.0'},'<1.0.0','>=1.0.1')
check({'^1.0.0'},{'<1.0.0','>=2.0.0','<=1.0.3','1.0.5','>1.0.7'},
    '=1.0.4','>=1.0.6 <1.0.8')
check({'^1.0.0'},{'>=1.5.0','<1.5.0'})
check({},{'>=3.0.0','<2.0.0','~2.0.0','~2.0.0','>2.5.0 <2.8.0','>=2.5.0 <2.7.0'},
    '>=2.1.0 <2.5.0','>=2.8.0 <3.0.0')

local nines=string.rep('9',1024)
local next_power='1'..string.rep('0',1024)
check({'^'..nines..'.2.0'},{},'>='..nines..'.2.0 <'..next_power..'.0.0')
check({'~1.'..nines..'.0'},{},'>=1.'..nines..'.0 <1.'..next_power..'.0')
check({'>1.2.'..nines},{},'>=1.2.'..next_power)
check({'<=1.2.'..nines},{'<1.2.'..nines},'=1.2.'..nines)
check({'>=9007199254740992.0.0','>=9007199254740993.0.0'},{},'>=9007199254740993.0.0')

-- Exercise all pairs as requirements, exclusions and mixed constraints.
-- The membership oracle is independent of the boundary and sorting code.
local ranges={'*','0.0.0','^0.0.1','^0.1.2','~0.1.1','>0.1.1','<0.2.1','>=0.2.0',
    '=1.0.1','^1.0.0','~1.1.1','<=1.1.2','>=0.1.1 <1.1.0','<0.0.1 >0.0.0','>=2.0.1'}
local samples={}
for a=0,2 do
    for b=0,2 do
        for c=0,3 do samples[#samples+1]=table.concat({a,b,c},'.') end
    end
end
local function verify(required,excluded)
    local result=intersect(required,excluded)
    local previous=0
    for _,v in ipairs(samples) do
        local expected=true
        for _,s in ipairs(required) do if not versions.matches(v,s) then expected=false end end
        for _,s in ipairs(excluded) do if versions.matches(v,s) then expected=false end end
        local found=false
        for i,s in ipairs(result) do
            if versions.matches(v,s) then
                assert(not found and i>=previous,'overlapping or out-of-order ranges')
                previous,found=i,true
            end
        end
        assert(found==expected,'wrong membership for '..v..' in '..table.concat(result,' | '))
    end
end
for _,a in ipairs(ranges) do
    for _,b in ipairs(ranges) do
        verify({a,b},{})
        verify({},{a,b})
        verify({a},{b})
    end
end
print('PASS exact stable-version intersections, conflict subtraction and matcher parity')
