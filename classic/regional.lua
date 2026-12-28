--@ module=true
-- A regional preview never becomes an editable document. Commit only
-- the selected interior onto a verified, complete canvas. Its neighbors
-- are read-only input to the compositor, not part of the paste.
local root='internal/anvilweave/ascii-v1/'
local vault=reqscript(root..'vault')
local folio=reqscript(root..'folio')
local layers=reqscript(root..'layers')
local work=reqscript(root..'workbench')
local function owns(id,key)
    local room,x,y=key:match('^(%d+:%d+):(%d+)x(%d+):')
    return room and folio.region(room,tonumber(x),tonumber(y))==id
end

-- Use existing map references for established planes so that earlier
-- undo records still work. Never replace room finishes or global settings.
function merge(e,doc,id)
    local target=e.layers
    local source=layers.open(doc)
    for _,plane in ipairs(source) do
        for _,map in ipairs{plane.tiles,plane.mask} do
            for k in pairs(map) do if not owns(id,k) then return nil,'invalid_backup' end end
        end
    end
    local rows={}
    if (e.inkCount or layers.count(e))==0 and not e.doc.stack and not e.doc.layers and #e.history==0 then
        rows[1]={e,'layers',source}
    else
        local area=folio.describe(id)
        if not area then return nil,'invalid_backup' end
        local interior={}
        for x=area.x,area.x+7 do for y=area.y,area.y+7 do
            local prefix=area.room..':'..x..'x'..y..':'
            interior[#interior+1]=prefix..'wall'
            interior[#interior+1]=prefix..'floor'
            interior[#interior+1]=prefix..'roof'
        end end
        local planes={table.unpack(target)}
        for i,p in ipairs(source) do
            local old=planes[i]
            if not old then planes[i]=p
            else
                local start=#rows
                for _,field in ipairs{'tiles','mask'} do
                    local a,b=old[field],p[field]
                    for k,v in pairs(b) do
                        if a[k]~=v then rows[#rows+1]={a,k,v} end
                    end
                    for _,k in ipairs(interior) do
                        if a[k] and not b[k] then rows[#rows+1]={a,k,nil} end
                    end
                end
                if #rows>start and old.locked then return nil,'locked_layer' end
            end
        end
        if #planes>#target then
            if not layers.valid_stack(planes) then return nil,'invalid_layer' end
            rows[#rows+1]={e,'layers',planes}
        end
    end
    local undo,why=work.apply(e,rows)
    if not undo then return nil,why end
    if e.layers~=target then undo.selection=e.layer end
    e:activate(math.min(#e.layers,e.layer))
    e:remember(undo,#undo==0 and 'unchanged' or 'region_restored')
    return true
end

local function show(e,r,i,check)
    local list=r.list
    if not list or #list==0 then return end
    local n=(i-1)%#list+1
    local page,why=vault.open_region(e.path,e.prev,r.layout,list[n].id,true,check,list.seq,r.src,list.token)
    r.n,r.page,r.reason,r.confirm=n,page,why,nil
end

function browse(e,layout,quick,mode,check)
    local room=e.s and e.s.id or e.priorityRoom
    local list,why=vault.regions(e.path,e.prev,layout,room,check,mode)
    if not mode and quick and not list and (why=='missing' or why=='project_changed') and e.prev then
        return browse(e,layout,quick,'saved',check)
    end
    if mode=='saved' and e.prev and not list and (why=='missing' or why=='project_changed') then
        -- Build the optional index once, on demand. No automatic rewrite of
        -- the artist's project, in particular after a failed or stale read.
        local stats,issue=vault.index_saved(e.path,e.prev,{layout=layout},check)
        if stats then list,why=vault.regions(e.path,e.prev,layout,room,check,mode)
        else why=issue end
    end
    local r={layout=layout,quick=quick,src=mode,list=list,n=1,reason=why,roof=e.roof}
    if list and #list>0 then
        local n=1
        if e.s and e.x and e.y then
            local id=folio.region(e.s.id,e.x,e.y)
            for i,v in ipairs(list) do if v.id==id then n=i;break end end
        end
        show(e,r,n,check)
    end
    e.region=r
end

local function locate(e,r)
    local p=r.page
    for i,s in ipairs(e.list) do
        if s.id==p.room then
            local msg=e.message
            e:select(i)
            e.x,e.y,e.roof=math.min(s.w-1,p.x+3),math.min(s.h-1,p.y+3),r.roof
            e.message=msg
            break
        end
    end
    e.page,e.region,e.resumeDraft,e.confirm='paint',nil,nil,nil
    e.inspection,e.selected,e.copies,e.detail=nil,nil,nil,nil
    if e.vault then e.vault.draft=nil end
end
function action(e,name,a)
    if name=='regions' and not e.region and e.doc and not e.swapDraft and not e.recovery then
        e:startTask('partition',function(check) browse(e,e.doc.layout,false,nil,check) end)
        return
    end
    local r=e.region
    if not r then return end
    if name~='regionUse' then r.confirm=nil end
    if name=='regionBack' then
        if r.quick then e:dismiss() else e.region=nil end
    elseif name=='regionFace' then r.roof,r.confirm=not r.roof,nil
    elseif name=='regionSource' then
        e:startTask('partition',function(check) browse(e,r.layout,r.quick,a,check) end)
    elseif name=='regionStep' and r.list and #r.list>0 then
        e:startTask('partition',function(check) show(e,r,r.n+a,check) end)
    elseif name=='regionUse' and r.page then
        if not r.confirm then r.confirm=true;return end
        r.confirm=nil
        e:startTask('partition',function(check)
            local ok,why,baseline
            if r.quick then
                baseline,why=e:openBaseline(r,check)
                if not baseline then r.reason=why;return end
            end
            if not (r.quick and r.src) then
                if baseline then baseline.planes=layers.open(baseline.doc,true) end
                layers.prepare_edit(baseline and baseline.planes or e.layers,check)
            end
            local data,issue=vault.recover_region(e.path,e.prev,r.layout,r.page.id,check,r.list.seq,r.src,r.page.token)
            if not data then r.reason=issue;return end
            if e.vault and not vault.unchanged(e.vault) or baseline and not vault.unchanged(baseline.vault) then
                r.reason='project_changed';return
            end
            if baseline then
                e.vault=baseline.vault
                e:installProject(r.layout,baseline.doc,baseline.prev,baseline.stats,baseline.planes)
            end
            if not r.src or not r.quick then
                ok,why=merge(e,data,r.page.id)
                if not ok then r.reason=why;return end
            end
            if e.scribe then e.scribe:cancel();e.scribe=nil end
            -- Keep the recovery generation intact while comparing or
            -- combining pages. Full periodic checkpoints still run.
            e.protectDraft=true
            locate(e,r)
        end)
    end
end

local bg,panel,edge=0x0e171f,0x19242d,0x445764
local gold,cream,muted,mint,alert=0xffcf72,0xf3ead7,0x9caeb4,0x76e2c3,0xff8977
local problems={
    missing={'这份工程还没有分区。','No regions in this source yet.'},
    project_changed={'工程已改变，请重新打开。','The project changed. Reopen it.'},
    locked_layer={'请先解锁目标图层。','Unlock the target layer first.'},
    too_many_tiles={'合并后将超过 4096 格，未更改画布。','Over 4096 positions. Canvas unchanged.'},
    invalid_layer={'图层分组不兼容。','These layer groups are incompatible.'},
    backup_mismatch={'布局已变，主稿有未匹配内容。请在普通画室核对。','Layout changed. Review unmatched work in the regular editor.'},
    backup_interrupted={'保存中断，请用普通画室恢复。','Resume the interrupted save in the regular editor.'},
}
function render(c,button,center)
    local e=c.e
    local r=e.region
    local p=r.page
    local x,y=(c.W-960)//2,(c.H-554)//2
    local function t(a,b) return e.zh and a or b end
    c:box(0,0,c.W,c.H,bg)
    c:box(x,y,960,554,panel)
    c:box(x,y,960,3,gold)
    c:text(x+36,y+34,t('要塞画室    /    分区浏览','Fortress Studio    /    Browse regions'),gold)
    button(c,x+616,y+21,146,t('恢复稿','Draft'),'regionSource',nil,not r.src,42)
    button(c,x+774,y+21,150,t('已保存','Saved project'),'regionSource','saved',r.src=='saved',42)
    local u,v=x+42,y+98
    local art={}
    for _,pair in ipairs(p and p.tiles or {}) do
        local i,j,face=pair[1]:match(':(%d+)x(%d+):(%a+)$')
        if (face=='roof')==(r.roof or false) then art[(tonumber(j)-p.y)*8+tonumber(i)-p.x]=pair[2] end
    end
    c:rim(u-2,v-2,260,388,edge)
    for j=0,7 do for i=0,7 do
        local left,top=u+i*32,v+j*48
        c:box(left,top,32,48,(i+j)%2==0 and bg or 0x24333d)
        if art[j*8+i] then c:feature(left,top,32,48,'vault',0,art[j*8+i]) end
    end end
    center(c,u,y+492,256,28,t('8 × 8    局部合成','8 x 8    Composite'),muted)
    local l=x+342
    local n=r.list and #r.list or 0
    local item=r.list and r.list[r.n]
    if item then
        local b,f=item.room:match('^(%d+):(%d+)$')
        c:text(l,y+106,t('建筑 %d    第 %d 层      X %d   Y %d','Building %d    Floor %d      X %d   Y %d'):format(b+1,f+1,item.x,item.y),cream)
        c:text(l,y+146,t('分区  %d / %d     读取 %d 页','Region  %d / %d     %d pages read'):format(r.n,n,p and p.pages or 0),mint)
        button(c,x+770,y+132,154,r.roof and t('切至墙地','Show interior') or t('切至屋顶','Show roof'),'regionFace',nil,false,40)
        for i,d in ipairs{-10,-1,1,10} do
            button(c,l+(i-1)*147,y+203,140,({'-10',t('上一块','Previous'),t('下一块','Next'),'+10'})[i],'regionStep',d,false,42)
        end
    end
    if r.reason or n==0 then
        local issue=problems[r.reason or 'missing']
        c:text(l,y+275,issue and issue[e.zh and 1 or 2] or t('此区未通过校验，可切换到其他分区。','Region check failed. Try another region.'),alert,580)
    elseif r.quick and r.src then
        c:text(l,y+275,t('按选中位置打开完整主工程。','Open the complete saved project at this position.'),cream)
    else
        c:text(l,y+275,t('替换选区内对应图层的墙地、屋顶与蒙版。','Replace matching layers in this area, including roof and masks.'),cream)
        c:text(l,y+312,t('沿用当前图层设置，边缘自动重算。Ctrl-Z 可撤销。','Keep current layer settings. Edges update. Ctrl-Z undoes.'),muted)
    end
    c:text(l,y+367,t('方向键切换分区    PageUp / PageDown 跳转十块','Arrows step    PageUp / PageDown skip ten'),muted)
    c:text(l,y+402,t('分区恢复稿会保留至 Ctrl-S 保存。','The recovery copy stays intact until Ctrl-S.'),mint)
    button(c,l,y+463,180,r.quick and t('退出   Esc','Exit   Esc') or t('返回   Esc','Back   Esc'),'regionBack',nil,false,48)
    if p then
        local label=r.quick and r.src and t('打开工程','Open project') or t('恢复这一区','Restore region')
        button(c,l+196,y+463,386,r.confirm and t('再次确认    Enter','Confirm    Enter') or label..'    Enter','regionUse',nil,true,48,r.confirm and gold or mint)
    end
end
