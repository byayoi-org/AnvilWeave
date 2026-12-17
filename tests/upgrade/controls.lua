-- Both declarations must share the old panel data. Same-named mod settings
-- are independent and must not be migrated by opening the controls.
local boot,baseline,target,copy=...
local old,new=boot(baseline),boot(target)
if old.aw.PANEL_API~=1 or not new.aw.check('anvilweave','^1.50.0') then return end
local id='control_upgrade'
local function declare(h)
    h.aw.register(id,{version='1.0.0',config={enabled={default=true}}})
end
local function open(h,site,short,enabled,frequency)
    h.enter(site)
    local m=h.aw.mod(id,1)
    local writes=h.writes
    if short then
        assert(m:toggle('enabled','启用模组',true)==enabled)
        assert(m:slider('frequency','触发频率',0,100,50)==frequency)
    else
        assert(m:toggle('enabled','Enabled',{default=true})==enabled)
        assert(m:slider('frequency','Frequency',0,100,{default=50})==frequency)
    end
    assert(m:config('enabled')==true and h.writes==writes)
    return m
end
declare(old)
declare(new)
local original={}
local a=open(old,original,false,true,50)
assert(a:setControl('enabled',false)==false and a:setControl('frequency',0)==0)
old.leave()

local upgraded=copy(original)
open(new,upgraded,false,false,0)
new.leave()
local m=open(new,upgraded,true,false,0)
assert(m:setControl('frequency',73)==73)
new.leave()
local other=open(new,{},true,true,50)
assert(not pcall(m.setControl,m,'frequency',42))
assert(other:controlValue('frequency')==50)
new.leave()

local legacy=boot(baseline)
declare(legacy)
open(legacy,copy(upgraded),false,false,73)
legacy.leave()
print('PASS panel values across old declarations, shorthand, site switch and old-reader replay')
