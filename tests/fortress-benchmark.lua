-- Read-only query comparison. Run on the same paused save across releases.
assert((...)=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state,
    'Use a paused test copy')
local aw = reqscript('anvilweave')
local m = aw.mod('aw_perf',1)
local function measure(label, n, fn)
    local samples, expected = {}, fn()
    for i=1,5 do
        local start = os.clock()
        for _=1,n do assert(fn()==expected,'Unstable count for '..label) end
        samples[i] = (os.clock()-start)*1000/n
    end
    table.sort(samples)
    print(('%s  count %d  median %.3f ms'):format(label,expected,samples[3]))
end
print(('AnvilWeave %s  IN_PLAY %d'):format(aw.VERSION,#df.global.world.items.other.IN_PLAY))
measure('DRINK',10,function() return m:countItems{type='DRINK'} end)
measure('Workshop',10,function() return #m:buildings{type='Workshop',complete=true} end)
measure('All units in stacks',5,function() return m:countItems() end)
