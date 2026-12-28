-- Offline regression for the paired idle collector. Nothing touches a real site.
local stage=assert(loadfile('tests/fortress-idle-pairs.lua'))
assert(not pcall(stage,'live','+'))
local installed,shown,drawn,writes=true,true,true,0
local world={frame_counter=42,units={active={1}},status={popups={}}}
df={global={world=world,pause_state=true,enabler={fps=100,gfps=50},
    window_x=1,window_y=2,window_z=3}}
local function yes() return true end
dfhack={isMapLoaded=yes,world={isFortressMode=yes},
    gui={getCurFocus=function() return {'dwarfmode/Default'} end},
    screen={inGraphicsMode=function() return false end,
        readTile=function(col)
            return {ch=drawn and ('|AW|'):byte(col+1) or 32}
        end},
    findScript=function() if installed then return 'fixture' end end,
    internal={getPerfCounters=function()
        return {total_update_ms=8,update_lua_ms=2,total_overlay_ms=1},nil,nil,nil,nil,nil,{}
    end}}
local launcher={
    settings=function() return {shown=shown,badge=true} end,
    set=function(k,v) assert(k=='shown');shown=v;writes=writes+1;return true end,
    visible=function() return shown end}
local widget={visible=launcher.visible,frame_body={width=4,height=3,x1=0,y1=0}}
local db={['anvilweave-render.launcher']={widget=widget}}
package.loaded['plugins.overlay']={isOverlayEnabled=yes,get_state=function() return {db=db} end}
package.loaded.utils={getval=function(v) return v() end}
local modules={['internal/anvilweave/launcher']=launcher,
    ['anvilweave-ascii']={stats=function() end},
    anvilweave={behavior=function() return {active=false,samples=0,events=0} end}}
function reqscript(k) return assert(modules[k]) end

local run=stage('test-copy','+')
run.screen()
run.set('0')
assert(not pcall(run.screen),'stale icon accepted')
drawn=false
run.screen()
assert(run.sample(1,2)[13]=='0')
run.restore()
assert(shown)
drawn=true
run.screen()
assert(run.sample(3,4)[13]=='+','collector did not restore its own expected state')
world.status.popups[1]={}
assert(not pcall(run.sample,4,5))
world.status.popups={}
assert(not pcall(run.sample,5,6,42),'frozen tick accepted')
installed=false
local before=writes
local blank=stage('test-copy','-')
assert(blank.sample(1,2)[13]=='-')
assert(not pcall(blank.set,'+'))
blank.restore()
assert(writes==before)
print('PASS idle comparisons, popup and tick guards, real visibility restoration and blank site isolation')
