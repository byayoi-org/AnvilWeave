-- Exercise cross-mod sharing in an isolated, paused QA fortress. Never save.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(df.global.init.media.flag.SOUND_OFF)
local aw=reqscript('anvilweave')
assert(aw.INTEROP_API==1)
local src,view='aw_qa_orchard','aw_qa_monitor'
local function declare()
    aw.register(src,{version='1.3.0',config={target={default=8,integer=true,min=0,max=80},
        hidden={default='private'},enabled={default=false}}})
end
if phase=='start' then
    assert(not aw.check(src) and not aw.check(view))
    aw.register(view,{version='1.0.0',optional={[src]='^1.0.0'}})
    local reader=aw.mod(view)
    reader:onShared(src,'target','display',function(e)
        reader:shareData('observed',e.available and e.value or -1)
    end,'^2.0.0')
    assert(select(2,reader:readShared(view,'observed'))==-1)
    declare()
    local source=aw.mod(src)
    source:shareData('fruit',{counts={5,6}})
    source:shareConfig('enabled')
    source:shareConfig('target','2.1.0')
    assert(select(2,reader:readShared(view,'observed'))==8)
    assert(select(2,reader:readShared(src,'enabled'))==false)
    assert(#reader:sharedKeys(src)==3 and not reader:readShared(src,'hidden'))
    assert(not reader:readShared(src,'target','^3.0.0'))
    local ok,value=reader:readShared(src,'fruit','^1.0.0')
    assert(ok and value.counts[1]==5)
    value.counts[1]=9
    assert(select(2,reader:readShared(src,'fruit')).counts[1]==5)
    source:configure{target=24,enabled=true}
    assert(select(2,reader:readShared(view,'observed'))==24)
elseif phase=='switch' then
    local reader,source=aw.mod(view),aw.mod(src)
    assert(select(2,reader:readShared(view,'observed'))==24)
    assert(not pcall(source.configure,source,{target=999}))
    assert(select(2,reader:readShared(view,'observed'))==24)
    assert(aw.unregister(src) and not reader:readShared(src,'target'))
    assert(select(2,reader:readShared(view,'observed'))==-1)
    declare()
    assert(not pcall(source.shareConfig,source,'target'))
    source=aw.mod(src)
    assert(#reader:sharedKeys(src)==0)
    source:shareConfig('target','2.1.0')
    assert(select(2,reader:readShared(view,'observed'))==24)
    source:resetConfig('target')
    assert(select(2,reader:readShared(view,'observed'))==8)
    assert(reader:offShared(src,'target','display') and source:unshare('target'))
    assert(select(2,reader:readShared(view,'observed'))==8)
elseif phase=='managed' then
    local owner,board='aw_qa_supply','aw_qa_board'
    assert(not aw.check(owner) and not aw.check(board))
    local function watch() return aw.debugSnapshot(board,{kind='watch'}).entries end
    aw.register(board,{version='1.0.0',optional={[owner]='^2.0.0'},lifecycle={start=function(m)
        m:onShared(owner,'goal','current',function(e)
            if e.available then m:watch('goal',e.value) else m:unwatch('goal') end
        end,'^1.0.0')
    end}})
    assert(aw.lifecycle(board).running==1 and #watch()==0)
    aw.register(owner,{version='2.0.0',config={goal={default=20}},lifecycle={start=function(m)
        m:shareConfig('goal')
    end}})
    assert(watch()[1].value==20)
    local old=aw.mod(owner)
    old:configure{goal=30}
    assert(watch()[1].value==30)
    assert(aw.stop(owner).status=='stopped' and #watch()==0 and aw.lifecycle(board).running==1)
    assert(aw.restart(owner).status=='running' and watch()[1].value==30)
    assert(not pcall(old.shareConfig,old,'goal'))
    assert(aw.unregister(owner) and #watch()==0 and aw.unregister(board))
elseif phase=='clean' then
    assert(aw.unregister(view) and aw.unregister(src))
    assert(not aw.check(src) and not aw.check(view))
else
    error(phase)
end
print('PASS shared data',phase,dfhack.getDFHackVersion())
