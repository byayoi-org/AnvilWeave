-- Run on the extracted SDK and independent client archive. No game or save.
local prefix='mods/aw-jobs-board/scripts_modinstalled/'
local name='internal/aw-jobs-board/simulation-example'
local path=prefix..name..'.lua'
local file=assert(io.open(path,'r'))
assert(file:read('l')=='--@ module=true')
file:close()
local function module(mode)
    local env=setmetatable({dfhack_flags={module=mode}}, {__index=_G})
    assert(loadfile(path,'t',env))() -- DFHack discards all return values
    return env
end
local reader=module(true)
local command=module(false)
package.path='anvilweave-sdk/?.lua'
local library=require('simulation-example')
for _,key in ipairs{'scan','poll','cancel','inventory','cancelInventory','watchStock','stopStock'} do
    assert(type(rawget(reader,key))=='function' and type(rawget(command,key))=='function')
    assert(type(library[key])=='function' and rawget(_G,key)==nil)
end
assert(select(2,reader.scan({},print))=='unsupported_api')
assert(select(2,reader.watchStock({},print))=='unsupported_api')
assert(not reader.cancel({}) and not reader.cancelInventory({}) and not reader.stopStock({}))

local boot=assert(loadfile('host.lua','t'))('get_test_host')
local h=boot('mods/anvilweave',{simulation={
    state=function() return {id=0,tick=0,year_tick=0,paused=true} end,
    page=function(_,section,offset,budget)
        assert(section=='jobs')
        local last=math.min(offset+budget,31)
        local p={size=31,scanned=last-offset,next_offset=last,done=last==31,rows={},tags={},
            previous=offset>0 and offset or nil,last=last}
        for i=offset+1,last do p.rows[#p.rows+1]={id=i};p.tags[i]=1 end
        return p
    end,
}})
local aw=h.aw
if not aw.check('anvilweave','^1.54.24') then return end
local timers,messages={},{}
local serial=0
function aw.dfhack.timeout(_,unit,fn)
    assert(unit=='frames')
    serial=serial+1
    timers[serial]=fn
    return serial
end
function aw.dfhack.timeout_active(id) timers[id]=nil end
aw.df.global.plotinfo={site_id=17}
local env=setmetatable({
    reqscript=function(script)
        if script=='anvilweave' then return aw end
        assert(script==name)
        return reader
    end,
    print=function(msg) messages[#messages+1]=msg end,
}, {__index=aw._G})
local function run(scan,...)
    env.dfhack_flags={module=scan}
    assert(loadfile(prefix..'aw-jobs-board.lua','t',env))(...)
end
run(true)
assert(not next(timers) and #messages==0)
h.enter({})
local writes=h.writes
run(false)
assert(next(timers))
run(false,'cancel')
assert(not next(timers) and messages[1]=='Scan cancelled.')
run(false)
for i=1,8 do
    local id,fn=next(timers)
    if not id then break end
    timers[id]=nil
    fn()
end
assert(#messages==2 and messages[2]:find('Jobs sampled: 31 ',1,true),messages[2])
assert(not next(timers) and h.writes==writes)
h.leave()
print('PASS standalone Jobs Board from packed client, require and reqscript, 31 jobs, cancellation, no writes')
