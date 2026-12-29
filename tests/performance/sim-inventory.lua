-- Optional offline large-inventory regression. Run from the AW project root.
-- Deterministic API 1 host, no files or game saves created.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,api=aw.df,aw.dfhack
api.getDFHackVersion=function() return '53.18-r1' end
api.getDFVersion=function() return '53.18' end
api.getOSType=function() return 'windows' end
local play,blocks={},{}
df.global.world.items={other={IN_PLAY=play}}
df.item={find=function(n) return play[n] end}
df.item_type={[0]='BAR',BAR=0}
local visibility_checks=0
local function visible()
    visibility_checks=visibility_checks+1
    return true
end
local function yes() return true end
local function none() end
api.maps={isValidTilePos=yes,isTileVisible=visible,
    getTileBlock=function(x,y,z) return blocks[x//16+32*(y//16)+1024*z] end}
api.items={getPosition=function(o)return o.pos.x,o.pos.y,o.pos.z end,
    getHolderUnit=none,getContainer=none,getOwner=none,isCasteMaterial=yes}
local flags={on_ground=true,in_inventory=false,container=false,foreign=false}
for name in ('removed garbage_collect already_uncategorized rotten forbid dump melt trader hostile '
    ..'owned in_job in_building construction encased hidden on_fire artifact spider_web dead_dwarf murder'):gmatch('%S+') do
    flags[name]=false
end
local proto={flags=flags,flags2={location_reserved=false,utterly_destroyed=false},
    specific_refs={},general_refs={},getType=function()return 0 end,
    getWear=function() return 0 end,getStackSize=function(it) return it.qty or 2 end,getQuality=function() return 0 end}
local meta={__index=proto}
local function extend(n)
    for k=#play+1,n do
        local i=(k-1)//256
        if not blocks[i] then
            blocks[i]={items={},pos={x=i%32*16,y=(i//32)%32*16,z=i//1024}}
        end
        local b=blocks[i]
        b.items[#b.items+1]=k
        play[k]=setmetatable({id=k,pos=b.pos},meta)
    end
end
for _,name in ipairs{'reader_a','reader_b'} do aw.register(name,{version='1.0.0'}) end
h.enter({})
local a,b=aw.mod('reader_a'),aw.mod('reader_b')
local function scan(size)
    extend(size)
    collectgarbage('collect')
    local base=collectgarbage('count')
    visibility_checks=0
    local checks,start=0,os.clock()
    local x=assert(a:createSnapshot{inventory=true,summary_only=true,budget=1,refresh=true})
    local y=assert(b:createSnapshot{inventory=true,summary_only=true,budget=128})
    assert(y.cached and x.revision==y.revision)
    assert(a:cancelSnapshot(x.revision))
    local _,why=a:snapshotStatus(x.revision)
    assert(why=='resync_required')
    local n,steps=0,0
    while true do
        local d=y.sections.inventory
        assert(d.count==0 and d.scanned>n and d.scanned<=n+128)
        checks=checks+(d.scanned-1)//256-n//256+1
        assert(visibility_checks==checks)
        n,steps=d.scanned,steps+1
        assert(d.summary.available==2*n and d.summary.total==2*n and d.summary.stacks==n)
        if y.done then
            assert(n==math.min(size,262144))
            if n<size then
                assert(not y.complete and not d.consistent and d.reason=='partial_read')
            else assert(y.complete and d.complete and d.consistent) end
            break
        end
        -- A small per-call cap must still win after the adaptive quota grew.
        local cap=steps==8 and 3 or 128
        y=assert(b:continueSnapshot(y.revision,cap))
        assert(y.sections.inventory.scanned-n<=cap)
    end
    assert(b:cancelSnapshot(y.revision) and b:cacheMetrics().revisions==0)
    print('offline summary visibility checks / ms',checks,math.floor((os.clock()-start)*1000))
    collectgarbage('collect')
    print('PASS offline stacks / scanned / steps / complete / post-GC KiB delta',
        size,n,steps,y.complete,math.floor(collectgarbage('count')-base))
end
scan(100000)
-- A whole-range recheck should retain no detail pages, and return only
-- the two changed records after a split stack and an external reservation.
local function feed(cursor,initial)
    local start,steps,count=os.clock(),0,0
    local opt=initial and {limit=128,budget=128} or nil
    repeat
        local p=assert(a:inventoryChanges(cursor,opt))
        opt,cursor=nil,p.cursor
        steps=steps+1
        count=count+#p.changes
        if not initial then
            for _,d in ipairs(p.changes) do
                assert(d.kind=='changed')
                assert(d.id==1337 and d.available_delta==-2 and d.after.reserved
                    or d.id==97119 and d.available_delta==-1 and d.quantity_delta==-1)
            end
        end
        if p.done then
            assert(p.complete and p.summary.available==(initial and 200000 or 199997))
            assert(count==(initial and 100000 or 2))
            print('PASS offline inventory feed scans / changes / steps / ms',
                p.scanned,count,steps,math.floor((os.clock()-start)*1000))
            return cursor
        end
    until steps>200000
    error('feed did not converge')
end
local cursor=feed(nil,true)
play[97119].qty=1
assert(b:claim('item.1337'))
cursor=feed(cursor,false)
assert(a:cancelInventoryChanges(cursor) and b:release('item.1337'))
play[97119].qty=nil
scan(262144)
scan(262145)
h.leave()
