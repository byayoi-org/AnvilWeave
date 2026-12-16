-- Verify discovery of a separate dependency in either installation order.
--@ module=true
local aw = reqscript('anvilweave')
assert(pcall(aw.register, 'anvilweave_check', {
    version='1.0.0',
    requires={anvilweave_demo='^1.0.0'},
    config={bonus={default=5, min=0, max=10, integer=true},
        mode={default='one',choices={'one','two'}}, note={default='hello'}},
    ui={tools={title='Test bench',body='Independent test client.',buttons={
        {label='Count clicks',action=function(m) m:set('clicks',m:get('clicks',0)+1); return 'Click recorded.' end},
        {label='Test failure',action=function() error('intentional UI failure') end},
    }}},
}))
if dfhack_flags.module then return end
local m = aw.mod('anvilweave_check', 1)
if (...)=='connect' then
    m:listen('anvilweave_demo','produced','watch',function(event,sender)
        assert(sender=='anvilweave_demo' and event.job_id>=0)
        m:set('observed',m:get('observed',0)+1)
        event.job_id = -1
    end)
    local ok, stock = m:call('anvilweave_demo','stock')
    if ok then print(('Remote stock: %d drinks, %d stacks, %d workshops'):format(
        stock.drinks,stock.stacks,stock.workshops)) else print(stock) end
    return
end
print('Independent bonus: '..m:config('bonus'))
