-- Real integration probe. Run only on two paused, disposable and separately
-- seeded local QA worlds. No file or ledger transport between installations.
local guard,phase,side,scenario,id,body,wire=...
local function normalize(path) return path:gsub('\\','/'):gsub('/+$','') end
local root=normalize(dfhack.getDFPath())
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root:lower():match('^d:/appdataaa/temp/aw%-x147%-[a-f0-9]+%-r[12]%-[ab]$'))
assert(root==normalize(dfhack.filesystem.getBaseDir()) and df.global.init.media.flag.SOUND_OFF)
assert((side=='A' or side=='B') and normalize(dfhack.getSavePath())==root..'/save/QA_'..side)
local h=reqscript('internal/anvilweave/host-delivery')
assert(assert(h.identity()).site==(side=='A' and 1538 or 1598))
local aw=reqscript('anvilweave')
assert(aw.VERSION=='1.47.0' and aw.API==1 and aw.CARGO_API==1 and aw.REMOTE_API==1)
local pkg=reqscript('relay-cargo')
local m=aw.mod('relay_cargo')
local function must(value,reason,_,d)
    if not value then error(('%s %s line %s index %s'):format(reason,d and d.stage,d and d.line,d and d.index)) end
    return value
end
local cap=must(m:cargoCapabilities())
assert(cap.trusted and cap.mode=='test' and cap.writable and cap.endpoint==side,cap.reason)
local origin=scenario=='return' and 'B' or 'A'
local count=scenario=='eight' and 8 or scenario=='mixed' and 5 or 3
local function tiles()
    local found={}
    for _,u in ipairs(dfhack.units.getCitizens(true)) do
        for r=0,12 do
            for dy=-r,r do for dx=-r,r do
                if math.max(math.abs(dx),math.abs(dy))==r then
                    local t={x=u.pos.x+dx,y=u.pos.y+dy,z=u.pos.z}
                    if h.destination(t) then
                        found[#found+1]=t
                        if #found==count then return found end
                    end
                end
            end end
        end
        found={}
    end
    error('No safe receiving area')
end
local function plan()
    if scenario=='mixed' then return must(pkg.plan(m)) end
    if scenario=='three' then return must(m:planCargo({{type='BAR',material='INORGANIC:IRON',objects=3}})) end
    assert(scenario=='out' or scenario=='return' or scenario=='eight')
    local lines={{type='WOOD',material='PLANT:OAK:WOOD',objects=1},
                 {type='BOULDER',material='INORGANIC:GRANITE',objects=1},
                 {type='ROUGH',material='INORGANIC:RUBY',objects=1}}
    if scenario=='eight' then
        lines[4]={type='BAR',material='INORGANIC:IRON',objects=3}
        lines[5]={type='BAR',material='INORGANIC:COPPER',objects=2}
    end
    return must(m:planCargo(lines))
end
local inv,timing
local function stock(after,held)
    local t=dfhack.getTickCount()
    local s=must(m:cargoStock())
    timing=dfhack.getTickCount()-t
    local amount={}
    for i,line in ipairs(s.lines) do amount[i]=line.total end
    inv=table.concat(amount,',')
    local expected
    if scenario=='eight' and after then expected=side=='A' and '2,4,0,0,0' or '2,6,1,1,1'
    elseif scenario=='eight' or scenario=='three' and after then expected=side=='A' and '4,7,1,1,1' or '0,3,0,0,0'
    elseif (scenario=='mixed' or scenario=='three') and not after then expected=side=='A' and '4,10,1,1,1' or '0,0,0,0,0'
    elseif (scenario=='out' and after) or (scenario=='return' and not after) then expected=side=='A' and '2,7,0,0,0' or '2,3,1,1,1'
    else expected=side=='A' and '2,7,1,1,1' or '2,3,0,0,0' end
    assert(inv==expected,inv..' vs '..expected)
    assert(s.total-s.available==(held and count or 0),s.total..'/'..s.available)
end
local output,extra
if phase=='plan' then
    assert(side==origin and cap.send and cap.online,cap.reason)
    stock(false)
    local p=plan()
    assert(p.ok and #p.selection==count)
    output=cap.session..' '..p.manifest.body
elseif phase=='preflight' then
    assert(side~=origin and cap.receive,cap.reason)
    stock(false)
    local p=plan()
    assert(not p.ok and p.manifest.body==body)
    assert(not m:checkRemote(wire))
    output=must(pkg.preflight(m,wire,body,tiles()))
elseif phase=='dispatch' then
    assert(side==origin)
    stock(false)
    local p=plan()
    assert(p.manifest.body==body)
    local result=must(pkg.reserve(m,wire,p))
    assert(result.state=='reserved' and result.remaining==count)
    stock(false,true)
    local r=must(pkg.send_confirmed(m,id))
    assert(r.state=='debited' and r.processed==count and r.unknown==0)
    assert(must(m:dispatchRemote(id)).state=='debited' and not m:remoteRequest(id,'debit'))
    assert(select(2,m:verifyRemote(id))=='save_required')
    stock(true)
elseif phase=='debit' or phase=='receipt' then
    assert((side==origin)==(phase=='debit'))
    output=must(pkg.evidence_after_reload(m,id))
    assert(must(m:remoteStatus(id)).processed==count)
    stock(true)
elseif phase=='approve' then
    assert(side~=origin)
    stock(false)
    local positions=tiles()
    assert(must(m:checkRemoteCargo(wire,body,positions)).id==id)
    assert(not m:importRemote(wire))
    for _=1,2 do assert(must(pkg.import(m,wire,body)).state=='granted') end
    local claim,handle=pkg.approve_confirmed(m,id,positions)
    output=assert(claim,handle)
    pkg.qa_handle=handle
elseif phase=='receive' then
    assert(side~=origin)
    local r=must(pkg.receive(m,pkg.qa_handle,wire))
    assert(r.state=='credited' and r.processed==count and r.remaining==0)
    assert(not pkg.receive(m,pkg.qa_handle,wire))
    assert(not m:remoteRequest(id,'receipt') and select(2,m:verifyRemote(id))=='save_required')
    stock(true)
elseif phase=='confirm' then
    assert(side==origin)
    for _=1,2 do assert(must(pkg.import(m,wire,body)).state=='confirmed') end
    stock(true)
elseif phase=='restart' then
    local r=must(m:remoteStatus(id))
    assert(r.state==(side==origin and 'confirmed' or 'complete') and r.manifest.body==body,r.state)
    assert(r.processed==count and r.remaining==0 and r.unknown==0)
    if side==origin then assert(must(m:dispatchRemote(id)).state=='confirmed')
    else assert(not m:approveRemote(id,tiles()) and not m:receiveRemote({},wire)) end
    stock(true)
elseif phase=='rollback' or phase=='notified' or phase=='peer' then
    if phase=='peer' then assert(must(pkg.import(m,wire,body)).state=='frozen') end
    local r=must(m:remoteStatus(id))
    assert(r.state=='frozen' and r.processed==count and r.mismatch==(phase=='peer' and 0 or count),r.state)
    if phase=='notified' then assert(not r.notice) end
    local diff={}
    for i,line in ipairs(r.lines) do
        assert(line.mismatch==(phase=='peer' and 0 or line.objects))
        diff[i]=line.mismatch
    end
    assert(not m:dispatchRemote(id) and not m:approveRemote(id,tiles()))
    assert(not must(m:cargoCapabilities()).send)
    extra=(' mismatch=%s notice=%s per_line=%s'):format(r.mismatch,r.notice,table.concat(diff,','))
    stock(phase=='peer')
elseif phase=='query' then
    output=must(m:remoteRequest(id,'query'))
    stock(true)
else error('Unexpected step') end
print(('PASS cargo %s %s %s copper,iron,granite,ruby,oak=%s stock_ms=%d%s'):format(scenario,side,phase,inv,timing,extra or ''))
if output then print('OUTPUT '..output) end
