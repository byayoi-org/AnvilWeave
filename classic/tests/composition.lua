-- Offline Lua 5.3. The reference allocates ordinary rows and defers all claims
-- until admission; the implementation works directly on 12-byte packets.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local m=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../composition.lua','t',m))()
local function invalid(opts)
    local value,err=m.policy(opts)
    assert(value==nil and err=='argument')
end
invalid(nil)
for _,opts in ipairs{false,42,'tiles',{group=''},{group='bad key'},{group='x/y'},
    {group=string.rep('a',65)},{group='a\0b'},{group='非ASCII'},{group=10},
    {priority=0},{group='a',priority=false},{group='a',priority='1'},
    {group='a',priority=0/0},{group='a',priority=math.huge},{group='a',priority=0.5},
    {group='a',priority=-32769},{group='a',priority=32768},{unknown=true},
    setmetatable({},{__index={group='a'}})} do invalid(opts) end
assert(next(m.policy({}))==nil)
local opts={group='a-Z.9_',priority=-32768}
local original=m.policy(opts)
opts.priority=0
assert(original.priority==-32768)
assert(m.policy{group=string.rep('x',64),priority=32767}.priority==32767)
local function group(name,p) return assert(m.policy{group=name,priority=p}) end
local function pack(x,y,i)
    return string.pack('<I2I2I2I2I2BB',x,y,8,12,i or 0,1,255)
end
local function entry(id,p,layers)
    local n=0
    for _,data in pairs(layers) do n=n+#data//12 end
    return {id=id,policy=p,layers=layers,n=n}
end
local function single(id,p,data) return entry(id,p,{[0]=data}) end
local function eq(a,b)
    for k,v in pairs(a) do assert(b[k]==v,k) end
    for k,v in pairs(b) do assert(a[k]==v,k) end
end
local function diag(r,g,w,l,c)
    eq(r,{group=g,winner=w,loser=l,count=c})
end
local p=group('ground')
assert(p.priority==0)
local a,b,c,d,e=pack(0,0,1),pack(1,0,2),pack(0,1,3),pack(65535,65535,4),pack(1,1,5)
local alpha,beta={[-3]=a..b..a,[0]=c..d,[123]=b},{[17]=a..e..a..b..c..c..e}
local second=group('ground',0)
local function run(limit)
    return m.resolve({entry('beta',second,beta),single('legacy',nil,a),
        single('other',group('other'),a),entry('alpha',p,alpha)},limit or 10)
