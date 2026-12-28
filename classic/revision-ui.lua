--@ module=true
-- Site journal viewer. All content is display-only and in memory. Never
-- decode unverified files, read the disk, or recompose layers while drawing.
local panel,deep,edge=0x1a242b,0x0d1419,0x364349
local gold,cream,muted,mint,alert=0xffcf72,0xf3ead7,0x9caeb4,0x76e2c3,0xff8977
local colors={added=mint,removed=alert,changed=gold}
local kinds={save={'保存前','Before save'},draft={'自动草稿','Auto draft'},manual={'手动备份','Manual'},
    restore={'恢复前','Before restore'},legacy={'上一份工程 .bak','Previous .bak'}}
local function tr(e,zh,en) return e.zh and zh or en end
local function version(id) return id==0 and '.bak' or '#'..id end

local labels={
    brightness={'亮度','Brightness'},contrast={'对比度','Contrast'},
    saturation={'饱和度','Saturation'},warmth={'色温','Warmth'},
    effect={'特效','Effect'},strength={'强度','Strength'},effects_disabled={'暂停特效','Bypass'},
    clip={'剪贴','Clip'},seam={'过渡','Edge'},rough={'自然边缘','Organic'},
    transition={'跨层','Transition'},blend={'混合','Blend'},opacity={'不透明度','Opacity'},
    visible={'显示','Visible'},locked={'锁定','Locked'},name={'名称','Name'},
    group={'分组','Group'},group_hidden={'隐藏组','Group hidden'},
    mask_inverted={'反转蒙版','Invert mask'},mask_disabled={'暂停蒙版','Bypass mask'}}
local values={normal='正常',multiply='正片叠底',overlay='叠加',screen='滤色',
    soft='柔和',grain='颗粒',height='高差',off='关闭',none='无',
    outline='描边',glow='发光',shadow='投影',emboss='浮雕'}
local function setting(e,param,side)
    local key=param.key
    local field=assert(labels[key])[e.zh and 1 or 2]
    local value=param[side]
    if value==nil then value='-'
    elseif type(value)=='boolean' then value=value and tr(e,'是','yes') or tr(e,'否','no')
    elseif e.zh and key~='name' then value=values[value] or value end
    return field..' '..value
end
local function list(c,button,center,x)
    local e=c.e
    c:text(x+28,118,tr(e,'分层工程备份','Project backups'),gold)
    c:text(x+260,118,tr(e,'本要塞    /    6 份记录 + 2 份自动草稿','This site    /    6 checkpoints + 2 drafts'),muted)
    if not e.recovery then
        if e.sliced then button(c,x+644,106,150,tr(e,'分区浏览','Regions'),'regions',nil,false,38,gold) end
        button(c,x+806,106,202,tr(e,'立即备份','Back up now'),'checkpoint',nil,false,38,mint)
    end
    for i,row in ipairs(e.copies) do
        local y=158+(i-1)*40
        local selected=e.selected==i
        local name=kinds[row.kind]
        button(c,x+28,y,984,'','copyRow',i,selected,35)
        c:text(x+45,y+10,row.seq>0 and '#'..row.seq or '---',selected and gold or muted)
        c:text(x+170,y+10,name and name[e.zh and 1 or 2] or tr(e,'文件损坏，已保留','Damaged file kept'),row.broken and alert or cream)
        if e.copyBase==i then c:text(x+390,y+10,tr(e,'对比基准','Baseline'),gold) end
        if row.layers then
            c:text(x+545,y+10,tr(e,'%d 层','%d layers'):format(row.layers),mint)
            c:text(x+720,y+10,tr(e,'%d 格可见手绘','%d visible tiles'):format(row.tiles),muted)
        end
    end
    if #e.copies==0 then
        local text=e.recovery and tr(e,'没有可用的备份。','No available backups.') or
            tr(e,'点击「立即备份」，保留当前所有图层。','Back up now to keep a copy of every layer.')
        center(c,x+40,280,960,60,text,muted)
    end
    local row=e.copies[e.selected]
    local pin=e.copies[e.copyBase]
    local compare=pin and e.selected~=e.copyBase and row and not row.broken
    local hint
    if e.confirm=='recover' then
        hint=tr(e,'先恢复到画室，按 Ctrl-S 保存后才更新主文件。','Restore to your canvas first. Ctrl-S saves it to the project file.')
    elseif pin then
        hint=tr(e,'基准 %s    /    选另一份备份查看差异。','Baseline %s    /    Select another backup to compare.'):format(version(pin.seq))
    else
        hint=tr(e,'停笔 15 秒后自动备份。选择一份可预览，设为基准后可对比两版。','Drafts after 15 idle seconds. Select a backup to preview. Set a baseline to compare two versions.')
    end
    c:text(x+28,530,hint,muted,984)
    if row and not row.broken then
        local caption=compare and tr(e,'对比两版','Compare') or tr(e,'预览备份','Preview')
        button(c,x+28,574,235,caption,'copyView',nil,false,46,mint)
        button(c,x+276,574,213,pin==row and tr(e,'取消基准','Clear baseline')
            or tr(e,'设为基准','Set baseline'),'copyPin',nil,pin==row,46)
        button(c,x+502,574,248,e.confirm=='recover' and tr(e,'确认恢复','Confirm restore')
            or tr(e,'恢复到画室','Restore to canvas'),'recover',nil,e.confirm=='recover',46)
    end
    button(c,x+763,574,249,e.recovery and tr(e,'退出','Exit') or tr(e,'返回画室','Back to canvas'),
        e.recovery and 'exit' or 'back',nil,false,46)
