-- Destructive fixture preparation, never a gameplay or delivery API.
-- Only the two named disposable QA clones, paused, muted, and before any
-- operations. The harness controls when (and whether) to persist this state.
local guard,phase,requested=...
local function normalize(path) return path:gsub('\\','/'):gsub('/+$','') end
local root=normalize(dfhack.getDFPath())
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root:lower():match('^d:/appdataaa/temp/aw%-deliver%-1430%-f83b%-r[12]$'))
assert(root==normalize(dfhack.filesystem.getBaseDir()) and df.global.init.media.flag.SOUND_OFF)
local save=normalize(dfhack.getSavePath())
local side=save==root..'/save/QA_A' and 'A' or save==root..'/save/QA_B' and 'B'
assert(side and (not requested or side==requested))
local h=reqscript('internal/anvilweave/host-delivery')
local identity=assert(h.identity())
assert(identity.site==(side=='A' and 1538 or 1598) and h.supported() and h.material())
local function floor()
    for _,u in ipairs(dfhack.units.getCitizens(true)) do
        local p=u.pos
        for r=0,12 do
            for dy=-r,r do
                for dx=-r,r do
                    if math.max(math.abs(dx),math.abs(dy))==r then
                        local pos={x=p.x+dx,y=p.y+dy,z=p.z}
                        if h.destination(pos) then return pos end
                    end
                end
            end
        end
    end
    error('No eligible delivery tile near the QA citizens')
end
local pos=floor()
if phase=='pos' then return pos end
assert(phase==side)
local aw=reqscript('anvilweave')
assert(aw.DELIVERY_API==1 and aw.check('aw_depot'))
local owner=aw.mod('aw_depot')
assert(not dfhack.persistent.getSiteDataString('anvilweave.delivery/v1'))
local ids=assert(h.bars())
assert((side=='A' and (#ids==526 or #ids==527)) or (side=='B' and #ids==0),
    'Unexpected original fixture. Refusing to reseed.')

-- The original and later snapshots have 527 and 526 bars respectively.
-- Clean only the verified iron candidates, taking an ID snapshot before edits.
for _,id in ipairs(ids) do
    local item=assert(df.item.find(id))
    if item.flags.in_job then
        assert(#item.specific_refs==1 and item.specific_refs[0].type==df.specific_ref_type.JOB)
        assert(dfhack.job.removeJob(item.specific_refs[0].data.job))
    end
    assert(dfhack.items.remove(item))
end
assert(#h.bars()==0)

if side=='A' then
    local bars,jobs={},{}
    for i=1,10 do bars[i]=assert(h.create(pos)) end
    -- Real DF job references, no edits to the in_job flags.
    for i=1,2 do
        local item=assert(df.item.find(bars[i]))
        local job=df.job:new()
        job.job_type=df.job_type.StoreItemInStockpile
        job.pos:assign(item.pos)
        assert(dfhack.job.linkIntoWorld(job,true))
        assert(dfhack.job.attachJobItem(job,item,df.job_role_type.Hauled,-1,-1))
        jobs[i]=job
    end
    local forbidden=assert(df.item.find(bars[3]))
    forbidden.flags.forbid=true
    local stock=assert(owner:deliveryStock())
    assert(stock.total==10 and stock.available==7 and #stock.items==10)
    for i,row in ipairs(stock.items) do
        assert(row.id==bars[i] and row.eligible==(i>3))
        if i<=3 then
            local item,why=owner:inspectDelivery(row.id)
            assert(row.reason==(i==3 and 'forbidden' or 'busy') and row.explanation)
            assert(not item and why==row.reason)
        end
    end
    print('PASS QA_A physical stock 10, eligible 7, busy 2, forbidden 1')
    for _,job in ipairs(jobs) do assert(dfhack.job.removeJob(job)) end
    forbidden.flags.forbid=false
end
local stock=assert(owner:deliveryStock())
assert(stock.total==(side=='A' and 10 or 0) and stock.available==stock.total)
assert(not dfhack.persistent.getSiteDataString('anvilweave.delivery/v1'))
print('PASS delivery fixture',side,stock.total,stock.available,pos.x,pos.y,pos.z)
return pos
