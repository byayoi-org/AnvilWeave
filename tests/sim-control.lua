-- Fake DF host. No game or disk writes. Exercise the real API and CLI.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,hack=aw.df,aw.dfhack
function hack.getDFVersion() return '53.18' end
function hack.getDFHackVersion() return '53.18-r1' end
function hack.getOSType() return 'win64' end
local busy,moves=false,0
hack.gui={getCurFocus=function() return {busy and 'dwarfmode/Options' or 'dwarfmode/Default'} end,
    revealInDwarfmodeMap=function() moves=moves+1 end}
hack.maps={isValidTilePos=function() return true end,isTileVisible=function() return true end}
df.global.plotinfo={site_id=4}
df.global.pause_state=true
local function fail(expected,r,why) assert(not r and expected==why,tostring(why)..' expected '..expected) end
local function permission(mod,kind,allow) h.command(kind,mod,allow and 'allow' or 'deny') end
h.enter({})
local m,n=aw.mod('controls',1),aw.mod('other_controls',1)
local play={kind='pause',paused=false,expected_paused=true,request_id='play'}
local stop={kind='pause',paused=true,expected_paused=false,request_id='stop'}
local cap=m:actionCapabilities()
assert(cap.pause and not cap.pause_enabled and not cap.enabled)
assert(not m:previewAction(play).permitted)
fail('permission_denied',m:executeAction(play))
permission('controls','camera',true)
fail('permission_denied',m:enableActions{pause=true,locate=true})
assert(not m:actionCapabilities().enabled)
assert(m:enableActions{locate=true})
fail('permission_denied',m:executeAction(play))
permission('controls','pause',true)
fail('permission_denied',n:enableActions{pause=true})
fail('permission_denied',m:validateAction(play))
assert(m:enableActions{pause=true})
assert(m:actionCapabilities().enabled and m:actionCapabilities().pause_enabled)
fail('invalid_permission',m:enableActions{pause=true,unknown=false})
fail('invalid_request',m:executeAction{kind='pause',paused=true,request_id='unsafe'})
fail('invalid_request',m:previewAction{kind='pause',paused=true,expected_paused=0})
fail('invalid_request',m:executeAction(setmetatable({},{__index=play})))
fail('invalid_request',m:executeAction{kind='pause',paused=false,expected_paused=true,request_id='play',other=1})
busy=true
fail('ui_busy',m:validateAction(play))
fail('ui_busy',m:executeAction(play))
busy=false
assert(not m:previewAction(stop).matches)
fail('state_changed',m:executeAction(stop))
assert(m:validateAction(play).permitted and df.global.pause_state)
local applied=assert(m:executeAction(play))
assert(applied.state=='applied' and applied.before and applied.after==false and not df.global.pause_state)
applied.after=true
assert(m:actionStatus('play').after==false)
assert(m:executeAction(stop).state=='applied' and df.global.pause_state)
local old=m:executeAction(play)
assert(old.replayed and old.state=='applied' and df.global.pause_state)
assert(not m:actionStatus('play').replayed)
stop.request_id='play'
fail('request_conflict',m:executeAction(stop))
local same={kind='pause',paused=true,expected_paused=true,request_id='already'}
assert(m:executeAction(same).state=='unchanged')
permission('controls','pause',false)
fail('permission_denied',m:executeAction(play))
assert(not m:actionCapabilities().pause_enabled and m:actionCapabilities().enabled)
permission('controls','pause',true)
fail('permission_denied',m:executeAction(play))
assert(m:enableActions{pause=true})
local o={kind='locate',target='building',id=4,request_id='visit'}
local live={pos={x=1,y=1,z=1}}
function m:objectRef() return live and 'ref' end
function m:resolveRef() return live end
assert(m:executeAction(o).pos.x==1)
live.pos.x=7
assert(m:executeAction(o).pos.x==1 and moves==1)
live=nil
assert(m:executeAction(o).state=='requested' and moves==1)
o.request_id='other_visit'
fail('missing_target',m:executeAction(o))
permission('controls','camera',false)
assert(m:actionCapabilities().pause_enabled and not m:actionCapabilities().enabled)
df.global.pause_state=nil
assert(not m:actionCapabilities().pause)
fail('unsupported_host',m:executeAction{kind='pause',paused=true,expected_paused=false,request_id='unreadable'})
df.global.pause_state=true
local ui=aw.reqscript('internal/anvilweave/host-ui')
local set_pause=ui.set_pause
local attempts=0
ui.set_pause=function() attempts=attempts+1;error('native failure') end
play.request_id='interrupted'
local r=assert(m:executeAction(play))
assert(r.state=='failed' and r.reason=='readback_failed')
assert(m:executeAction(play).state=='failed' and attempts==1)
ui.set_pause=set_pause
for i=6,64 do same.request_id='same'..i;assert(m:executeAction(same).state=='unchanged') end
same.request_id='last'
fail('request_limit',m:executeAction(same))
assert(m:executeAction(play).state=='failed')
h.leave()
h.enter({})
local new=aw.mod('controls',1)
fail('stale_session',m:executeAction(play))
fail('permission_denied',new:enableActions{pause=true})
fail('unknown_request',new:actionStatus('stop'))
assert(h.writes==0)
h.leave()

