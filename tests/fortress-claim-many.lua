-- Portable QA only. Never claim a real renderer's resource in this test.
local guard=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(aw.CLAIM_MANY_API==1 and not manager.view)
local a,b,c=aw.mod('aw_group_first'),aw.mod('aw_group_old'),aw.mod('aw_group_gate')
local x,y='aw_test.pose','aw_test.layer'
local pair={x,y}
local before=aw.claims()
assert(not a:holder(x) and not a:holder(y))
local function test()
    local lost=0
    local veto=true
    assert(b:claim(x,10,function()
        if veto then return false,'still busy' end
    end))
    local ok,owner,why=a:claimMany(pair,20)
    assert(not ok and owner==b.id and why:find('still busy',1,true) and not a:holder(y))
    assert(not a:releaseMany(pair))
    veto=false
    assert(c:claim(y,30))
    local held,id,err,block=a:claimMany(pair,20,function(keys,successors,reason)
        assert(a:ownsMany(keys) and successors[x]==b.id and successors[y]==c.id)
        assert(reason=='preempted')
        lost=lost+1
    end)
    assert(not held and id==c.id and not err and block==y)
    assert(b:owns(x) and c:owns(y) and not a:ownsMany(pair))
    local r=aw.diagnostics(a.id)
    assert(#r.claims==2 and r.claims[1].waiters[1].blocked_by==c.id)
    local v=aw.show('diagnostics',a.id)
    v:onInput{STANDARDSCROLL_DOWN=true}
    local detail=v.subviews.manager.item.detail
    assert(detail:find('needs '..y..' from '..c.id,1,true))
    v:onInput{LEAVESCREEN=true}
    dfhack.run_script('anvilweave','claims')
    assert(c:release(y) and a:ownsMany({y,x}))
    assert(not b:owns(x) and not a:release(x))
    assert(c:claim(y,50) and b:owns(x) and not a:ownsMany(pair))
    assert(lost==1 and a:releaseMany(pair) and not a:releaseMany(pair))
end
local ok,err=xpcall(test,debug.traceback)
if manager.view then manager.view:dismiss() end
a:clear()
b:clear()
c:clear()
assert(ok,err)
assert(#aw.claims()==#before and not a:holder(x) and not a:holder(y))
for i,s in ipairs(aw.claims()) do
    assert(s.resource==before[i].resource and s.owner==before[i].owner and s.waiting==before[i].waiting)
end
print('PASS: atomic grant, handoff veto, grouped diagnostics, preemption and cleanup')