end
for i=1,3 do
    local entries,diagnostics=run()
    assert(#entries==4 and entries[1].id=='beta' and entries[4].id=='alpha')
    assert(entries[1].n==2 and entries[1].suppressed==5)
    eq(entries[1].layers,{[17]=e..e})
    assert(entries[2].n==1 and entries[3].n==1 and entries[4].n==6)
    assert(entries[4].suppressed==0 and entries[4].layers==alpha)
    assert(#diagnostics==1)
    diag(diagnostics[1],'ground','alpha','beta',5)
    -- Retained source tables and independently returned snapshots stay intact.
    assert(beta[17]==a..e..a..b..c..c..e)
    entries[1].layers[17]='corrupt'
    diagnostics[1].count=999
end

-- Keep every input table stable on a cache hit. New descriptors, same layers.
local function stable(limit)
    return m.resolve({entry('beta',second,beta),entry('alpha',p,alpha)},limit or 10)
end
for i=1,3 do
    local entries,diagnostics=stable()
    eq(entries[1].layers,{[17]=e..e})
    diag(diagnostics[1],'ground','alpha','beta',5)
    entries[1].layers[17]='corrupt'
    diagnostics[1].loser='corrupt'
end
assert(stable(6)[1].error=='capacity')
assert(stable()[1].error==nil)
second.priority=1
assert(stable()[1].n==7 and stable()[2].n==1)
second.priority=0
assert(stable()[1].n==2)
alpha[0]=e..d
assert(stable()[1].layers[17]==c..c)
alpha[0]=c..d
assert(stable()[1].layers[17]==e..e)
m.clear()
local solo=assert(m.resolve({entry('beta',second,beta)},10))
assert(solo[1].n==7 and solo[1].suppressed==0 and solo[1].layers==beta)

-- Moving a peer around must not change a tie or reverse paint order.
local ordered,report=m.resolve({entry('alpha',p,alpha),entry('beta',second,beta)},10)
assert(ordered[1].id=='alpha' and ordered[2].layers[17]==e..e)
diag(report[1],'ground','alpha','beta',5)
local raw,empty=m.resolve({single('a',nil,a..b),single('b',{},a..b),single('c',nil,a)},3)
assert(#empty==0 and raw[1].n==2 and raw[2].error=='capacity' and raw[3].n==1)

-- Rejected entries do not pin any cell, including tentative claims made
-- while filtering against a higher-ranked owner. Duplicates count per row.
local cap,details=m.resolve({
    single('low',p,b..c),single('mid',group('ground',2),a..b..c..c),
    single('high',group('ground',3),a),single('too_big',group('ground',4),a..b..c..d),
},3)
assert(cap[1].n==2 and cap[2].error=='capacity' and cap[2].n==0)
assert(cap[3].n==1 and cap[4].error=='capacity' and cap[4].n==0)
assert(#details==1 and cap[2].suppressed==1)
diag(details[1],'ground','high','mid',1)
local mixed=m.resolve({single('low',p,a..b),single('legacy',nil,d),
    single('high',group('ground',1),a)},2)
assert(mixed[1].error=='capacity' and mixed[2].n==1 and mixed[3].n==1)

-- Report cap never truncates conflict decisions or counters.
local many={}
for i=1,80 do many[i]=single(('pack%02d'):format(i),p,a..a) end
local result,reports=m.resolve(many,2)
assert(#reports==64 and result[1].n==2)
for i=2,80 do assert(result[i].n==0 and not result[i].error and result[i].suppressed==2) end
for i=1,64 do diag(reports[i],'ground','pack01',('pack%02d'):format(i+1),2) end

-- Independent model. Pick the next admissible rank for each original slot.
local function reference(data,limit)
    local processed,owners,expected={},{},{}
    local reports={}
    for _,e in ipairs(data) do
        local k=e.policy and e.policy.group
        local choice=e
        if k and e.n>0 then
            choice=nil
            for _,other in ipairs(data) do
                if other.n>0 and not processed[other] and other.policy and other.policy.group==k then
                    local a=other.policy.priority
                    local b=choice and choice.policy.priority
                    if not choice or a>b or (a==b and other.id<choice.id) then choice=other end
                end
            end
        end
        processed[choice]=true
        if k and not owners[k] then owners[k]={} end
        local owner=k and owners[k] or {}
        local cells,target={},{layers={},n=0,suppressed=0}
        expected[choice.id]=target
        for layer,bytes in pairs(choice.layers) do
            for i=1,#bytes,12 do
                local x,y=string.unpack('<I2I2',bytes,i)
                local pos=x..','..y
                if owner[pos] then
                    local pair=k..':'..owner[pos]..':'..choice.id
                    reports[pair]=(reports[pair] or 0)+1
                    target.suppressed=target.suppressed+1
                else
                    cells[pos]=true
                    target.n=target.n+1
                    target.layers[layer]=(target.layers[layer] or '')..bytes:sub(i,i+11)
                end
            end
        end
        if target.n<=limit then
            limit=limit-target.n
            for pos in pairs(cells) do owner[pos]=choice.id end
        else
            target.error,target.layers,target.n='capacity',{},0
        end
    end
    return expected,reports
end
local seed=504
local function random(n)
    seed=(1664525*seed+1013904223)&0xffffffff
    return (seed>>8)%n
end
for frame=1,512 do
    local data,refs={},{}
    for k=1,2+random(8) do
        local g=random(4)
        local policy=g>0 and group('g'..g,random(5)-2) or nil
        local layers={}
        for _=1,random(34) do
            local layer=random(5)-2
            layers[layer]=(layers[layer] or '')..pack(random(4),random(3),random(65536))
        end
        data[k]=entry(('p%02d'):format(20-k),policy,layers)
        refs[k]=layers
    end
    local limit=random(100)
    local expected,conflicts=reference(data,limit)
    for repeat_id=1,2 do
        local input={}
        for i,o in ipairs(data) do input[i]=entry(o.id,o.policy,refs[i]) end
        local actual,diagnostics=m.resolve(input,limit)
        local seen={}
        for _,row in ipairs(diagnostics) do seen[row.group..':'..row.winner..':'..row.loser]=row.count end
        eq(seen,conflicts)
        for i,record in ipairs(actual) do
            local want=expected[record.id]
            assert(record.id==data[i].id and record.n==want.n and record.error==want.error)
            assert(record.suppressed==want.suppressed)
            eq(record.layers,want.layers)
        end
    end
end

-- Maximum packet pressure, with stable source layers and frame-local output.
local large={}
for i=1,32768 do large[i]=pack(i%256,i//256,i) end
local sourceA,sourceB={[0]=table.concat(large)},{[1]=table.concat(large)}
for i=1,256 do
    local entries,r=m.resolve({entry('B',p,sourceB),entry('A',p,sourceA)},32768)
    assert(entries[1].suppressed==32768 and entries[2].n==32768)
    diag(r[1],'ground','A','B',32768)
end
-- Disjoint alternating rows of aligned cells also cover the unsigned end
-- of the coordinate range. A lossy key mix would suppress genuine tiles.
local even,odd={},{}
for i=0,16383 do
    local x,y=(i%128)*8,65535-(i//128)*24
    even[i+1]=pack(x,y,i)
    odd[i+1]=pack(x,y-12,i)
end
local rows,conflicts=m.resolve({single('A',p,table.concat(even)),single('B',p,table.concat(odd))},32768)
assert(#conflicts==0 and rows[1].n==16384 and rows[2].n==16384)
print('PASS composition: 512 differential scenes x 2, 256 full-size pairs, cache invalidation, slot rollback and report bounds')