end

-- Preserve the 8:12 source ratio on a shared grid so missing cells retain
-- their positions. Thin colour markers remain visible on translucent art.
local function thumbnail(c,center,x,w,page,side)
    local y,h=272,236
    c:box(x,y,w,h,deep)
    if not page then
        center(c,x,y,w,h,tr(c.e,'没有手绘格','No painted tiles'),muted)
        return
    end
    local scale=math.min((w-16)/(page.w*2),(h-16)/(page.h*3),34)
    if scale>=1 then scale=math.floor(scale) end
    local sw,sh=scale*2,scale*3
    local left=x+(w-page.w*sw)/2
    local top=y+(h-page.h*sh)/2
    for _,cell in ipairs(page) do
        local u,v=left+(cell.x-page.x)*sw,top+(cell.y-page.y)*sh
        local art=cell[side]
        c:box(u,v,sw,sh,(cell.x+cell.y)%2==0 and 0x223037 or 0x2c3a40)
        if art then c:feature(u,v,sw,sh,'vault',0,art) end
        if cell.kind then
            c:box(u,v,math.min(sw,math.max(3,sw*0.33)),math.max(1,math.min(4,sh*0.15)),colors[cell.kind])
        end
    end
end
local function comparison(c,button,center,x,v)
    local e=c.e
    local layer=v.layers[v.plane]
    local page=layer.pages[v.page]
    c:text(x+28,116,v.compare and tr(e,'版本差异','Compare backups') or tr(e,'备份预览','Backup preview'),gold)
    if v.compare then
        c:text(x+216,116,tr(e,'合成图','Composite'),muted)
        local flat=v.layers[0]
        c:text(x+316,116,tr(e,'新增 %d','Added %d'):format(flat.added),mint)
        c:text(x+441,116,tr(e,'改动 %d','Changed %d'):format(flat.changed),gold)
        c:text(x+566,116,tr(e,'移除 %d','Removed %d'):format(flat.removed),alert)
        c:text(x+727,116,tr(e,'图层变化 %d    /    按层序比较','%d layers changed    /    by slot'):format(v.changedLayers),cream)
    else
        c:text(x+216,116,tr(e,'%s    /    %d 层    /    %d 格可见手绘','%s    /    %d layers    /    %d visible tiles')
            :format(version(v.target),v.depthB,v.layers[0].target),cream)
        c:text(x+696,116,tr(e,'点击图层可看原稿，含隐藏层。','Select a layer to see its source.'),muted)
    end
    button(c,x+28,152,128,tr(e,'合成图','Composite'),'copyLayer',0,v.plane==0,38)
    for i=1,#v.layers do
        local r=v.layers[i]
        local caption=tr(e,'图层 ','Layer ')..i..(r.different and ' *' or '')
        button(c,x+166+(i-1)*107,152,99,caption,'copyLayer',i,v.plane==i,38,r.different and gold or nil)
    end
    local detail
    if v.plane==0 then
        if v.compare then
            detail=tr(e,'房间配色 %d    /    基础设置 %d    /    画笔 %s    /    * 为有改动的图层',
                'Room styles %d    /    Base settings %d    /    Brush %s    /    * marks changed layers')
                :format(v.zones,v.base,v.brush and tr(e,'已改动','changed') or tr(e,'相同','same'))
        else detail=tr(e,'显示已保存的可见手绘。不同房间、楼层与屋顶分开预览。','Visible artwork, grouped by room, floor and roof.') end
    elseif v.compare then
        detail=tr(e,'本层原稿    /    新增 %d    改动 %d    移除 %d    /    蒙版 %d    设置 %d',
            'Source tiles    /    Added %d    Changed %d    Removed %d    /    Masks %d    Settings %d')
            :format(layer.added,layer.changed,layer.removed,layer.masks,layer.settings)
    else
        detail=tr(e,'本层原稿    /    不应用蒙版、调色与图层混合。','Source tiles    /    Before masking, adjustments and blending.')
    end
    c:text(x+28,207,detail,muted,984)
    local function pane(u,w,side,id,name,depth,count)
        local caption=version(id)..'    /    '
        if v.plane>depth then caption=caption..tr(e,'无此图层','Layer absent')
        else
            caption=caption..tr(e,'%d 格','%d tiles'):format(count)
            if layer.settings>0 then
                caption=caption..'    /    '..setting(e,layer.params[layer.setting],side)
            elseif name then caption=caption..'    /    '..name end
        end
        c:text(u,243,caption,side=='a' and cream or mint,w)
        thumbnail(c,center,u,w,page,side)
    end
    if v.compare then
        pane(x+28,484,'a',v.source,layer.nameA,v.depthA,layer.source)
        pane(x+528,484,'b',v.target,layer.nameB,v.depthB,layer.target)
    else pane(x+28,984,'b',v.target,layer.nameB,v.depthB,layer.target) end
    if page then
        local face=page.roof and tr(e,'屋顶','Roof') or tr(e,'平面','Plan')
        local info=('#%03d  L%d   %s   /   X%d  Y%d    %d x %d'):format(page.id,page.level,face,page.x,page.y,page.w,page.h)
        c:text(x+28,530,info,cream,620)
        if v.compare then c:text(x+668,530,tr(e,'本页 %d 格变化','%d changed tiles on this page'):format(page.diff),gold) end
    end
    if #layer.pages>1 then
        button(c,x+28,574,170,tr(e,'上一页','Previous'),'copyPage',-1,false,46)
        center(c,x+198,574,130,46,v.page..' / '..#layer.pages,cream)
        button(c,x+328,574,170,tr(e,'下一页','Next'),'copyPage',1,false,46)
    end
    if layer.settings>1 then
        local more=tr(e,'参数 %d/%d  >','Setting %d/%d  >'):format(layer.setting,layer.settings)
        button(c,x+514,574,160,more,'copyPage','settings',false,46)
    end
    button(c,x+690,574,322,tr(e,'返回备份列表','Back to backups'),'copyClose',nil,true,46)
end

function render(c,button,center)
    local x=(c.W-1040)//2
    c:box(x,91,1040,562,panel)
    if c.e.inspection then comparison(c,button,center,x,c.e.inspection)
    else list(c,button,center,x) end
end

