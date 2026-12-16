-- Run with "test-copy send" on a paused portable QA fortress. Advance a few
-- ticks, pause and run "test-copy check". Does not save or edit any units.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
local a,b=aw.mod('aw_notify_test'),aw.mod('aw_notify_peer')
assert(aw.NOTIFICATION_API==1 and not manager.view)
if phase=='send' then
    assert(#aw.notifications().entries==0,'Start in a clean QA copy')
    local u=assert(a:citizens()[1])
    local workshop=assert(a:buildings{type='Workshop',complete=true,limit=1}[1])
    for i=1,6 do
        a:notify('QA workshop supplies',{priority=3,category='supplies',building_id=workshop.id})
    end
    a:notify('QA duty',{priority=1,unit_id=u.id,category='jobs'})
    b:notify('QA report',{priority=2,category='stock'})
    local r=aw.notifications()
    assert(r.pending==3 and r.unread==3 and #r.entries==3)
    print('PASS queued 8 notifications as 3 entries. Advance a few ticks, then pause.')
    return
end
assert(phase=='check')
local r=aw.notifications()
assert(r.pending==0 and #r.entries==3 and r.entries[1].state=='grouped' and r.entries[2].state=='grouped')
local head=r.entries[3]
assert(head.state=='shown' and head.count==6 and head.priority==3)
local reports=df.global.world.status.announcements
local count=0
for i=#reports-1,math.max(0,#reports-20),-1 do
    local row=reports[i]
    if row.text:find('aw_notify_test / ',1,true) or row.text:find('aw_notify_peer / ',1,true) then
        local building=df.building.find(head.building_id)
        assert(row.text:find('QA workshop supplies (x6)',1,true) and row.text:find('+2',1,true))
        assert(row.pos.x==building.centerx and row.pos.y==building.centery and row.pos.z==building.z)
        count=count+1
    end
end
assert(count==1,'expected one announcement for this batch')
local v=aw.show('notifications',a.id)
local w=v.subviews.manager
local function press(key) v:onInput{[key]=true} end
assert(w.pages[w.page].id=='notifications' and w.scope==a.id and w.item.notification.category=='jobs')
press('CUSTOM_CTRL_J')
assert(w.category=='jobs' and w.item.notification.category=='jobs')
press('CUSTOM_CTRL_E')
assert(a:notifications().unread==1 and not w.item.notification.unread)
press('CUSTOM_CTRL_U')
assert(w.unread_only and not w.item and w.subviews.category.visible)
press('CUSTOM_CTRL_J')
assert(not w.category and w.item.notification.id==head.id)
press('CUSTOM_CTRL_H')
assert(w.item.notification.muted)
local _,state=a:notify('QA muted')
assert(state=='muted' and aw.notifications().pending==0)
press('CUSTOM_CTRL_H')
assert(not w.item.notification.muted)
press('CUSTOM_CTRL_R')
assert(w.item.notification.id==head.id)
press('CUSTOM_CTRL_G')
assert(not w.scope and not w.unread_only)
w.query='QA workshop supplies'
w:selectPage(w.page)
assert(w.item.action=='Locate')
press('SELECT')
assert(not manager.view and not a:notifications{category='supplies'}.entries[1].unread)
assert(df.global.window_z==df.building.find(head.building_id).z)
v=aw.show('notifications',a.id)
w=v.subviews.manager
w.query='QA duty'
w:selectPage(w.page)
assert(w.item.notification.unit_id==r.entries[2].unit_id)
press('SELECT')
assert(not manager.view)
local _,_,z=dfhack.units.getPosition(df.unit.find(r.entries[2].unit_id))
assert(df.global.window_z==z)
assert(a:clearNotifications()==3 and b:clearNotifications()==1)
assert(#aw.notifications().entries==0)
print('PASS one native announcement, scoped UI, category, unread, mute, building and unit navigation')
