-- Only loaded when the player opens Repair plans. The input draft belongs
-- to Update preview and must survive comparing alternatives or a stale ID.
--@ module=true
local model=reqscript('internal/anvilweave/repair-plans')
local labels={
    recommended={'Recommended','READY',COLOR_LIGHTGREEN},
    alternative={'Alternative','IDLE',COLOR_WHITE},
    isolation={'Isolation preview','WARNING',COLOR_YELLOW},
    risk={'New issues','BLOCKED',COLOR_LIGHTRED},
}
local sources={candidate='Preview input',baseline='Baseline version',isolate='Removal preview'}

function draw(item,line)
    local r,p=item.plans,item.plan
    if item.failure then
        line(item.sub,item.failure,COLOR_LIGHTRED)
        return line('Ctrl-P returns to your preview. Check the version or clear the plan.')
    end
    if r.truncated then line('Search incomplete. Other plans may exist.',nil,COLOR_YELLOW) end
    if p then
        line(item.sub,nil,labels[p.status][3])
        line('Restored / new blocks',#p.restored..' / '..#p.blocked,#p.blocked>0 and COLOR_LIGHTRED or COLOR_WHITE)
        line('Optional loss / gain',#p.lost..' / '..#p.gained,#p.lost>0 and COLOR_YELLOW or COLOR_GREY)
        line('Still blocked in total',tostring(p.remaining))
        for _,s in ipairs(p.steps) do
            line(sources[s.source],s.id..'  '..s.before..' -> '..(s.after or '-'),
                s.after==false and COLOR_YELLOW or COLOR_WHITE)
        end
        if #p.blocked>0 then line('Newly blocked',table.concat(p.blocked,', '),COLOR_LIGHTRED) end
        if #p.lost>0 then line('Optional loss',table.concat(p.lost,', '),COLOR_YELLOW) end
        if #p.restored>0 then line('Restored',table.concat(p.restored,', '),COLOR_LIGHTGREEN) end
        if #p.gained>0 then line('Optional restored',table.concat(p.gained,', '),COLOR_LIGHTGREEN) end
        if r.plans[1].status~='recommended' then line('No loss-free plan to recommend.',nil,COLOR_YELLOW) end
        line('Uses current declarations only. No files are changed.',nil,COLOR_GREY)
        if #p.steps>#p.removed then line('Check release availability separately.',nil,COLOR_GREY) end
    else
        line(r.evaluated==0 and 'No candidates to compare.' or 'No recovery found among the tested changes.')
        line('Ctrl-P opens Update preview. Enter versions and press Ctrl-P to compare.',nil,COLOR_GREY)
    end
    if item.skipped then line('Manual removals were ignored.',nil,COLOR_GREY) end
    line('Plans tested',tostring(r.evaluated),COLOR_GREY)
    if r.omitted>0 then line('Other useful plans not shown',tostring(r.omitted),COLOR_GREY) end
end

local function row(item)
    local lines={}
    draw(item,function(k,v) lines[#lines+1]=v and k..'  '..v or k end)
    item.detail=table.concat(lines,'\n\n')
    return item
end

function content(draft)
    local candidates,skipped={},false
    for id,value in pairs(draft or {}) do
        if value==false then skipped=true else candidates[id]=value end
    end
    local r,code,who=model.report(next(candidates) and candidates or nil)
    if not r then
        local failure=code..(who and '  '..who or '')
        return {row{id='plans/error',title='AnvilWeave',sub='Check preview inputs',
            state='BLOCKED',failure=failure}},'Check preview inputs'
    end
    local items={}
    for i,p in ipairs(r.plans) do
        local ids,key={},{}
        for _,s in ipairs(p.steps) do
            ids[#ids+1]=s.id
            key[#key+1]=s.id..'='..(s.after or '-')
        end
        local status=labels[p.status]
        items[i]=row{id=table.concat(key,'/'),title=i..'. '..table.concat(ids,' + '),sub=status[1],
            state=status[2],action='Preview',search=p.status,plans=r,plan=p,skipped=skipped}
    end
    if #items==0 then
        items[1]=row{id='plans/summary',title='AnvilWeave',plans=r,skipped=skipped,
            sub=r.evaluated==0 and 'No candidates' or 'No recovery found'}
    end
    return items,('Plans %d   Blocked %d   Not shown %d'):format(#r.plans,r.blocked,r.omitted)
end
