-- Run with stock Lua 5.3. Exercise the standalone demo's commands without DF.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local script=dir..'/../example/aw_ascii_demo/scripts_modinstalled/aw-ascii-demo.lua'
local version,active,expected=5
local cap={composition=true,terrain_watch=true,adaptive=true}
local aw={
    register=function(id,opts) assert(id=='aw_ascii_demo' and opts.version=='0.5.0') end,
    mod=function(id,api) assert(id=='aw_ascii_demo' and api==1);return id end,
}
local map={API=1,capability=function() return cap end,
    viewport=function() return {x1=20,x2=131,y1=40,y2=89,z=67} end}
function map.open(id)
    assert(id=='aw_ascii_demo' and (not active or active.closed))
    local h={}
    active=h
    function h:atlas(key,path,w,ht)
        assert(path==key..'.png' and w==16 and ht==16)
        return 1
    end
    function h:stop() assert(not self.closed);self.closed=true;return true end
    function h:status() return {closed=self.closed} end
    function h:onFrame(fn) self.frame=fn;return true end
    if version>=3 then
        function h:setTiles(rows) self.rows=rows;return true end
        function h:patchTiles(rows) self.rows=rows;return true end
    end
    if version>=4 then
        function h:onRegion(fn,opts) self.provider,self.opts=fn,opts;return true end
        function h:invalidateRegions() self.refreshed=true;return true end
    end
    if version>=5 then
        function h:composition(policy)
            if expected then return nil,expected end
            self.policy=policy
            return true
        end
    end
    return h
end
local tile,reads=nil,0
local maps={getTileFlags=function(x,y,z)
    assert(x==56 and y==72 and z==67)
    reads=reads+1
    if tile=='unavailable' then error('missing map block') end
    return tile
end}
local env=setmetatable({
    dfhack={maps=maps,findScript=function() return true end},
    dfhack_flags={module=false},
    reqscript=function(name)
        if name=='anvilweave' then return aw end
        assert(name=='anvilweave-ascii')
        return map
    end,
    print=function(msg) error(msg) end,
},{__index=_G})
local run=assert(loadfile(script,'t',env))
local r={x1=48,y1=64,x2=63,y2=79,z=67,size=16}
run('live')
assert(active.policy.group=='aw.demo.landmark' and active.policy.priority==0)
local opts=active.opts
assert(opts.watch=='terrain' and opts.checks_per_frame==1 and opts.budget_us==900)
assert(opts.prefetch==0 and opts.max_regions==128 and opts.loads_per_frame==4)
local get=active.provider
assert(#get(r)==0) -- unallocated
tile='unavailable'
assert(#get(r)==0)
local touched=false
tile=setmetatable({hidden=true},{__index=function() touched=true;error('hidden detail') end})
assert(#get(r)==0 and not touched)
tile={hidden=false,flow_size=0}
local dry=get(r)
assert(#dry==1 and dry[1].x==56 and dry[1].y==72 and dry[1].z==67 and dry[1].atlas=='probe')
tile.flow_size=7
assert(get(r)[1].atlas=='stripe' and dry[1].atlas=='probe')
tile.hidden=true
assert(#get(r)==0)
assert(#get{x1=48,y1=64,x2=53,y2=68,z=67,size=16}==0 and reads==6)
run('refresh')
assert(active.refreshed and select(2,env.swap())=='not_pair')
run('stop')
assert(active.closed and not env.handle)
expected='argument'
assert(select(2,env.live())==expected and active.closed)
expected=nil
run('regions')
assert(active.opts.prefetch==1 and not active.policy and #active.provider(r)==1)
for k in pairs(cap) do
    cap[k]=false
    assert(select(2,env.live())=='requires_ascii_0.5' and not active.closed)
    cap[k]=true
end
env.dfhack.maps=nil
assert(select(2,env.live())=='terrain_unavailable' and not active.closed)
run('stop')
version=3
run()
assert(active.rows[1].atlas=='probe')
run('swap')
assert(active.rows[1].atlas=='stripe')
assert(select(2,env.regions())=='requires_ascii_0.4' and not active.closed)
run('stop')
version=2
run()
assert(#active.frame()==2 and select(2,env.swap())=='requires_ascii_0.3')
run('stop')
assert(reads==6 and active.closed)
print('PASS independent demo, live dry/liquid/hidden/reload, clipped region, fallback 0.2-0.4')
