-- Compare the installed sampler with the previous release in the same ticks.
-- Put an unmodified trusted reference zip's contents under qa-reference/ in
-- a disposable portable copy. Neither observer registers a real game timer.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local probe=aw.mod('aw_compare')
local function same(a,b,path)
    if a==b then return end
    assert(type(a)=='table' and type(b)=='table','mismatch at '..path)
    for key,v in pairs(a) do same(v,b[key],path..'.'..key) end
    for key in pairs(b) do assert(a[key]~=nil,'extra field at '..path..'.'..key) end
end
local function observer(dir)
    local timer,events=nil,{}
    local private=setmetatable({
        timeout=function(delay,unit,fn)
            assert(not timer and delay==3 and unit=='ticks')
            timer=fn
            return 1
        end,
        printerr=error,
    },{__index=dfhack})
    local function import(key)
        assert(key=='internal/anvilweave/behavior' or key=='internal/anvilweave/social')
        local env=setmetatable({dfhack=private,reqscript=import},{__index=_ENV})
        assert(loadfile(dir..key..'.lua','t',env))()
        return env
    end
    local mod=import('internal/anvilweave/behavior')
    local listeners={}
    for key in pairs(mod.events) do listeners[key]={true} end
    local function dispatch(key,old,_,s,fields)
        events[#events+1]=mod.payload(key,old,s,fields)
    end
    local instance=mod.new(function() return true end,function(key) return listeners[key] end,
        dispatch,function(entry) entry.fn(); return true end)
    instance:sync(listeners)
    return function()
        local poll=assert(timer)
        timer,events=nil,{}
        poll()
        return {citizens=instance:list(),events=events}
    end
end

if phase=='start' then
    local ref=observer(root..'/qa-reference/anvilweave/scripts_modinstalled/')
    local installed=observer(assert(dfhack.findScript('anvilweave'):match('^(.*/)anvilweave%.lua$')))
    local r={passes=0,events=0,rows=0}
    probe:provide('result',function() return r end)
    local function compare()
        local a,b=ref(),installed()
        same(a,b,'sample')
        r.events=r.events+#a.events
        r.rows=r.rows+#a.citizens
        r.passes=r.passes+1
    end
    local function poll()
        if not dfhack.isSiteLoaded() or dfhack.getSavePath()~=save then return end
        local ok,msg=pcall(compare)
        if not ok or r.passes==300 then
            df.global.pause_state=true
            if not ok then r.failure=tostring(msg) end
        else
            dfhack.timeout(3,'ticks',poll)
        end
    end
    assert(dfhack.timeout(3,'ticks',poll))
    print('Ready, unpause for 900 ticks')
elseif phase=='check' then
    local ok,r=probe:call('aw_compare','result')
    assert(ok and not r.failure,r and r.failure)
    assert(r.passes==300 and r.events>0 and r.rows>0)
    print(('PASS %d paired polls, %d citizen snapshots, %d events'):format(r.passes,r.rows,r.events))
    probe:clear()
else error('Expected start or check') end
