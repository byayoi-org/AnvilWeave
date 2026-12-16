-- Disposable QA copy only, with the demo and several citizens about to drink.
-- This script advances the simulation without changing item or job data.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath():gsub('\\','/')
assert(save:find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
assert(not mgr.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_item_alpha'),aw.mod('qa_item_beta'),aw.mod('anvilweave_demo')
local function run(cmd) assert(dfhack.run_command(cmd)==0,cmd) end
local function inspect()
    local v=assert(mgr.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='inventory' and w.item.id=='scan')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id=='scan')
    v:onInput{LEAVESCREEN=true}
end
local function watches()
    local seen={}
    for _,r in ipairs(aw.debugSnapshot(a.id,{kind='watch'}).entries) do seen[r.key]=r.value end
    return seen
end
if phase=='start' then
    assert(aw.INVENTORY_API==1 and df.global.world.frame_counter==0)
    local units,objects=a:countItems{type='DRINK'}
    assert(units>5 and objects>0 and #df.global.world.items.other.IN_PLAY>512)
    assert(not aw.inventory().scanning and #aw.inventory().subscriptions==0)
    run('anvilweave-demo inventory start')
    inspect()
    assert(demo:isListening('stock.threshold','drink_supply'))
    local counts={}
    local function hit(key)
        counts[key]=(counts[key] or 0)+1
        a:watch(key,counts[key])
    end
    a:watch('initial',units)
    for _,name in ipairs{'item.moved','item.stack','item.container','item.rotten',
            'item.wear','item.consumed','item.destroyed','item.created'} do
        a:onItem(name,'all',function(e)
            assert(e.event==name and e.id==(e.item or e.previous).id)
            if name=='item.destroyed' then assert(e.reason and not e.item) end
            if name=='item.consumed' then
                assert(e.worker_id and e.delta==-1)
                e.previous.stack=-100
            end
            hit(name)
        end)
    end
    b:onItem('item.consumed','check',{type='DRINK'},function(e)
        assert(e.previous.stack>0 and e.job=='DrinkItem' and e.previous.type=='DRINK')
        hit('drinks')
    end)
    b:on('item.created','raw',function(id) assert(type(id)=='number');hit('legacy') end)
    for _,m in ipairs{a,b} do
        m:watchStock('supplies',{type='DRINK',rotten=false},units-2,function(e)
            assert(e.direction=='below' and e.units<e.threshold and e.previous>=e.threshold)
            hit('stock')
            e.units=999
        end)
    end
    assert(aw.inventory().meals and aw.inventory().scanning)
    aw.profile('start')
    assert(dfhack.timeout(840,'ticks',function()
        if dfhack.getSavePath():gsub('\\','/')==save then
            df.global.pause_state=true
            hit('done')
        end
    end))
    print(('Inventory QA started with %d drinks in %d stacks'):format(units,objects))
    df.global.pause_state=false
elseif phase=='resume' then
    assert(not watches().done and df.global.world.frame_counter<840 and a:isListening('item.moved','all'))
    df.global.pause_state=false
elseif phase=='check' then
    local seen=watches()
    assert(seen.done,'If DF paused the game, use resume before check')
    local _,rows=aw.profile('stop')
    for _,r in ipairs(rows) do
        if r.label=='inventory.sample' then
            print(('Scan calls %d  self %.2f ms  max %.2f ms  slow %d  errors %d'):
                format(r.calls,r.self_ms,r.self_max_ms,r.slow,r.errors))
            assert(r.errors==0)
        end
    end
    local state=aw.inventory()
    print(('Passes %d  slices %d  filters %d  drinks %d -> %d'):
        format(state.passes,state.slices,state.filters,seen.initial,a:countItems{type='DRINK'}))
    for k,v in pairs(seen) do print(k,v) end
    assert(state.filters==3 and state.passes>=2 and state.slices>state.passes)
    assert(seen['item.moved'] and seen['item.stack'] and seen['item.destroyed'])
    assert(seen.drinks and seen.drinks>=3 and seen['item.consumed']>=seen.drinks)
    assert(seen.stock==2 and seen.legacy==seen['item.created'])
    run('anvilweave ui inventory')
    inspect()
    run('anvilweave-demo inventory stop')
    assert(not demo:isListening('stock.threshold','drink_supply') and aw.inventory().scanning)
    a:clear()
    b:clear()
    local idle=aw.inventory()
    assert(not idle.scanning and not idle.meals and #idle.subscriptions==0)
    print('PASS inventory, item events, independent thresholds, UI and cleanup on QA copy')
else
    error('Use start, resume or check')
end