-- Run a real CLI grant and receipt lifecycle against a disposable mock
-- membership adapter. The normal simulation cache and dispatcher stay active.
local state={assigned=false,unit=31,burrow=3,hf=11}
local writes,now=0,500
local people={assignment_supported=function() return true end}
function people.assignment(uid,bid,grant)
    if not grant then return {assigned=state.assigned,unit=state.unit,burrow=state.burrow,hf=state.hf} end
    assert(uid==31 and bid==3 and grant.assigned==state.assigned)
    writes=writes+1
    state.assigned=not state.assigned
    return true
end
local q=boot('mod/anvilweave',{people=people})
local game=q.aw.dfhack
game.getDFVersion=hack.getDFVersion
game.getDFHackVersion=hack.getDFHackVersion
game.getOSType=hack.getOSType
game.gui=hack.gui
function game.getTickCount() return now end
q.aw.df.global.plotinfo={site_id=3}
q.aw.df.global.pause_state=true
q.enter({})
local c=q.aw.mod('burrow_client',1)
local function grant(verb)
    q.command('burrow','burrow_client','31','3',verb)
end
local add={kind='burrow',unit_id=31,burrow_id=3,assigned=true,expected_assigned=false,request_id='a'}
local remove={kind='burrow',unit_id=31,burrow_id=3,assigned=false,expected_assigned=true,request_id='b'}
assert(c:actionCapabilities().burrow)
assert(not pcall(q.command,'burrow','burrow_client','31','3','add','trailing'))
fail('permission_denied',c:enableActions{burrow=true})
grant('add')
assert(not c:previewAction(add).permitted and c:enableActions{burrow=true})
now=now+30000
fail('permission_denied',c:executeAction(add))
grant('add')
fail('permission_denied',c:executeAction(add))
assert(c:enableActions{burrow=true})
assert(c:actionCapabilities().burrow_enabled)
state.unit=32
fail('target_changed',c:executeAction(add))
state.unit=31
grant('add')
assert(c:enableActions{burrow=true} and c:validateAction(add).permitted)
local old=c:createSnapshot{time=true}
local added=assert(c:executeAction(add))
assert(added.state=='applied' and added.after and writes==1)
fail('resync_required',c:snapshotStatus(old.revision))
assert(not c:actionCapabilities().burrow_enabled)
local fresh=c:createSnapshot{time=true}
assert(c:executeAction(add).replayed and c:snapshotStatus(fresh.revision))
fail('permission_denied',c:executeAction(remove))
grant('remove')
fail('permission_denied',c:executeAction(remove))
assert(c:enableActions{burrow=true} and not c:executeAction(remove).after)
assert(writes==2 and not state.assigned)
q.command('burrow','burrow_client','deny')
fail('permission_denied',c:executeAction(remove))
assert(c:actionStatus('b').state=='applied')
q.leave()
assert(q.writes==0)
print('PASS separate grants, pause compare and readback, stable receipts, UI, malformed commands, unload')
