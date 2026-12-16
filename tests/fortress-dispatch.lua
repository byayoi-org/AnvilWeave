-- Paused fresh portable copy only. Run test-copy setup, run fortress-soak,
-- then test-copy check. Optional test-copy stop clears pending QA dialogue
-- and disables collection for this session only, after all other checks.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local t=reqscript('dwarf-talk')
local c=reqscript('internal/dwarf-talk/core').core
local a,b=aw.mod('aw_queue_sender'),aw.mod('aw_queue_receiver')
assert(aw.DISPATCH_API==1 and t.status().anvilweave.dispatch)
local function inspect(owner,query)
    local v=aw.show('events',owner)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='events' and w.scope==owner and w.item)
    w.query=query;w:selectPage(w.page)
    assert(w.item and w.item.owner==owner)
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item and w.query==query and w.scope==owner)
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope)
    v:onInput{LEAVESCREEN=true}
end
if phase=='stop' then
    local function summary()
        local queued,cancelled=0,0
        for _,r in ipairs(aw.dispatchStats('dwarf_talk').topics) do
            queued=queued+r.last.pending
            cancelled=cancelled+(r.counts.cancelled or 0)
        end
        return queued,cancelled
    end
    local depth,old=summary()
    local s=t.status()
    assert(depth>0 and depth==s.queue and s.enabled)
    t.set_session_enabled(false)
    local left,cancelled=summary()
    local after=t.status()
    assert(not after.enabled and after.auto_start==s.auto_start and after.history==s.history)
    assert(after.queue==0 and left==0 and cancelled-old==depth)
    inspect('dwarf_talk','disabled')
    print('PASS session stop, cancellations, pending, journal',cancelled-old,left,after.history)
    return
end
if phase=='setup' then
    assert(#t.state.model.history==0 and #aw.dispatchStats().pending==0)
    -- A synthetic two-entry queue mirrors the final 5.7 seconds of a skill
    -- topic behind an ordinary chat after an interest was just delivered.
    local function replay(shared,block)
        local m=c.new{pacing='balanced'}
        m.history={{template_id='procedural-everyday-interest'}}
        m.last_emit=46000
        for i=1,2 do
            local key=i==1 and 'other' or 'procedural-everyday-practice'
            m.queue[i]={scene={kind='chat',key='pair'..i,participants={{id=2*i},{id=2*i+1}}},
                wall=0,pair='pair'..i,dispatch_id=i,message={kind='chat',template_id=key,
                    procedural=i==2 and {everyday={route='verse_pair'}} or nil}}
        end
        if shared then
            c.set_dispatch(m,{pick=function(...)return a:pickEvent(...)end,
                record=function(...)return a:recordEvent(...)end})
        end
        if block then m.cooldown[4]=54000 end
        local sent=assert(c.flush(m,54282))
        assert(not c.flush(m,54282) and not c.flush(m,62282))
        return sent.template_id
    end
    assert(replay(false)=='other')
    assert(replay(true)=='procedural-everyday-practice')
    assert(replay(true,true)=='other')
    local found
    for _,r in ipairs(aw.dispatchStats(a.id).topics)do
        if r.topic=='practice.verse_pair' then
            assert(r.counts.expired==1 and r.counts.delivered==1)
            assert(r.last_drop.reason=='deadline' and r.last_drop.blocked=='cooldown_unit')
            found=true
        end
    end
    assert(found and #t.state.model.history==0)
    inspect(a.id,'practice')
    local got={}
    b:provide('results',function()return got end)
    b:listen(a.id,'batch','receive',function(n,sender)
        assert(sender==a.id)
        got[#got+1]=n
    end)
    for i=1,3 do a:post('batch',i,{key='daily',mode='sum',priority=1}) end
    a:post('batch',7,{priority=3})
    a:post('batch',8,{priority=0})
    a:post('batch',9,{priority=2})
    assert(#got==0 and #aw.dispatchStats(a.id).pending==4)
    print('PASS synthetic local, shared and blocked outcomes, UI and four pending posts')
    return
end
assert(phase=='check' or phase=='journal')
if phase=='check' then
    local ok,got=a:call(b.id,'results')
    assert(ok and table.concat(got,',')=='7,9,6,8')
    assert(#aw.dispatchStats(a.id).pending==0)
    print('PASS posted order and merge',table.concat(got,','))
    a:clear();b:clear()
end
local s=t.status()
local h=s.anvilweave
assert(h.dispatch and h.dispatch_errors==0 and h.dispatch_reports>0)
assert(s.procedural_failures==0 and #aw.performance().failures==0)
local counts={}
local topics=aw.dispatchStats('dwarf_talk').topics
local total,pending=0,0
for _,r in ipairs(topics) do
    pending=pending+assert(r.last.pending)
    for k,n in pairs(r.counts) do counts[k]=(counts[k] or 0)+n;total=total+n end
    if r.topic:match('^practice') then
        print(r.topic,r.last.key,r.last.outcome,r.last.reason,r.last.age)
    end
end
assert(pending==s.queue and total==h.dispatch_reports and counts.queued==s.stats.queued and counts.delivered==s.stats.emitted)
assert(counts.queued==s.queue+counts.delivered+(counts.expired or 0)+(counts.dropped or 0)
    +(counts.failed or 0)+(counts.cancelled or 0))
inspect('dwarf_talk',topics[#topics].topic)
local key=t.state.store_key
local now=df.global.cur_year*403200+df.global.cur_year_tick
local journal=reqscript('internal/dwarf-talk/journal').journal
local rows=t.state.model.history
local encoded=assert(journal.pack(rows,key,now,{compact=true,unread={}}))
local back=assert(journal.restore(encoded,key,now+1200)).history
assert(#rows==#back)
for i,m in ipairs(rows) do
    assert(m.serial==back[i].serial and #m.turns==#back[i].turns)
    for j,line in ipairs(m.turns)do assert(line.text==back[i].turns[j].text)end
end
print('PASS history, decisions, reports, topics, pending',#rows,h.dispatch_queries,total,#topics,s.queue)
printall(counts)
