--@ module=true
local root='internal/anvilweave/ascii-v1/'
local easel=reqscript(root..'easel')
local work=reqscript(root..'workbench')
local brush=reqscript(root..'brush')
local layers=reqscript(root..'layers')
local onsite=reqscript(root..'onsite')
local shelf=reqscript(root..'shelf')
local mosaic=reqscript(root..'mosaic')
local studio_map,revisions,regions
local bg,panel,deep,edge=0x11181d,0x1a242b,0x0d1419,0x364349
local gold,cream,muted,mint,alert=0xffcf72,0xf3ead7,0x9caeb4,0x76e2c3,0xff8977
local zones={vault=gold,frost=0x90d8fc,grove=0x9fda89,ember=0xff9372}
local names={vault='赤金',frost='蓝银',grove='林绿',ember='黑铜',Bedroom='卧室',DiningHall='餐厅',
    Office='办公室',Dormitory='宿舍',Tomb='墓室',MeetingArea='集会区',Hospital='医院',
    Tavern='酒馆',Temple='神殿',Library='图书馆',Guildhall='公会大厅',Workshop='工坊',
    Furnace='熔炉',Stockpile='储藏区',Barracks='军营',Unknown='未指定'}
local info={
    saved_draft_warning={'主工程已保存，旧恢复稿未清理。请重新打开画室。','Project saved. Old draft retained. Reopen the studio.'},
    region_restored={'已合并分区。Ctrl-Z 撤销，Ctrl-S 保存。','Region merged. Ctrl-Z undoes, Ctrl-S saves.'},
    effect_hint={'仅影响所选图层。左侧预览落笔位置附近的合成结果。','Layer controls. Preview shows art near the last stroke.'},
    clip_base={'最下层需要作为底图。请先解除剪贴。','The bottom layer cannot be clipped. Release clipping first.'},
    invalid_effect={'参数超出范围。','Invalid layer settings.'},
    param_hint={'调整后可存入预设库，或把图案保存为 PNG。','Save the settings as a preset or export the art as a PNG.'},
    preset_hint={'选择空位保存当前笔刷。预设只存于本机。','Choose an empty slot for this local brush preset.'},
    preset_occupied={'可载入已有笔刷。移除需要再确认一次。','Load this preset or confirm removal.'},
    preset_confirm={'再次点击确认移除。','Click again to remove this preset.'},
    preset_saved={'已保存笔刷参数和素材。','Saved the recipe and source.'},
    preset_removed={'已移除预设。','Preset removed.'},
    pick_preset={'先选一个预设位置。','Choose a slot first.'},
    empty_source={'请选有可见像素的单格笔刷。','Select a visible brush tile.'},
    bad_brush={'画笔参数无效。','Invalid brush settings.'},
    preset_exists={'请选择空位，已有预设会保留。','Choose a free slot. Existing presets are kept.'},
    preset_changed={'预设文件已更新，请重新打开预设库。','Preset changed. Reopen the library.'},
    invalid_preset={'无法读取预设，请检查名称和内容。','Check the preset name and source.'},
    second_version={'再选一个版本进行比较。','Select a second version to compare.'},
    compare_hint={'导出增量后可用同一原版 ZIP 还原新版。','Use the matching original ZIP to rebuild an exported patch.'},
    delta_hint={'需要相同编号和原始版本包。','Use the same pack ID and original ZIP.'},
    no_deltas={'将增量包放入 dfhack-config 后重新打开。','Put patches in dfhack-config and reopen.'},
    invalid_compare={'请选择两个不同版本。','Choose two different versions.'},
    missing_delta={'请先导出增量包，或把对应文件放进 dfhack-config。','Export a patch first or place the matching patch in dfhack-config.'},
    invalid_delta={'增量文件无效或内容校验失败。','Invalid patch or integrity check failed.'},
    delta_base={'未找到匹配的原始版本包。','The exact original ZIP is missing.'},
    delta_conflict={'版本冲突，请核对本机原包。','Version conflict. Check the local ZIP.'},
    exportDelta_ok={'已导出增量','Patch exported'},
    applyDelta_ok={'已还原完整图包','ZIP rebuilt'},
    rollback_ok={'已将旧内容另存为新版本','Restored as new ZIP'},
    rollback_confirm={'再次点击确认另存。不会改变当前画布。','Confirm to create a new ZIP. The canvas stays unchanged.'},


    Mask={'蒙版画笔    拖动修改本层可见度，右键恢复。','Mask brush    Drag for visibility. Right-click restores.'},
    clear_mask={'再次点击清空以确认。','Click Clear again to confirm.'},
    mask_disabled={'请先在蒙版面板启用蒙版。','Enable this mask before painting.'},
    invalid_mask={'蒙版数据异常。','Invalid mask.'},
    Edge8={'八方向    拖动拼接，右键擦除并重连。','8-way    Drag to join. Right-click reconnects.'},
    edge8_size={'请用单格、4x4 或 8x6 图集。','Use one tile or a 4x4 or 8x6 atlas.'},
    edge8_empty={'需要至少一格可见图案。','Paint at least one visible tile.'},
    edge_hint={'右下角第 48 格留空。可在素材库重新导入。','Slot 48 stays empty. Reopen the PNG in your library.'},
    brush_saved={'已存入素材库','Saved to library'},
    recipe_hint={'点击色块改变颜色，交换起色和终色可反转渐变。','Pick both colors. Swap them to reverse the gradient.'},
    cover_hint={'点击图案、配色或画框，左侧预览会同步更新。','Select artwork, palette or frame to update the preview.'},
    history_hint={'只读取本机导出的同编号图包。','Only local exports with this pack ID are shown.'},
    upgrade_ready={'已生成新版本。请核对并执行发布前检查。','New version prepared. Review and run checks.'},
    invalid_cover={'请重新选择封面图案。','Choose valid cover art.'},
    no_history={'没有同编号的本机历史包，请先导出第一版。','No local history for this ID. Export the first release to begin.'},
    invalid_history={'历史包无法验证，请检查本机 ZIP。','Cannot verify a local ZIP. Check your exports.'},
    history_conflict={'本机历史版本冲突，请核对旧包。','Conflicting history. Check older exports.'},
    update_required={'请打开版本管理，从最新版本升级。','Open Versions and upgrade from the latest export.'},
    stale_update={'旧包或安装内容有变，请重新选择版本。','Previous export or installation changed. Reselect the version.'},
    version_not_newer={'显示版本和更新序号都需要提高。','Increase both version and update number.'},
    version_limit={'版本号已达上限。','Version limit reached.'},


    pose={'调整后点返回画室。只改变当前画笔，不修改原图。','Return to canvas when ready. Only the active brush changes.'},
    Edge={'拖动拼接同款边缘，右键擦除并重连。','Drag to join edges. Right-click to erase and reconnect.'},
    edge_size={'拼接请用单格，或 4x4 边缘图集。','Use a single tile or a 4x4 edge atlas.'},
    no_group={'请先为图层选择分组。','Select a group first.'},
    favorites={'本机收藏保存笔刷副本。点减号移出收藏。','Favorites store local copies. Click minus to remove.'},
    starred={'已收藏当前图案，可在其他要塞使用。','Favorite saved for all fortresses.'},
    unstarred={'已移出收藏，已画的图案不变。','Removed from favorites. Artwork unchanged.'},
    favorites_limit={'收藏上限为 128 项、合计 512 格。','Limit of 128 favorites and 512 tiles.'},
    favorites_invalid={'收藏文件无法读取。已保留原文件，仍可使用其他素材。','Favorites unavailable. Original file preserved.'},
    check_pack={'导出前请检查本机图包与工程。不会上传到 Steam。','Check your pack locally before export. No Steam upload.'},
    check_failed={'请修正后重新检查。','Correct and recheck.'},
    pack_created={'已保存到','Saved to'},
    pack_ready={'本地检查通过。导出时会再次核对。','Local checks passed. Export will check again.'},

    zoom={'滚轮缩放，方向键平移。点击 1x 回原图。','Scroll to zoom. Pan with arrows. Click 1x to reset.'},
    Pave={'拖动连续铺设。图案从落笔处对齐，自动裁切边缘。','Drag to tile. Pattern aligns to first press, edges are clipped.'},
    multi={'大笔刷可整块盖印、连续铺设或填充。单格编辑请点「单格」。','Stamp, tile or fill. Use Single for pixel edits.'},
    need_rect={'请先框选填满手绘的矩形，最大 8 x 8。','Copy a full rectangle of painted cells, up to 8 x 8.'},
    need_motif={'请先选大笔刷或框选制作。','Choose a large brush or copy a pattern first.'},
    grid_limit={'图案尺寸上限为 8 x 8 格。','Maximum motif size is 8 x 8.'},
    invalid_grid={'检查图片能否按指定宽高等分。','PNG dimensions must divide evenly into the grid.'},
    stamp_blocked={'图案超出可绘范围。换个位置，或改用连续铺设。','Stamp does not fit. Reposition or use Tile.'},
    layer_limit={'最多支持 8 个图层。','Maximum 8 layers.'},
    layer_edge={'图层已到边界。','Already at the edge.'},
    last_layer={'请至少保留一个图层。','Keep at least one layer.'},
    confirm_delete={'再次点击删除图层以确认。','Click Delete again to remove this layer.'},
    locked_layer={'图层已锁定，请先解锁。','Unlock this layer to edit it.'},
    rename={'输入名称或选择常用名称，按 Enter 确认，Esc 取消。','Type a name or choose a preset. Enter accepts. Esc cancels.'},
    invalid_name={'请输入 1 至 16 个可见字符。','Enter 1 to 16 visible characters.'},
    packs={'点击图包导入素材库。只读取贴图，不会启用或改写图包。','Click a pack to browse its art. Packs stay unchanged.'},
    pack_missing={'未找到有效图包，请刷新。','Pack unavailable. Refresh the list.'},
    import_pack={'已载入图包','Loaded pack'},
    inventory_limit={'目录超过 4096 项，请分批整理。','Limit 4096 directory entries.'},
    direct={'地图原位绘制。拖动画笔，右键擦除，Esc 回画室。','Draw on the map. Right-click erases. Esc returns to the canvas.'},
    layer={'只编辑当前图层。导出时合并可见图层。','Editing one layer. Export combines visible layers.'},
    hidden_layer={'当前图层不可见，请先显示并提高不透明度。','Show this layer and raise its opacity to edit.'},
    Drop={'点击右侧画笔或已有手绘图案中的一个像素取色。','Sample a pixel on the brush or a painted tile.'},
    sampled={'已取色','Sampled'},
    Replace={'先准备新画笔，再点当前图层中要替换的旧图案。','Select a painted tile to replace with the current brush.'},
    review={'只替换当前图层上相同表面的相同手绘。','Only identical art on matching surfaces in the active layer will change.'},
    replaced={'已替换格数','Tiles replaced'},
    shelf={'点选素材作为画笔。可将多张 PNG 放在 dfhack-config/aw-brushes/。','Pick a brush. Put PNGs in dfhack-config/aw-brushes/.'},
    chosen={'当前素材','Using'},
    shared={'分享包已生成','Share saved'},
    share_full={'分享包已达 99 份，请先整理目录。','All 99 share filenames are in use.'},
    ready={'拖动画笔盖印，右键擦除。右侧画布可逐像素修改图案。','Drag to paint. Right-click to erase. Edit pixels on the right.'},
    brush={'画笔已更新。点击墙面或地板即可盖印。','Brush updated. Click a wall or floor to stamp.'},
    zone={'已切换本层风格，保留局部手绘。','Room finish changed. Painted tiles retained.'},
    imported={'已导入 aw-brush.png，透明度已保留。','Imported aw-brush.png with alpha.'},
    tinted={'已按明暗自动换色，可撤销。','Remapped by luminance. Undo to restore.'},
    painted={'本次绘制格数','Painted cells'},copied={'已复制，点击目标左上角。贴片数','Click the destination corner. Copied tiles'},
    located={'已定位到选中的房间和楼层。','Selected room and storey.'},
    pickmap={'在地图上点选房间的地面或墙体。Esc 返回。','Click a wall or floor on the map. Esc to return.'},
    need_map={'请在要塞地图执行 aw-art pick 进行点选。','Run aw-art pick from the fortress map.'},
    overwrite_failed={'替换失败，请检查临时文件或备份。','Replacement failed. Check temporary files or backups.'},
    changed={'磁盘文件已变化，未覆盖。','File changed. Nothing overwritten.'},
    delete_failed={'删除失败，请检查权限。','Delete failed. Check permissions.'},
    map_blocked={'该位置受界面保护，请在地图中央点选。','Protected area. Choose a tile inside the map.'},
    no_room={'未命中已围合的建造房间。','No enclosed room on this tile.'},
    Paint={'在房间内拖动盖印。','Drag over the room to stamp.'},
    Pick={'点击已有的手绘格取样。','Click a hand-painted tile to sample it.'},
    Erase={'拖动清除手绘，恢复自动贴图。','Drag to restore original tiles.'},
    Fill={'点击填充连通且同材质的区域。','Fill a connected area with the same finish.'},
    Box={'拖出矩形复制其中的手绘。松开后可跨房间粘贴。','Drag a box to copy painted tiles. Paste in any room.'},
    Paste={'点击目标左上角粘贴。墙地类型必须一致。','Click the top-left destination. Surfaces must match.'},
    auto={'已按用途配色，新增楼层数','Room finishes matched by use'},
    unchanged={'没有更改。','No changes.'},undo={'已撤销。','Undone.'},redo={'已重做。','Redone.'},
    no_floor={'此房间没有更多楼层。','No further storey in this room.'},
    pick_tile={'请点选有手绘的格子。','Choose a tile with a custom finish.'},
    blocked={'门洞、共墙或房间外部无法绘制。','Door, shared wall or outside the room.'},
    empty_box={'选区内没有可复制的手绘图案。','No painted tiles selected.'},
    face_mismatch={'粘贴取消。请检查边界、共墙和表面类型。','Paste cancelled. Check the boundary, shared walls and surfaces.'},
    too_many_tiles={'本次操作会超过 4096 格。试试房间配色或缩小选区。','Over 4096 cells. Try a room finish or a smaller selection.'},
    project_too_large={'工程超过 32 MiB，请精简图层。','Over 32 MiB. Simplify the layer stack.'},
    rule_limit={'规则超出图包上限，请减少局部覆盖。','Too many rules. Reduce overrides.'},
    png_missing={'请将 PNG 放在 dfhack-config/aw-brush.png，再点导入。','Place a PNG at dfhack-config/aw-brush.png and import again.'},
    png_limit={'PNG 需在 8 MiB 和 2048 x 2048 以内。','PNG limit: 8 MiB and 2048 x 2048.'},
    invalid_png={'PNG 损坏或格式不支持，请使用静态 PNG。','Invalid or unsupported PNG. Use a static image.'},
    png_decode={'无法解码这张 PNG。','Cannot decode PNG.'},
    png_unavailable={'当前组件不支持 PNG 导入。','PNG import unavailable.'},
    files={'模板只保存装修过的房间。导出的 ZIP 不含 AW 核心。','Templates keep decorated rooms only. ZIP files contain no AW core.'},
    confirm_remove={'再次点击删除以确认。','Click Delete again to confirm.'},
    confirm_replace={'该文件已存在，再次点击同一按钮确认覆盖。','File exists. Click the same button again to replace.'},
    deleted={'模板已删除。','Template deleted.'},output={'已写入','Saved'},
    empty_template={'先给房间配色或绘制至少一格。','Paint a tile or select a finish first.'},
    missing={'这里没有模板。','No template in this slot.'},foreign_file={'无法确认文件来源，已保留原件。','Unrecognized file. Original kept.'},
    read_failed={'读取失败。','Could not read file.'},write_failed={'写入失败，请检查目录权限。','Write failed. Check the directory.'},
    invalid_template={'无效模板，未改动工程。','Invalid template. Project unchanged.'},
    job_cancelled={'已取消校验。','Check cancelled.'},
    job_failed={'校验中断，请重试。','Check interrupted. Try again.'},
    copy_pinned={'基准已选。另选一份备份，点击对比。','Select a second backup and click Compare.'},
    copy_preview={'仅预览，不会修改画稿。','Read-only preview. Your canvas is unchanged.'},
    checkpoint_ok={'已备份工程','Project backed up'},
    need_recovery={'当前工程无法打开，请选择一份备份。','Cannot open project. Choose a backup.'},
    backup_hint={'按编号从新到旧排列。点选记录，再恢复。','Newest first. Select a copy, then restore.'},
    choose_copy={'选择恢复前请核对图层数量。','Check the layer count before restoring.'},
    confirm_recover={'再次点击确认。当前画布会先备份。','Click again to confirm. Your current work will be kept.'},
    recovered={'已恢复到画室。确认无误后按 Ctrl-S 保存。','Restored to canvas. Review, then press Ctrl-S to save.'},
    draft_failed={'自动草稿未写入。请立即手动备份。','Auto draft failed. Back up now.'},
    invalid_backup={'备份校验失败，原件已保留。','Invalid backup. Original kept.'},
    backup_failed={'备份未能写入，已停止保存。','Could not back up. Save stopped.'},
    backup_changed={'备份已变更，请重新打开列表。','Backup changed. Reopen the list.'},
    backup_full={'没有安全可用的备份位。请检查本地文件。','No safe backup slots. Check local files.'},
    backup_interrupted={'发现未完成的写入，已保留文件。','Interrupted write. Files kept.'},
    backup_mismatch={'房间已改变，无法完整恢复。','Layout changed. Cannot restore all tiles.'},
    invalid_project={'当前工程数据不完整。','Invalid project.'},
    project_changed={'磁盘工程已更改，请重新打开。','Project changed. Please reopen.'},
    preview_failed={'工程已保存，预览失败。','Project saved. Preview failed.'},
    watch_failed={'预览已启动，无法跟随扩建。','Preview started without auto-follow.'},
}
local function tr(e,zh,en) return e.zh and zh or en end
local function title(e,name) return e.zh and names[name] or name end
local function status(e)
    if e.paintJob then
        return tr(e,'正在合成 %d / %d　可继续绘制','Drawing %d / %d   You can keep painting'):format(e.paintJob.index,e.paintJob.total)
    end
    local key=e.message
    if key=='restored' and type(e.detail)=='table' then
        return tr(e,'已恢复 %d 项，跳过 %d 项。保存前请检查。','Restored %d items, skipped %d. Review before saving.'):format(e.detail.moved,e.detail.skipped)
    elseif key=='loaded' then
        local s=e.summary
        return tr(e,'新增 %d 层配色、%d 格手绘，冲突 %d，未匹配 %d，跳过 %d。',
            'Added %d finishes, %d tiles. Conflicts %d, unmatched %d, skipped %d.'):format(
            s.zones,s.tiles,s.ambiguous,s.unmatched,s.skipped)
    end
    local t=info[key]
    local label=t and t[e.zh and 1 or 2] or tr(e,'操作未完成','Action failed')..' / '..tostring(key)
    if e.detail and type(e.detail)~='table' then label=label..'  '..tostring(e.detail) end
    return label
end
local function center(c,x,y,w,h,str,color)
    c:text(x+math.max(0,(w-c:width(str))//2),y+(h-16)//2,str,color,w)
end
-- Recycle hit boxes only within this screen. Reset nil arguments and
-- remove trailing boxes when moving to a page with fewer controls.
local function hit(e,x,y,w,h,op,a)
    local i=e.hitCount+1
    local box=e.hitPool[i]
    if not box then box={};e.hitPool[i]=box end
    box.x,box.y,box.w,box.h,box.op,box.a=x,y,w,h,op,a
    e.hitCount=i
end
local function button(c,x,y,w,str,op,a,on,h,custom)
    h=h or 32
    local e=c.e
    local hover=c.mx and c.mx>=x and c.my>=y and c.mx<x+w and c.my<y+h
    local tone=custom or gold
    local fill=on and 0x40362a or hover and 0x34444e or 0x243039
    c:box(x,y,w,h,fill)
    c:rim(x,y,w,h,(on or hover) and tone or edge,1)
    if on then c:box(x,y+h-3,w,3,tone) end
    center(c,x,y,w,h,str,(on or hover or custom) and tone or cream)
    hit(e,x,y,w,h,op,a)
end
local function head(c)
    local e=c.e
    c:box(0,0,c.W,c.H,bg)
    c:box(0,0,c.W,60,panel)
    c:box(0,0,c.W,2,gold)
    c:box(0,59,c.W,1,edge)
    for i,v in ipairs{'...#....#..','.....#.....','...........','###########','.#########.','....###....','....###....','..#######..'} do
        for x=1,#v do if v:sub(x,x)=='#' then c:box(14+x*4,10+i*4,4,4,i<4 and gold or cream) end end
    end
    c:text(76,14,'ANVILWEAVE',gold)
    c:text(76,34,tr(e,'要塞画室','Fortress Studio'),cream)
    if not e.doc or e.inspection or e.recovery or e.pending then return end
    local x=c.W-538
    if e.page=='paint' then
        button(c,x-398,15,126,tr(e,'制作图包','Build pack'),'maker',nil,false,32,gold)
        button(c,x-264,15,132,tr(e,'地图上画','Draw on map'),'direct',nil,false,32,mint)
    end
    button(c,x-124,15,116,tr(e,'一键分享','Share ZIP'),'share',nil,false,32,gold)
    if e.page~='paint' then button(c,x,15,122,tr(e,'返回画室','Back to canvas'),'back')
    else button(c,x,15,122,tr(e,'地图点选','Pick on map'),'pickmap',nil,false,32,mint) end
    button(c,x+130,15,112,tr(e,'模板与导出','Library / ZIP'),'files',nil,e.page=='files')
    button(c,x+250,15,66,e.zh and 'EN' or '中文','lang')
    button(c,x+324,15,126,tr(e,'保存并预览','Save & preview'),'apply',nil,true)
    button(c,x+458,15,62,tr(e,'退出','Exit'),'exit',nil,false,32,alert)
end
local function library(c)
    local e=c.e
    local x=(c.W-1040)//2
    c:box(x,94,1040,554,panel)
    c:rim(x,94,1040,554,edge)
    c:text(x+28,122,tr(e,'装修模板','Room templates'),gold)
    c:text(x+413,122,tr(e,'独立图包','Standalone pack'),gold)
    c:text(x+760,122,tr(e,'目录   dfhack-config/','Folder   dfhack-config/'),muted)
    for i,v in ipairs(e.files) do
        local y=154+(i-1)*46
        local selected=i==e.file
        button(c,x+26,y,60,('%02d'):format(i),'slot',i,selected,38)
        c:text(x+108,y+11,v.template and ('aw-template-%02d.json'):format(i) or tr(e,'空位','Empty'),v.template and cream or muted)
        c:text(x+414,y+11,('aw_decor_%02d.zip'):format(i),v.zip and mint or muted)
        if selected then c:text(x+810,y+11,tr(e,'当前选择','Selected'),gold) end
        hit(e,x+88,y,930,38,'slot',i)
    end
    for i,row in ipairs{{'保存模板','Save template','save'},{'套用模板','Apply template','load'},
        {'删除模板','Delete template','remove'},{'导出图包 ZIP','Export pack ZIP','export'}} do
        local op=row[3]
        local cap=e.confirm==op and tr(e,'确认','Confirm') or tr(e,row[1],row[2])
        button(c,x+26+(i-1)*249,540,237,cap,op,nil,e.confirm==op,40,op=='remove' and alert or op=='export' and mint)
    end
    button(c,x+785,594,227,tr(e,'制作图包与检查','Build and check pack'),'maker',nil,false,36,mint)
    button(c,x+26,594,237,tr(e,'工程备份  Ctrl-B','Backups  Ctrl-B'),'backups',nil,false,36,mint)
    c:text(x+278,605,tr(e,'模板保留已有编辑，备份包含所有图层。','Templates keep edits. Backups include all layers.'),muted)
end
local function rooms(c)
    local e=c.e
    local h=c.H-377
    c:box(14,76,208,h,panel)
    c:text(28,92,tr(e,'房间 / 楼层','Rooms / Floors'),gold)
    c:text(158,92,tostring(#e.list),muted)
    local rows=(h-108)//38
    local first=math.max(1,math.min(#e.list-rows+1,e.n-rows//2))
    for i=first,math.min(#e.list,first+rows-1) do
        local p=e.list[i]
        local y=126+(i-first)*38
        local on=i==e.n
        if on then c:box(18,y,200,36,0x41372c);c:box(18,y,3,36,gold) end
        local nm=p.use=='Unknown' and (p.w..' x '..p.h) or title(e,p.use)
        c:text(29,y+10,('%03d L%d'):format(p.i,p.j),on and gold or muted)
        c:text(98,y+10,nm,zones[e.zones[p.id]] or (on and gold or cream),112)
        hit(e,18,y,200,36,'jump',i)
    end
    button(c,27,76+h-47,84,'<','room',-1)
    button(c,124,76+h-47,84,'>','room',1)
    local y=h+88
    c:box(14,y,208,214,panel)
    button(c,26,y+7,60,tr(e,'图层','Layers'),'manage',nil,false,27,gold)
    local current=e.layers[e.layer]
    button(c,91,y+7,60,tr(e,'蒙版','Mask'),'masks',nil,e.tool=='Mask',27,mint)
    button(c,156,y+7,54,current.visible and tr(e,'隐藏','Hide') or tr(e,'显示','Show'),'visible',nil,false,27,mint)
    local last=math.min(#e.layers,math.max(3,e.layer+1))
    for i=last,math.max(1,last-2),-1 do
        local row=y+41+(last-i)*39
        local p=e.layers[i]
        local name=p.name or tr(e,({'底图','装饰','细节'})[i] or '图层',({'Base','Decor','Detail'})[i] or 'Layer')
        local cut=utf8.offset(name,6)
        if cut then name=name:sub(1,cut-1) end
        local label=p.group_hidden and tr(e,'组隐藏','Group off') or p.locked and 'L' or p.visible and p.opacity..'%' or tr(e,'隐藏','Off')
        button(c,26,row,184,('%d  %s  %s'):format(i,name,label),'layer',i,i==e.layer,34,not p.visible and muted or nil)
    end
    button(c,26,y+166,42,'-','opacity',-10)
    center(c,68,y+166,100,32,tr(e,'不透明度','Opacity'),cream)
    button(c,168,y+166,42,'+','opacity',10)
end
-- This runs once per wall, and for every visible cell in roof view.
-- Don't allocate an upvalue-capturing closure for each cell.
local function flag(s,roof,u,v,k)
    local ch=work.cell(s,u,v)
    return (ch=='#' or ch=='+' or roof and ch=='o') and k or 0
end
local function mask(s,x,y,roof)
    return flag(s,roof,x,y-1,1)+flag(s,roof,x+1,y,2)
        +flag(s,roof,x,y+1,4)+flag(s,roof,x-1,y,8)
end
local tools={{'Paint','画笔'},{'Pick','取样'},{'Erase','擦除'},{'Fill','填充'},{'Box','框选'},{'Paste','粘贴'}}
local function living(c)
    local e=c.e
    local s=e.s
    local l,r=236,c.W-288
    local w=r-l
    local z=e.zones[s.id] or 'vault'
    local titleText=('#%03d   %s   /   %d x %d'):format(s.i,title(e,s.use),s.w,s.h)
    c:text(l+4,87,titleText,cream,w-438)
    button(c,r-430,78,106,tr(e,'选区制笔','Use box'),'motif')
    button(c,r-318,78,116,tr(e,'批量替换','Replace...'),'tool','Replace',e.tool=='Replace')
    button(c,r-194,78,34,'-','floor',-1)
    c:text(r-148,86,'L'..s.j,gold)
    button(c,r-120,78,34,'+','floor',1)
    button(c,r-78,78,78,e.roof and tr(e,'屋顶','Roof') or tr(e,'平面','Plan'),'face',nil,e.roof)
    local step=(w+6)//8
    for i,t in ipairs(tools) do button(c,l+(i-1)*step,126,step-6,tr(e,t[2],t[1]),'tool',t[1],e.tool==t[1]) end
    button(c,l+6*step,126,step-6,tr(e,'撤销','Undo'),'undo')
    button(c,l+7*step,126,step-6,tr(e,'重做','Redo'),'redo')
    local top,bottom=175,c.H-147
    c:box(l,top,w,bottom-top,deep)
    c:rim(l,top,w,bottom-top,edge)
    local sx=math.min(64,math.max(8,math.floor(math.min((w-30)/s.w,(bottom-top-30)/s.h*2/3))))
    local sy=math.floor(sx*1.5)
    local cw,ch=math.min(s.w,(w-30)//sx),math.min(s.h,(bottom-top-30)//sy)
    local left=math.max(0,math.min(s.w-cw,e.x-cw//2))
    local start=math.max(0,math.min(s.h-ch,e.y-ch//2))
    if e.drag and e.drag.kind=='tile' and e.board then left,start=e.board.left,e.board.top end
    local ox,oy=l+(w-cw*sx)//2,top+(bottom-top-ch*sy)//2
    e.board={x=ox,y=oy,sx=sx,sy=sy,left=left,top=start,w=cw*sx,h=ch*sy}
    for j=0,ch-1 do for i=0,cw-1 do
        local x,y=left+i,start+j
        local a,b=ox+i*sx,oy+j*sy
        local chx=work.cell(s,x,y)
        if chx=='+' then
            c:box(a,b,sx,sy,0x49392a)
            center(c,a,b,sx,sy,'+',gold)
        elseif chx~='.' then
            local k=work.lookup(e,x,y)
            local idx=e.roof and 16+mask(s,x,y,true) or chx=='o' and 32 or mask(s,x,y,false)
            local art=e:previewArt(k)
            c:feature(a,b,sx,sy,z,idx,art,k and 255 or 118)
            if sx>=20 then c:rim(a,b,sx,sy,0x121920,1) end
            if art then c:box(a+1,b+1,math.min(6,sx-2),3,mint) end
            if e.tool=='Mask' and e.layers[e.layer].mask[k] then
                c:box(a+1,b+sy-5,sx-2,3,gold)
            end
        end
        local d=e.drag
        if d and d.op=='Box' and d.kind=='tile' and x>=math.min(d.a,d.x) and x<=math.max(d.a,d.x)
            and y>=math.min(d.b,d.y) and y<=math.max(d.b,d.y) then c:box(a,b,sx,sy,mint,98) end
        if c.mx and c.mx>=a and c.my>=b and c.mx<a+sx and c.my<b+sy then c:rim(a,b,sx,sy,mint,2)
        elseif x==e.x and y==e.y then c:rim(a,b,sx,sy,gold,2) end
    end end
    local base=bottom+14
    local pitch=(w+4)//6
    for i,name in ipairs(brush.themes) do
        button(c,l+(i-1)*pitch,base,pitch-5,title(e,name),'zone',name,e.zones[s.id]==name,36,zones[name])
    end
    button(c,l+4*pitch,base,pitch-5,tr(e,'默认','Default'),'zone',nil,false,36)
    button(c,l+5*pitch,base,pitch-5,tr(e,'按用途','Auto match'),'auto',nil,false,36,mint)
end
local colors={0xffdb77,0xe65c53,0x75dfff,0x96d083,0xfff0da,0x30405c,0x986445,0x262539,0x14191d}
local function palette(c)
    local e=c.e
    local l=c.W-274
    c:box(l,76,260,c.H-151,panel)
    c:text(l+16,92,tr(e,'像素画笔','Pixel brush'),gold)
    local active=e.color==0 and string.unpack('>I4',e.custom) or nil
    if active then c:box(l+122,91,18,18,active>>8);c:rim(l+122,91,18,18,cream,1) end
    button(c,l+148,84,98,tr(e,'吸管取色','Eyedropper'),'tool','Drop',e.tool=='Drop')
    local d=math.min(21,math.floor((c.H-520)/12))
    local start=l+130-4*d
    local top=130
    c:rim(start-2,top-2,8*d+4,12*d+4,edge)
    for y=0,11 do for x=0,7 do
        c:box(start+x*d,top+y*d,d,d,(x+y)%2==0 and 0x27323b or 0x46535a)
    end end
    if e.motif then
        mosaic.draw(c,e.motif,l+18,top,224,12*d)
        c:text(l+14,top-1,e.motif.w..'x'..e.motif.h,cream)
        button(c,l+14,top+d*12+20,108,tr(e,'单格','Single'),'single')
        button(c,l+132,top+d*12+20,112,tr(e,'连续铺设','Tile'),'tool','Pave',e.tool=='Pave')
        e.inkpad=nil
    else
    c:ink(start,top,8*d,12*d)
    for x=1,7 do c:box(start+x*d,top,1,d*12,deep,74) end
    for y=1,11 do c:box(start,top+y*d,d*8,1,deep,74) end
    e.inkpad={x=start,y=top,w=d*8,h=d*12,sx=d,sy=d}
    if c.mx and c.mx>=start and c.my>=top and c.mx<start+8*d and c.my<top+12*d then
        c:rim(start+((c.mx-start)//d)*d,top+((c.my-top)//d)*d,d,d,cream,2)
    end
    end
    local bar=top+d*12+20
    if not e.motif then for i,color in ipairs(colors) do
        local x=l+15+(i-1)*26
        c:box(x,bar,20,22,color)
        if i==9 then center(c,x,bar,20,22,'X',cream) end
        if i==e.color then c:rim(x-3,bar-3,26,28,cream,2) end
        hit(e,x,bar,20,22,'color',i)
    end
    end
    button(c,l+14,bar+42,108,tr(e,'清空','Blank'),'blank')
    button(c,l+135,bar+42,108,tr(e,'重置','Reset'),'reset')
    button(c,l+14,bar+84,230,tr(e,'渐变与纹理','Gradients / textures'),'mix',nil,false,32,mint)
    for i,name in ipairs(brush.themes) do
        button(c,l+14+(i-1)*59,bar+124,54,title(e,name),'tint',name,false,30,zones[name])
    end
    button(c,l+14,bar+165,108,tr(e,'导入 PNG','Import PNG'),'import',nil,false,36)
    button(c,l+132,bar+165,112,tr(e,'素材库','PNG library'),'shelf',nil,false,36,mint)
    button(c,l+14,bar+210,108,tr(e,'旋转镜像','Transform'),'transform',nil,false,33,gold)
    button(c,l+132,bar+210,112,tr(e,'四向拼接','4-way'),'tool','Edge',e.tool=='Edge',33)
    button(c,l+14,bar+251,230,tr(e,'八向拼接与自动补全','8-way / complete atlas'),'join',nil,e.tool=='Edge8',33,mint)
end
local function sheet(c)
    local e=c.e
    local p=e.shelf
    local l=(c.W-1040)//2
    c:text(l+4,89,tr(e,'PNG 素材库','Brush library')..'   /   '..p.total,gold)
    c:text(l+214,89,p.saved and tr(e,'我的收藏','My favorites') or p.pack or 'dfhack-config/aw-brushes/',muted,286)
    local search=e.typing=='search' and e.draft or p.query
    if e.typing=='search' then search=search..'_' end
    button(c,l,167,434,search~='' and search or tr(e,'搜索名称、编号或尺寸   Ctrl-F','Search name, index or size   Ctrl-F'),'field','search',e.typing=='search',32,mint)
    button(c,l+442,167,91,tr(e,'搜索','Search'),'find')
    button(c,l+541,167,85,tr(e,'清除','Clear'),'clearSearch')
    button(c,l+640,167,164,tr(e,'收藏夹  ','Favorites  ')..(e.stars and #e.stars.list or '-'),'favorites',nil,p.saved,32,gold)
    c:text(l+826,176,tr(e,'+ 收藏     - 移除','+ Save    - Remove'),muted)
    button(c,l+504,81,166,tr(e,'导入工坊图包','Workshop packs'),'packs',nil,false,32,mint)
    local tags={'全部','墙与屋顶','地面','植被','装饰','其他','多格'}
    for i,tag in ipairs(shelf.categories) do
        local name=tr(e,tags[i],tag)..' '..p.counts[tag]
        button(c,l+(i-1)*130,125,124,name,'category',tag,p.category==tag)
    end
    button(c,l+910,125,130,tr(e,'本地 PNG','Local PNG'),'local',nil,false,32,mint)
    button(c,l+682,81,112,tr(e,'刷新','Refresh'),'shelf',p.page)
    button(c,l+818,81,52,'<','shelf',p.page-1)
    center(c,l+870,81,118,32,p.page..' / '..p.pages,cream)
    button(c,l+988,81,52,'>','shelf',p.page+1)
    if #p.items==0 then
        center(c,l,270,1040,40,(p.saved or p.query~='' or p.pack or p.category~='all') and tr(e,'此分类下暂无图案。','No matches in this category.') or tr(e,'把 PNG 放入上方目录，然后点刷新。','Add PNGs to the folder above and press Refresh.'),cream)
    end
    for i,item in ipairs(p.items) do
        local x,y=l+(i-1)%4*264,209+(i-1)//4*161
        local hover=c.mx and c.mx>=x and c.my>=y and c.mx<x+248 and c.my<y+154
        c:box(x,y,248,154,hover and 0x293841 or panel)
        c:rim(x,y,248,154,hover and mint or edge,1)
        if item.raw then
            for py=0,11 do for px=0,7 do
                c:box(x+88+px*9,y+9+py*9,9,9,(px+py)%2==0 and 0x27323b or 0x364349)
            end end
            if item.cells and item.w*item.h>1 then
                item.motif=item.motif or mosaic.fromItem(item)
                mosaic.draw(c,item.motif,x+36,y+9,166,108)
            else c:feature(x+88,y+9,72,108,'vault',0,brush.encode(item.raw)) end
            if item.w*item.h>1 then c:text(x+8,y+8,item.w..'x'..item.h,gold) end
            button(c,x+207,y+8,33,item.starred and '-' or '+','star',i,item.starred,31,gold)
        else center(c,x,y+46,248,44,tr(e,'无法读取','Unavailable'),alert) end
        center(c,x+12,y+119,224,32,item.name,item.raw and cream or muted)
        hit(e,x,y,248,154,'use',i)
    end
end
local function review(c)
    local e=c.e
    local l=(c.W-720)//2
    local n=#e:replacements()
    c:box(l,133,720,479,panel)
    c:rim(l,133,720,479,edge,1)
    center(c,l,161,720,32,tr(e,'批量替换  /  图层 ','Replace  /  Layer ')..e.layer,gold)
    c:feature(l+172,218,96,144,'vault',0,e.tiles[e.replaceKey])
    center(c,l+268,242,184,96,'---->',muted)
    c:ink(l+452,218,96,144)
    button(c,l+146,395,208,tr(e,'当前房间本层','This room floor'),'scope',false,not e.whole,40)
    button(c,l+364,395,208,tr(e,'整座要塞','Entire fortress'),'scope',true,e.whole,40)
    center(c,l,460,720,32,tr(e,'预计替换 ','Tiles to replace   ')..n..tr(e,' 格，可整批撤销。','   /   Undo as one step.'),cream)
    button(c,l+146,526,208,tr(e,'取消','Cancel'),'back',nil,false,42)
    button(c,l+364,526,208,tr(e,'确认替换','Replace all'),'commit',nil,true,42)
end
local function direct(c)
    local e=c.e
    studio_map=studio_map or reqscript('anvilweave-ascii')
    local valid=onsite.draw(c,studio_map.studioViewport(e))
    c:box(0,0,c.W,90,bg)
    c:box(0,89,c.W,1,gold)
    if e.motif then mosaic.draw(c,e.motif,12,12,54,60)
    else c:ink(20,12,40,60) end
    c:text(78,17,tr(e,'地图上画','Map paint'),gold)
    c:text(78,51,tr(e,'图层 ','Layer ')..e.layer,muted)
    for i,t in ipairs{{'Paint','画笔'},{'Erase','擦除'},{'Pick','取样'}} do
        button(c,181+(i-1)*91,12,83,tr(e,t[2],t[1]),'tool',t[1],e.tool==t[1])
    end
    button(c,477,12,80,tr(e,'撤销','Undo'),'undo')
    button(c,565,12,80,tr(e,'重做','Redo'),'redo')
    button(c,662,12,50,'-','zoom',-1)
    button(c,720,12,64,e.zoom and e.zoom.scale..'x' or '1x','zoom',0,e.zoom~=nil)
    button(c,792,12,50,'+','zoom',1)
    for i=1,#e.layers do
        button(c,c.W-24-43*(#e.layers-i+1),50,37,tostring(i),'layer',i,e.layer==i,31)
    end
    if e.motif then button(c,662,50,112,tr(e,'连续铺设','Tile'),'tool','Pave',e.tool=='Pave',31) end
    button(c,c.W-294,12,128,tr(e,'返回画室','Back to canvas'),'back',nil,false,32,mint)
    button(c,c.W-158,12,138,tr(e,'保存并预览','Save & preview'),'apply',nil,true)
    button(c,448,50,67,tr(e,'蒙版','Mask'),'tool','Mask',e.tool=='Mask',31)
    button(c,522,50,62,tr(e,'四向','4-way'),'tool','Edge',e.tool=='Edge',31)
    button(c,591,50,62,tr(e,'八向','8-way'),'tool','Edge8',e.tool=='Edge8',31)
    c:text(181,56,valid and status(e) or tr(e,'地图不可用，Esc 返回画室。','Map unavailable. Esc to return.'),cream,260)
end
local function manage(c)
    local e=c.e
    local x=(c.W-1024)//2
    c:box(x,96,568,546,panel)
    c:text(x+24,121,tr(e,'图层顺序   /   顶部优先','Layers   /   Top first'),gold)
    c:text(x+486,121,#e.layers..' / 8',muted)
    for i=#e.layers,1,-1 do
        local l=e.layers[i]
        local y=162+(#e.layers-i)*58
        button(c,x+16,y,536,'','layer',i,e.layer==i,50)
        c:text(x+36,y+16,('%02d'):format(i),gold)
        local name=l.name or tr(e,({'底图','装饰','细节'})[i] or '新图层',({'Base','Decor','Detail'})[i] or 'Layer')
        c:text(x+76,y+16,name,cream,167)
        local label=({normal='',multiply='M',screen='S',overlay='O'})[l.blend or 'normal']
        c:text(x+247,y+16,(l.group and 'G'..l.group or '  ')..'  '..label,gold)
        c:text(x+368,y+16,l.visible and not l.group_hidden and l.opacity..'%' or tr(e,'隐藏','Off'),l.visible and mint or muted)
        if l.locked then c:text(x+463,y+16,tr(e,'锁定','Locked'),gold) end
    end
    x=x+590
    local current=e.layers[e.layer]
    c:box(x,96,434,546,panel)
    if e.rename then
        c:text(x+24,122,tr(e,'图层名称','Layer name'),gold)
        c:box(x+24,159,386,49,deep)
        c:text(x+40,175,e.rename..'_',cream)
        for i,key in ipairs({'地砖','墙体','花纹','屋顶','光影','标志','绿植','地毯'}) do
            local name=tr(e,key,({'Tiles','Walls','Details','Roof','Light','Crest','Plants','Rug'})[i])
            button(c,x+24+(i-1)%2*198,230+(i-1)//2*51,188,name,'label',name,false,41)
        end
        button(c,x+24,480,386,tr(e,'确定名称','Apply name'),'confirmname',nil,true,44)
    else
        c:text(x+24,122,tr(e,'当前图层  /  ','Selected layer  /  ')..e.layer,gold)
        button(c,x+222,107,188,tr(e,'调色与材质','Color and edges'),'effects',nil,false,39,mint)
        for i,a in ipairs{{'新建图层','Add','add'},{'复制图层','Duplicate','duplicate'},
            {'上移','Move up','up'},{'下移','Move down','down'}} do
            button(c,x+24+(i-1)%2*198,157+(i-1)//2*56,188,tr(e,a[1],a[2]),'stack',a[3],false,44)
        end
        button(c,x+24,269,188,tr(e,'重命名','Rename'),'rename',nil,false,44)
        button(c,x+222,269,188,current.locked and tr(e,'解锁','Unlock') or tr(e,'锁定','Lock'),'locked',nil,current.locked,44)
        button(c,x+24,325,188,current.visible and tr(e,'隐藏','Hide') or tr(e,'显示','Show'),'visible',nil,false,44)
        button(c,x+222,325,188,e.deletePending and tr(e,'确认删除','Confirm delete') or tr(e,'删除图层','Delete'),'stack','delete',false,44,alert)
        button(c,x+24,382,54,'-','opacity',-10)
        center(c,x+78,382,274,32,tr(e,'不透明度  ','Opacity  ')..current.opacity..'%',cream)
        button(c,x+356,382,54,'+','opacity',10)
        for i,k in ipairs{'normal','multiply','screen','overlay'} do
            local caption=tr(e,({'正常','正片叠底','滤色','叠加'})[i],({'Normal','Multiply','Screen','Overlay'})[i])
            button(c,x+24+(i-1)*98,426,92,caption,'blend',k,(current.blend or 'normal')==k,34)
        end
        for i=0,4 do
            button(c,x+24+i*48,472,43,i==0 and tr(e,'无组','Off') or 'G'..i,'group',i,(current.group or 0)==i,32)
        end
        button(c,x+270,472,140,current.group_hidden and tr(e,'显示整组','Show group') or tr(e,'隐藏整组','Hide group'),'groupVisible',nil,current.group_hidden,32,mint)
        button(c,x+24,516,188,tr(e,'撤销','Undo'),'undo')
        button(c,x+222,516,188,tr(e,'重做','Redo'),'redo')
    end
    button(c,x+24,566,188,tr(e,'图层蒙版','Layer mask'),'masks',nil,false,46,mint)
    button(c,x+222,566,188,tr(e,'返回绘制','Return to paint'),'back',nil,true,46)
end
local function packs(c)
    local e=c.e
    local x=(c.W-1024)//2
    local last=math.max(1,(#e.packs+8)//9)
    c:text(x+6,101,tr(e,'工坊与本地图包','Workshop and local packs')..'   /   '..#e.packs,gold)
    button(c,x+475,92,152,tr(e,'本地 PNG','Local PNG'),'local',nil,false,32,mint)
    button(c,x+638,92,116,tr(e,'刷新','Refresh'),'packs')
    button(c,x+776,92,60,'<','packPage',math.max(1,e.packPage-1))
    center(c,x+836,92,128,32,e.packPage..' / '..last,cream)
    button(c,x+964,92,60,'>','packPage',math.min(last,e.packPage+1))
    local sources={workshop=tr(e,'创意工坊','Workshop'),installed=tr(e,'已安装','Installed'),mods=tr(e,'本地','Local')}
    for i=1,9 do
        local item=e.packs[(e.packPage-1)*9+i]
        if not item then break end
        local y=145+(i-1)*58
        button(c,x,y,1024,'','pack',item.id,false,51)
        c:text(x+24,y+17,sources[item.source],item.source=='workshop' and gold or muted)
        c:text(x+184,y+17,item.id,cream,498)
        c:text(x+689,y+17,item.count..tr(e,' 个图案',' stamps'),muted,148)
        c:text(x+844,y+17,tr(e,'导入素材库','Import brushes'),mint)
    end
    if #e.packs==0 then
        center(c,x,278,1024,50,tr(e,'未发现兼容图包。请先让游戏加载订阅的 AW 图包。','No packs found. Load your subscribed AW packs first.'),muted)
    end
end

local function transform(c)
    local e=c.e
    local x=(c.W-1024)//2
    local a,h,v=mosaic.pose(e)
    c:box(x,96,498,546,panel)
    c:text(x+26,124,tr(e,'画笔预览','Preview'),gold)
    c:text(x+356,124,e.motif and e.motif.w..' x '..e.motif.h or '1 x 1',mint)
    for j=0,17 do for i=0,17 do
        c:box(x+33+i*24,171+j*24,24,24,(i+j)%2==0 and 0x27323b or 0x35434b)
    end end
    if e.motif then mosaic.draw(c,e.motif,x+33,171,432,432)
    else c:ink(x+105,171,288,432) end
    x=x+520
    c:box(x,96,504,546,panel)
    c:text(x+28,126,tr(e,'旋转画笔','Rotation'),gold)
    c:text(x+386,126,('%03d'):format(a)..tr(e,' 度',' deg'),mint)
    for i,n in ipairs{-90,-15,-1,1,15,90} do
        button(c,x+28+75*(i-1),171,69,('%+d'):format(n),'rotate',n,false,42)
    end
    c:text(x+28,253,tr(e,'镜像','Mirror'),gold)
    button(c,x+28,290,218,tr(e,'左右镜像','Horizontal'),'mirror','flipx',h,40)
    button(c,x+256,290,218,tr(e,'上下镜像','Vertical'),'mirror','flipy',v,40)
    button(c,x+28,358,446,tr(e,'还原初始方向','Reset orientation'),'mirror','reset',false,38)
    c:text(x+28,428,tr(e,'每次变换使用原始像素，按 Esc 返回画室。','Resampled from the original. Esc returns to canvas.'),muted)
    button(c,x+28,479,218,tr(e,'撤销','Undo'),'undo')
    button(c,x+256,479,218,tr(e,'重做','Redo'),'redo')
    button(c,x+28,553,446,tr(e,'用这支画笔继续绘制','Paint with this brush'),'back',nil,true,48)
end
local issues={
    invalid_id={'编号需以小写字母开头，仅用 a-z、数字、-、_。','Start with a-z. Use lowercase letters, digits, - or _.'},
    invalid_name={'请检查名称，避免方括号或控制字符。','Check title, brackets and control characters.'},
    invalid_version={'显示版本示例 1.0.0','Use a version such as 1.0.0.'},
    invalid_numeric_version={'更新序号请输入正整数。','Use a positive integer for updates.'},
    empty_template={'请先给房间选配色或画一格。','Paint a tile or choose a room finish first.'},
    missing_pin={'房间缺少定位标记，请重新扫描。','Rescan the fortress to restore room markers.'},
    rule_limit={'请减少不同手绘格或配色。','Reduce the number of different tiles or finishes.'},
    duplicate_id={'已有同编号图包，请更换编号。','Choose a free ID. This one already exists.'},
    inventory_unavailable={'无法核对图包目录，请检查目录。','Cannot inspect the pack directory.'},
    share_full={'该编号的导出位置已满，请先整理。','No more free export slots for this ID.'},
}
local function maker(c)
    local e=c.e
    local x=(c.W-1064)//2
    local r=e.report
    c:box(x,91,492,565,panel)
    c:text(x+24,119,tr(e,'独立图包   /   当前工程','Standalone pack   /   Current project'),gold)
    for i,a in ipairs{{'id','图包编号','Pack ID'},{'title','图包名称','Title'},{'version','显示版本','Display version'},{'numeric','更新序号','Update number'}} do
        local y=169+(i-1)*97
        local active=e.typing==a[1]
        c:text(x+24,y,tr(e,a[2],a[3]),muted)
        local value=active and e.draft or e.meta[a[1]]
        if c:width(value)>410 then
            local tail=utf8.offset(value,-1)
            while tail>1 and c:width(value:sub(utf8.offset(value,-1,tail)))<=376 do tail=utf8.offset(value,-1,tail) end
            value='...'..value:sub(tail)
        end
        button(c,x+24,y+27,444,value..(active and '_' or ''),'field',a[1],active,41,active and mint)
    end
    c:text(x+24,566,tr(e,'点字段后输入新内容，Enter 确认，Esc 取消。','Click a field to replace. Enter accepts, Esc cancels.'),muted)
    button(c,x+24,593,214,tr(e,'编辑封面','Edit cover'),'cover',nil,false,40,mint)
    button(c,x+250,593,218,tr(e,'版本管理','Versions'),'history',nil,false,40,gold)
    x=x+516
    c:box(x,91,548,565,panel)
    c:text(x+26,119,tr(e,'发布前检查   /   仅本机','Preflight   /   Local only'),gold)
    local label=not r and tr(e,'尚未检查','Not checked') or e.packFile and tr(e,'已导出','Exported')
        or r.ready and tr(e,'检查通过','Ready') or tr(e,'需要修改','Needs changes')
    c:text(x+26,170,label,r and (r.ready and mint or alert) or cream)
    if r and r.issue then
        local issue=issues[r.issue] or info[r.issue]
        c:text(x+26,205,issue and issue[e.zh and 1 or 2] or r.issue,alert,498)
    else
        c:text(x+26,205,tr(e,'核对编号冲突、版本、图集和安装文件。','Checks IDs, versions, atlas and installation files.'),muted)
    end
    local valid=r and r.ready
    c:text(x+26,255,valid and tr(e,'%d 条规则     %d 格手绘     %d 处配色','%d rules     %d tiles     %d room finishes'):format(r.rules,r.tiles,r.zones)
        or tr(e,'作品会合并所有可见层。','Visible layers are flattened.'),cream)
    c:text(x+26,294,'aw-ascii.txt     tiles.png     info.txt     preview.png',mint)
    c:text(x+26,341,valid and ('ZIP   %.1f KiB'):format(r.bytes/1024) or 'dfhack-config/',gold)
    c:text(x+26,374,e.packFile or valid and r.filename or tr(e,'按空闲序号保存，保留以前的版本。','Existing files are kept. A free number is used.'),cream,500)
    local source=e.meta.update
    c:text(x+26,432,source and (tr(e,'升级自 ','Update from ')..source.version..(source.file_id and '   Steam '..source.file_id or ''))
        or tr(e,'装修按原房间定位。跨要塞请用一键分享。','Room markers are site-specific. Share ZIP for reuse.'),source and gold or muted,498)
    c:text(x+26,464,tr(e,'发布前请确认素材授权。此处只导出文件。','Confirm art permissions before sharing. No upload.'),muted)
    button(c,x+26,553,223,tr(e,'发布前检查','Run checks'),'preflight',nil,not valid,50)
    if valid then button(c,x+263,553,257,tr(e,'导出工坊包 ZIP','Export workshop ZIP'),'build',nil,true,50,mint)
    else center(c,x+263,553,257,50,tr(e,'通过后可导出','Export after checks'),muted) end
end
local function board(c,x,y,n)
    for j=0,15 do for i=0,15 do
        c:box(x+i*n,y+j*n,n,n,(i+j)%2==0 and 0x283640 or 0x34454f)
    end end
    c:rim(x-1,y-1,n*16+2,n*16+2,edge)
end
local function newPanel(c,name,hint)
    local x=(c.W-1064)//2
    c:box(x,91,448,565,panel)
    c:box(x+464,91,600,565,panel)
    c:text(x+32,122,name,gold,390)
    board(c,x+32,176,24)
    center(c,x+24,578,400,48,hint,muted)
    return x,x+488
end
local function mix(c)
    local e=c.e
    local o=e.recipe
    local x,r=newPanel(c,tr(e,'画笔工坊','Brush workshop'),
        ('%d x %d px    /    %d x %d'):format(o.size*8,o.size*12,o.size,o.size))
    if e.sample then mosaic.draw(c,e.sample,x+32,176,384,384) end
    local texture=o.style~='east' and o.style~='south' and o.style~='diagonal' and o.style~='radial'
    c:text(r,122,tr(e,'渐变与纹理','Gradient and texture'),gold)
    for i,k in ipairs{'east','south','diagonal','radial','brick','stone','grain','weave'} do
        local name=tr(e,({'水平','垂直','斜向','径向','砖墙','石板','木纹','织物'})[i],
            ({'Horizontal','Vertical','Diagonal','Radial','Brick','Stone','Wood','Weave'})[i])
        button(c,r+(i-1)%4*140,157+(i-1)//4*45,132,name,'style',k,o.style==k,36)
    end
    if o.style=='extend' then
        c:text(r,296,tr(e,'正在使用手绘扩展。选上方图案可切换回生成画笔。','Extended art. Choose a style above to switch back.'),mint)
        button(c,r,362,550,tr(e,'调整扩展尺寸、变化和重复度','Adjust size, seed and variation'),'params',nil,false,45)
    else
    for j,k in ipairs{'first','last'} do
        local y=261+(j-1)*44
        c:text(r,y+7,j==1 and tr(e,'起色','Start') or tr(e,'终色','End'),cream)
        for i=1,e.custom and 10 or 9 do
            local v=i==10 and 0 or i
            local a=r+60+(i-1)*40
            local color=colors[v] or string.unpack('>I4',e.custom)>>8
            c:box(a,y,30,29,color)
            if i==9 then center(c,a,y,30,29,'X',cream) end
            if i==10 then center(c,a,y,30,29,'+',cream) end
            if (i==10 and e.custom==o[k]) or i==9 and o[k]:byte(4)==0
                or i<9 and string.unpack('>I4',o[k])==color*256+255 then c:rim(a-3,y-3,36,35,cream,2) end
            hit(e,a,y,30,29,k,v)
        end
    end
    button(c,r+472,261,78,tr(e,'交换','Swap'),'swap',nil,false,73)
    c:text(r,355,tr(e,'X 透明色     在画室取色后可使用吸管颜色','X transparent   Use the eyedropper on the canvas to add a color'),muted)
    c:text(r,407,tr(e,'画笔尺寸','Size'),cream)
    for i=1,4 do button(c,r+90+(i-1)*65,397,59,i..'x'..i,'size',i,o.size==i,36) end
    if not e.motif or o.stencil then button(c,r+362,397,188,tr(e,'沿用笔刷轮廓','Use stencil'),'stencil',nil,o.stencil~=nil,36,mint) end
    if texture then
        c:text(r,462,tr(e,'疏密','Density'),cream)
        for i,n in ipairs{2,4,6} do
            button(c,r+90+(i-1)*76,452,70,tostring(n),'density',n,n==o.density,36)
        end
        button(c,r+340,452,46,'-','variant',-1,false,36)
        center(c,r+388,452,112,36,tr(e,'变化 ','Seed ')..o.seed,cream)
        button(c,r+504,452,46,'+','variant',1,false,36)
    else
        c:text(r,462,tr(e,'渐变覆盖整支画笔。试试用透明色生成渐隐蒙版。','Fade to transparency to make an alpha mask.'),muted)
    end
    end
    button(c,r,509,178,tr(e,'自定义参数','Settings'),'params',nil,false,36)
    button(c,r+186,509,178,tr(e,'手绘扩展','Extend first tile'),'expandArt',nil,o.style=='extend',36,mint)
    button(c,r+372,509,178,tr(e,'预设库','Presets'),'presets',nil,false,36)
    button(c,r,565,257,tr(e,'存入素材库','Save PNG'),'saveMix',nil,false,51,mint)
    button(c,r+274,565,276,tr(e,'使用画笔','Use brush'),'useMix',nil,true,51)
end
local function join(c)
    local e=c.e
    local set=e.joints
    local x,r=newPanel(c,tr(e,'八方向智能拼接','Eight-way joins'),
        tr(e,'自动补齐 %d 格   /   47 种连接','%d generated   /   47 connections'):format(set.filled))
    mosaic.draw(c,set.atlas,x+32,176,384,384)
    c:text(r,122,tr(e,'连接预览','Corner preview'),gold)
    -- The same normalized masks as a painted 3x3 ring, a notch and a turn.
    local shape={'1110111','1010110','1110100'}
    local function hit(x,y) return x>0 and shape[y] and shape[y]:sub(x,x)=='1' end
    for j=1,3 do for i=1,7 do
        if hit(i,j) then
            local bits=0
            for n,d in ipairs{{0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}} do
                if hit(i+d[1],j+d[2]) then bits=bits|(1<<(n-1)) end
            end
            c:feature(r+51+(i-1)*64,165+(j-1)*96,64,96,'vault',0,set[bits])
        end
    end end
    c:text(r,484,tr(e,'单格或 4x4、8x6 图集均可。保留已有手绘，补全空格。','Single tile, 4x4 or 8x6. Missing tiles are filled.'),cream)
    c:text(r,519,tr(e,'拖动连线，右键擦除。相邻内角与外角会同步更新。','Drag to join. Erase with right-click to reconnect corners.'),muted)
    button(c,r,565,257,tr(e,'保存 8x6 图集','Save 8x6 PNG'),'saveEdges',nil,false,51,mint)
    button(c,r+274,565,276,tr(e,'开始拼接','Paint joins'),'useEdges',nil,true,51)
end
local function masks(c)
    local e=c.e
    local l=e.layers[e.layer]
    local count=layers.maskCount(l)
    local x=(c.W-1000)//2
    c:box(x,91,1000,565,panel)
    c:text(x+36,127,tr(e,'图层蒙版    /    图层 ','Layer mask    /    Layer ')..e.layer,gold)
    c:text(x+390,127,tr(e,'已画 %d 格','%d masked tiles'):format(count),mint)
    button(c,x+593,116,165,l.mask_disabled and tr(e,'启用','Enable') or tr(e,'暂停','Disable'),'maskToggle',nil,l.mask_disabled,38)
    button(c,x+771,116,190,tr(e,'反相整层','Invert layer'),'maskInvert',nil,l.mask_inverted,38)
    c:text(x+36,196,tr(e,'选择画笔，回到画室拖动。灰度决定可见度，右键恢复单格。','Choose a mask brush, then drag. Brightness controls visibility. Right-click restores a cell.'),cream)
    for i,a in ipairs{0,64,128,192,255} do
        local col=x+36+187*(i-1)
        c:box(col,239,175,76,a*0x010101)
        local n=math.floor((l.mask_inverted and 255-a or a)*100/255+.5)
        button(c,col,317,175,('%d%%'):format(n),'maskInk',a,e.maskSource==a,38)
    end
    if not e.motif then
        button(c,x+36,381,450,tr(e,'取当前笔刷的透明度','Use brush alpha'),'maskInk','alpha',e.maskSource=='alpha',42)
        button(c,x+503,381,456,tr(e,'取当前笔刷的明暗','Use brush brightness'),'maskInk','luma',e.maskSource=='luma',42)
    else center(c,x+36,381,923,42,tr(e,'切换到单格画笔可用图案蒙版。','Switch to a single tile to use a patterned mask.'),muted) end
    c:text(x+36,469,l.mask_inverted and tr(e,'已反相，未画蒙版的位置隐藏。','Inverted. Untouched positions are hidden.')
        or tr(e,'未画蒙版的位置完全显示。使用渐变笔刷可以柔和过渡。','Untouched positions stay visible. Try a gradient as a soft mask.'),mint)
    button(c,x+36,548,158,tr(e,'撤销','Undo'),'undo',nil,false,48)
    button(c,x+205,548,158,tr(e,'重做','Redo'),'redo',nil,false,48)
    button(c,x+408,548,240,e.confirm=='maskClear' and tr(e,'确认清空','Confirm clear') or tr(e,'清空本层蒙版','Clear mask'),'maskClear',nil,false,48,alert)
    button(c,x+671,548,288,tr(e,'返回画室','Back to canvas'),'back',nil,false,48)
end
local function cover(c)
    local e=c.e
    local o=e.meta.cover
    local x,r=newPanel(c,tr(e,'工坊封面预览','Workshop cover'), 'preview.png    /    288 x 288 px')
    if e.coverTiles then mosaic.draw(c,e.coverTiles,x+32,176,384,384) end
    c:text(r,124,tr(e,'图案来源','Artwork'),gold)
    button(c,r,161,266,tr(e,'自动取样','Project sampler'),'coverArt','auto',not o.stamp,43)
    button(c,r+279,161,270,tr(e,'当前笔刷首格','First brush tile'),'coverArt','current',o.stamp~=nil,43)
    c:text(r,236,tr(e,'配色','Palette'),gold)
    button(c,r,272,103,tr(e,'自动','Auto'),'coverTheme',nil,not o.theme,40)
    for i,k in ipairs(brush.themes) do
        button(c,r+111*i,272,103,title(e,k),'coverTheme',k,o.theme==k,40,zones[k])
    end
    c:text(r,344,tr(e,'图案缩放','Pattern scale'),gold)
    for i=1,6 do button(c,r+(i-1)*93,379,84,i..'x','coverZoom',i,(o.zoom or 1)==i,39) end
    button(c,r,454,195,tr(e,'装饰画框','Frame'),'coverFrame',nil,o.frame~=false,43,mint)
    button(c,r+211,454,338,tr(e,'居中显示单个图案','Center one emblem'),'coverCenter',nil,o.center,43,mint)
    c:text(r,522,tr(e,'要换自绘图案，先在画室选择笔刷。','Select a brush on the canvas to change artwork.'),cream)
    button(c,r,565,550,tr(e,'完成并返回制包','Done and return to pack'),'maker',nil,true,51)
end
local function history(c)
    local e=c.e
    local x=(c.W-1056)//2
    local rows=e.versions or {}
    local pg=e.versionPage
    c:box(x,91,1056,565,panel)
    c:text(x+32,124,tr(e,'本机版本    /    ','Local versions    /    ')..e.meta.id,gold,760)
    if pg>1 then button(c,x+851,111,70,'<','versionPage',pg-1) end
    if #rows>pg*5 then button(c,x+934,111,70,'>','versionPage',pg+1) end
    for i=(pg-1)*5+1,math.min(pg*5,#rows) do
        local row=rows[i]
        local y=167+(i-1)%5*48
        button(c,x+30,y,994,'','selectVersion',row.numeric,e.previous==row.numeric,42)
        c:text(x+45,y+13,'#'..row.numeric,muted)
        c:text(x+160,y+13,row.version,i==1 and mint or gold,160)
        c:text(x+343,y+13,row.title,cream,420)
        c:text(x+774,y+13,row.file_id and 'Steam '..row.file_id or tr(e,'本地','Local'),muted,240)
    end
    if #rows==0 then
        local err=info[e.historyError or 'no_history']
        center(c,x+35,248,980,48,err and err[e.zh and 1 or 2] or status(e),cream)
    else
        c:text(x+34,437,tr(e,'点选两行对比差异，或从最新版升版。','Select two rows to compare, or upgrade from the latest.'),cream)
        for i,k in ipairs{'patch','minor','major'} do
            button(c,x+32+(i-1)*335,483,320,tr(e,({'修订 +1','次版本 +1','主版本 +1'})[i],
                ({'Patch +1','Minor +1','Major +1'})[i]),'upgrade',k,false,45,i==1 and mint or nil)
        end
    end
    button(c,x+32,565,320,tr(e,'返回制包','Return to pack'),'maker',nil,false,51)
    button(c,x+367,565,320,tr(e,'本机增量包','Local patches'),'deltas',nil,false,51)
    if #rows>=2 then button(c,x+702,565,320,tr(e,'对比最近两版','Compare latest two'),'compare',nil,false,51,mint) end
end

local function stepper(c,x,y,label,op,value,step,bottom,top)
    c:text(x,y+9,label,cream,172)
    local pitch=194
    c:box(x+175,y+14,pitch,6,deep)
    c:box(x+175,y+14,math.floor(pitch*(value-bottom)/(top-bottom)),6,mint)
    button(c,x+385,y,42,'-',op,-step)
    center(c,x+427,y,80,32,tostring(value),cream)
    button(c,x+507,y,42,'+',op,step)
end
local function effects(c)
    local e=c.e
    local l=e.layers[e.layer]
    local w,h=6,4
    local ax=math.max(0,math.min(e.s.w-w,e.x-w//2))
    local ay=math.max(0,math.min(e.s.h-h,e.y-h//2))
    local x,r=newPanel(c,tr(e,'图层效果   /   ','Layer effects   /   ')..e.layer,'')
    local found=false
    for j=0,h-1 do for i=0,w-1 do
        local k=work.lookup(e,ax+i,ay+j)
        local raw=k and l.tiles[k]
        local art
        if e.showRaw then art=raw else art=e:previewArt(k) end
        if raw then found=true end
        if art then c:feature(x+32+i*64,176+j*96,64,96,'vault',0,art) end
    end end
    if not found then
        c:box(x+32,176,384,384,deep)
        local sample=brush.encode(e.stamp)
        c:feature(x+168,197,112,168,'vault',0,e.showRaw and sample or layers.preview(l,sample))
        center(c,x+37,409,374,48,tr(e,'此处无手绘，使用笔刷预览调色。','No art here. Showing brush colors.'),muted)
    end
    button(c,x+32,584,175,e.showRaw and tr(e,'显示合成','Composite') or tr(e,'查看本层原图','Original layer'),'original',nil,e.showRaw,40)
    button(c,x+222,584,194,tr(e,'返回图层','Layers'),'manage',nil,false,40)
    c:text(r,119,tr(e,'保留原图','Color adjustments'),gold)
    button(c,r+231,108,151,l.effects_disabled and tr(e,'启用调色特效','Enable FX') or tr(e,'暂停调色特效','Bypass FX'),'effects_enabled',nil,l.effects_disabled,34)
    button(c,r+390,108,159,tr(e,'重置调色特效','Reset FX'),'effects_reset',nil,false,34)
    for i,k in ipairs{'brightness','contrast','saturation','warmth'} do
        stepper(c,r,157+(i-1)*41,tr(e,({'亮度','对比度','饱和度','色温'})[i],({'Brightness','Contrast','Saturation','Warmth'})[i]),k,l[k] or 0,10,-100,100)
    end
    for i,k in ipairs{'none','outline','shadow','glow','emboss'} do
        local caption=tr(e,({'无特效','描边','投影','发光','浮雕'})[i],({'None','Outline','Shadow','Glow','Emboss'})[i])
        button(c,r+(i-1)*111,331,105,caption,'effect',k,(l.effect or 'none')==k,36)
    end
    stepper(c,r,383,tr(e,'特效强度','FX strength'),'strength',l.strength or 100,10,0,100)
    c:text(r,446,tr(e,'材质过渡','Material edges'),gold)
    for i=0,3 do
        button(c,r+145+72*i,436,66,i==0 and tr(e,'关闭','Off') or i..' px','seam',i,(l.seam or 0)==i)
    end
    button(c,r+437,436,112,tr(e,'自然边缘','Organic'),'rough',nil,l.rough,32,mint)
    button(c,r,494,205,tr(e,'向下剪贴','Clip to layer below'),'clip',nil,l.clip,39,mint)
    c:text(r+217,505,tr(e,'只显示在下方底层的不透明区域。','Uses the base layer alpha.'),muted,332)
    c:text(r,549,tr(e,'跨层过渡','Layer edges'),gold)
    for i,v in ipairs{'off','soft','grain','height'} do
        button(c,r+124+(i-1)*107,539,101,tr(e,({'关闭','柔和','颗粒','高差'})[i],({'Off','Soft','Grain','Height'})[i]),
            'transition',v,(l.transition or 'off')==v,34,mint)
    end
    button(c,r,584,130,tr(e,'撤销','Undo'),'undo',nil,false,40)
    button(c,r+140,584,130,tr(e,'重做','Redo'),'redo',nil,false,40)
    button(c,r+280,584,269,tr(e,'返回绘制','Paint'),'back',nil,true,40)
end
local function params(c)
    local e=c.e
    local o=e.recipe
    local extend=o.style=='extend'
    local x,r=newPanel(c,extend and tr(e,'手绘扩展','Extend artwork') or tr(e,'自定义画笔','Custom brush'),
        ('%d x %d px    /    %d x %d'):format(o.size*8,o.size*12,o.size,o.size))
    if e.sample then mosaic.draw(c,e.sample,x+32,176,384,384) end
    c:text(r,117,tr(e,'画笔参数','Brush settings'),gold)
    button(c,r+205,107,164,tr(e,'重置参数','Reset settings'),'defaults')
    button(c,r+380,107,169,tr(e,'预设库','Presets'),'presets',nil,false,32,mint)
    stepper(c,r,163,tr(e,'亮度','Brightness'),'adj_bias',o.bias or 0,10,-100,100)
    stepper(c,r,207,tr(e,'对比度','Contrast'),'adj_contrast',o.contrast or 100,10,0,200)
    stepper(c,r,251,tr(e,'不透明度','Opacity'),'adj_opacity',o.opacity or 100,10,0,100)
    button(c,r,311,264,tr(e,'从当前画笔首格扩展','Extend first tile'),'expandArt',nil,extend,38,mint)
    button(c,r+274,311,275,tr(e,'渐变与纹理','Gradients and textures'),'mix',nil,false,38)
    if extend then
        stepper(c,r,370,tr(e,'减少重复','Vary pattern'),'adj_variation',o.variation or 65,5,0,100)
        button(c,r,411,191,tr(e,'非周期铺设','Non-periodic'),'aperiodic',nil,o.aperiodic,38,mint)
        c:text(r+207,410,o.aperiodic and tr(e,'按地图位置生成，0 仅镜像。','Map coordinates. 0 mirrors only.') or
            tr(e,'启用后减少整块重复。','Vary tiles across the map.'),cream)
        c:text(r+207,433,o.aperiodic and tr(e,'PNG 仅保存样图，预设保留算法。','Save a preset. PNG stores the sample.') or
            tr(e,'关闭时重复使用左侧图案。','Off repeats the preview.'),muted)
    else
        c:text(r,382,tr(e,'想让地砖少些重复？试试上面的手绘扩展。','Try extending a painted tile for a less regular surface.'),muted)
    end
    for i=extend and 2 or 1,4 do
        button(c,r+(i-1)*69,470,62,i..'x'..i,'size',i,o.size==i,38)
    end
    button(c,r+322,470,45,'-','variant',-1,false,38)
    center(c,r+368,470,135,38,tr(e,'变化 ','Seed ')..o.seed,cream)
    button(c,r+504,470,45,'+','variant',1,false,38)
    button(c,r,565,257,tr(e,'存入素材库','Save PNG'),'saveMix',nil,false,51,mint)
    button(c,r+274,565,276,tr(e,'使用画笔','Use brush'),'useMix',nil,true,51)
end
local function presets(c)
    local e=c.e
    local x=(c.W-1064)//2
    c:box(x,91,1064,565,panel)
    c:text(x+28,126,tr(e,'本机笔刷预设','Local presets'),gold)
    c:text(x+275,126,tr(e,'名称','Name'),muted)
    local active=e.typing=='preset'
    local v=active and e.draft..'_' or e.presetName
    button(c,x+348,116,350,v~='' and v or tr(e,'可选，留空自动命名','Optional name'),'presetName',nil,active,37)
    button(c,x+710,116,322,tr(e,'返回参数','Back to settings'),'params',nil,false,37)
    for i,row in ipairs(e.swatches) do
        local u=x+28+(i-1)%4*254
        local v=182+(i-1)//4*105
        button(c,u,v,242,'','choosePreset',i,i==e.presetIndex,92)
        c:text(u+14,v+15,('%02d'):format(i),muted)
        if row.thumb then
            mosaic.draw(c,row.thumb,u+42,v+9,54,74)
            c:text(u+105,v+20,row.name,cream,125)
            c:text(u+105,v+51,row.thumb.w..'x'..row.thumb.h,mint)
        else center(c,u+43,v,180,92,row.error and tr(e,'无法读取','Unreadable') or tr(e,'空位','Empty'),row.error and alert or muted) end
    end
    local selected=e.swatches[e.presetIndex]
    if selected and selected.recipe then
        c:text(x+31,514,selected.name,mint,600)
        button(c,x+30,564,488,tr(e,'载入所选预设','Load selected preset'),'readPreset',nil,true,49)
        button(c,x+536,564,494,e.confirm=='removePreset' and tr(e,'确认移除','Confirm removal') or tr(e,'移除预设','Remove preset'),'removePreset',nil,false,49,alert)
    elseif selected and not selected.error then
        button(c,x+30,564,1000,tr(e,'保存当前画笔和参数','Save brush and settings'),'writePreset',nil,true,49)
    else center(c,x+30,564,1000,49,tr(e,'选择空位保存，选择已有预设载入。','Select an empty slot to save, or choose a preset to load.'),muted) end
end
local function compare(c)
    local e=c.e
    local r=e.comparison
    local x=(c.W-1040)//2
    c:box(x,91,1040,565,panel)
    c:text(x+30,120,tr(e,'版本差异   /   ','Compare   /   ')..r.to.id,gold,940)
    local function name(v) return v.version..'  (#'..v.numeric..')' end
    c:text(x+30,164,name(r.from)..'    >    '..name(r.to),cream,980)
    c:text(x+30,207,tr(e,'文件','File'),muted)
    c:text(x+325,207,tr(e,'原版大小','Before'),muted)
    c:text(x+508,207,tr(e,'新版大小','After'),muted)
    c:text(x+702,207,tr(e,'增量记录','Patch data'),muted)
    for i,file in ipairs(r.files) do
        local y=242+(i-1)*44
        c:box(x+28,y-9,984,37,deep)
        c:text(x+44,y,file.name,file.changed and gold or muted)
        c:text(x+325,y,file.before..' B',cream)
        c:text(x+508,y,file.after..' B',cream)
        c:text(x+702,y,file.changed and file.bytes..' B' or tr(e,'未更改','Unchanged'),file.changed and mint or muted)
    end
    c:text(x+30,432,tr(e,'规则   新增 %d    修改 %d    移除 %d','Rules   %d added    %d changed    %d removed'):format(r.added,r.modified,r.removed),cream)
    c:text(x+30,466,tr(e,'增量包 %.1f KiB     完整包 %.1f KiB','Patch %.1f KiB     Full ZIP %.1f KiB'):format(r.bytes/1024,r.total/1024),mint)
    c:text(x+30,511,r.latest and tr(e,'回滚会将旧内容另存为新版本，当前画布和原包都保留。','Rollback exports the older content as a new version. The canvas and old ZIPs are kept.')
        or tr(e,'如需回滚，请选择要恢复的版本和最新版。','To roll back, compare the desired version with the latest.'),muted)
    button(c,x+30,568,210,tr(e,'版本列表','Versions'),'history',nil,false,46)
    button(c,x+250,568,220,tr(e,'导出增量','Export patch'),'exportDelta',nil,false,46,mint)
    button(c,x+480,568,236,tr(e,'应用增量','Apply patch'),'applyDelta',nil,false,46)
    if r.latest then
        button(c,x+726,568,283,e.confirm=='rollback' and tr(e,'确认回滚','Confirm rollback') or tr(e,'回滚到 ','Restore ')..'#'..r.from.numeric,'rollback',nil,false,46,alert)
    end
end
local function deltas(c)
    local e=c.e
    local files,page=e.deltaFiles,e.deltaPage
    local x=(c.W-1040)//2
    c:box(x,91,1040,565,panel)
    c:text(x+30,120,tr(e,'本机增量包','Local patches'),gold)
    c:text(x+30,173,tr(e,'把原版 ZIP 和增量包放进 dfhack-config。校验后生成完整 ZIP，保留原文件。','Place the original ZIP and patch in dfhack-config. A verified copy is written separately.'),cream)
    for i=1+(page-1)*6,math.min(page*6,#files) do
        local y=219+(i-1)%6*53
        c:text(x+31,y+9,files[i],mint,787)
        button(c,x+832,y,176,tr(e,'应用增量','Apply patch'),'applyDelta',files[i],false,38)
    end
    if #files==0 then center(c,x+36,318,958,46,tr(e,'未找到同编号的 .awdelta 文件。','No .awdelta files found for this ID.'),muted) end
    if page>1 then button(c,x+30,568,110,'<','deltaPage',page-1) end
    if page*6<#files then button(c,x+160,568,110,'>','deltaPage',page+1) end
    button(c,x+671,564,338,tr(e,'返回版本列表','Versions'),'history',nil,false,46)
end

local function checks(c)
    local e=c.e
    local j=e.pending
    local x,y=(c.W-752)//2,(c.H-258)//2
    c:box(x,y,752,258,panel)
    c:box(x,y,752,2,gold)
    local task=({partition={'打开分区','Opening region'},open={'打开分层工程','Opening layers'},copyView={'预览备份','Reading backups'},
        apply={'保存分层工程','Saving layers'},checkpoint={'备份当前画稿','Backing up'},
        draft={'保存自动草稿','Saving draft'},recover={'恢复分层工程','Restoring layers'},
        fill={'铺设纹理','Filling texture'}})[j.task]
    c:text(x+36,y+32,task and task[e.zh and 1 or 2] or tr(e,'正在校验本机图包','Checking local packs'),gold)
    local phase=({partition={'核对分区','Checking regions'},read={'分块读取','Reading chunks'},parse={'解析工程','Parsing artwork'},preview={'逐步预览','Progressive preview'},fill={'按坐标生成','Generating pattern'},layout={'检查房间','Reading rooms'},
        validate={'核对图层','Checking layers'},draw={'合成画面','Drawing'},history={'扫描历史','Reading history'},compare={'对比差异','Comparing'},verify={'校验内容','Verifying'},commit={'写入前复核','Final check'}})[j.phase]
    local desc=phase and phase[e.zh and 1 or 2] or tr(e,'检查内容','Checking files')
    if j.total>0 then desc=desc..'    '..j.index..' / '..j.total end
    c:text(x+36,y+83,desc,cream)
    c:box(x+36,y+121,680,6,deep)
    if j.total>0 then c:box(x+36,y+121,math.floor(680*j.index/j.total),6,mint)
    else c:box(x+36+math.abs(300-(j.steps*13)%600),y+121,80,6,mint) end
    local sample=e.openPreview
    if sample and #sample.cells>0 and y>=176 then
        local top=y-170
        c:box(x,top,752,156,panel)
        c:box(x+16,top+6,480,144,deep)
        for _,cell in ipairs(sample.cells) do
            c:feature(x+16+16*cell[1],top+6+24*cell[2],16,24,'vault',0,cell[3])
        end
        c:text(x+516,top+20,tr(e,'局部预览','Preview'),gold)
        local face=sample.roof and tr(e,'屋顶','Roof') or tr(e,'平面','Plan')
        c:text(x+516,top+63,('#%03d   %s'):format(sample.room,face),cream)
        c:text(x+516,top+108,tr(e,'核对后可编辑','Checking layers'),muted)
    end
    if e.committed then
        c:text(x+36,y+182,tr(e,'已写入新版本，正在刷新列表。','Release saved. Refreshing history.'),mint)
    else
        c:text(x+36,y+182,tr(e,'可以按 Esc 取消，原文件保留。','Esc cancels without changing the original.'),muted)
        button(c,x+516,y+168,200,j.task and tr(e,'取消','Cancel') or tr(e,'取消校验','Cancel check'),'cancelJob',nil,false,44)
    end
end
local function backups(c)
    revisions=revisions or reqscript(root..'revision-ui')
    return revisions.render(c,button,center)
end
local function resume(c)
    local e=c.e
    local d=e.resumeDraft
    local v=e.vault
    local x,y=(c.W-820)//2,(c.H-342)//2
    c:box(0,0,c.W,c.H,bg)
    c:box(x,y,820,342,panel)
    c:box(x,y,820,3,gold)
    c:text(x+32,y+34,tr(e,'要塞画室    /    有未保存的画稿','Fortress Studio    /    Unsaved work'),gold)
    c:text(x+32,y+84,e.swapDraft and tr(e,'中断的保存','Interrupted save') or tr(e,'恢复稿','Recovery copy')..'  #'..v.latest.seq,mint)
    local n=d.stack and #d.stack or 3
    c:text(x+250,y+84,tr(e,'%d 层    %d 格手绘','%d layers    %d painted tiles'):format(n,#d.tiles),cream)
    c:text(x+32,y+130,e.swapDraft and tr(e,'文件替换未完成，已找回通过核对的待保存画稿。','Saving was interrupted. A verified pending copy is available.') or v and v.broken and tr(e,'部分记录不完整，已选用通过核对的上一份。','An incomplete copy was skipped. The previous copy passed validation.')
        or tr(e,'上次编辑尚未保存到主工程。选择要继续绘制的版本。','Choose which version to continue editing.'),v and v.broken and alert or cream)
    c:text(x+32,y+176,tr(e,'先在画布上查看。按 Ctrl-S 才会替换主工程。','Review on the canvas. Only Ctrl-S replaces your project.'),muted)
    button(c,x+32,y+248,218,tr(e,'继续恢复稿   Enter','Resume draft   Enter'),'useDraft',nil,true,50,mint)
    button(c,x+262,y+248,176,tr(e,'打开主工程','Open saved project'),'useMain',nil,false,50)
    if not e.swapDraft then
        button(c,x+450,y+248,148,tr(e,'分区浏览','Regions'),'regions',nil,false,50)
    end
    button(c,x+610,y+248,178,tr(e,'退出   Esc','Exit   Esc'),'exit',nil,false,50)
end
local function paint(c)
    local e=c.e
    if e.region and not e.pending then
        regions=regions or reqscript(root..'regional')
        regions.render(c,button,center)
        return
    end
    if e.resumeDraft and not e.pending then resume(c);return end
    if e.pending then head(c);checks(c);return end
    if e.doc and not e.error and e.page=='direct' then direct(c);return end
    if e.doc and not e.error and e.page=='map' then
        c:box(0,0,c.W,58,bg)
        c:box(0,57,c.W,1,gold)
        c:text(28,21,tr(e,'地图点选','Pick room'),gold)
        c:text(182,21,status(e),cream,c.W-350)
        button(c,c.W-148,12,132,tr(e,'返回画室','Back to canvas'),'back')
        return
    end
    head(c)
    if not e.doc or e.error then
        center(c,0,c.H//2-36,c.W,40,e.error and (tr(e,'扫描失败','Scan failed')..' / '..e.error)
            or tr(e,'正在读取房间','Reading rooms')..'  '..(e.status and e.status.steps or 0),gold)
        local r=e.readAhead
        if not e.error and r and r.co and r.total>0 then
            center(c,0,c.H//2+12,c.W,30,tr(e,'正在预读工程','Reading ahead')..'  '..math.min(100,math.floor(r.index*100/r.total))..'%',mint)
        end
        center(c,0,c.H//2+58,c.W,30,tr(e,'Esc  返回','Esc  Back'),cream)
        return
    end
    if e.page=='backups' then backups(c)
    elseif e.page=='manage' then manage(c)
    elseif e.page=='effects' then effects(c)
    elseif e.page=='params' then params(c)
    elseif e.page=='presets' then presets(c)
    elseif e.page=='compare' then compare(c)
    elseif e.page=='deltas' then deltas(c)
    elseif e.page=='maker' then maker(c)
    elseif e.page=='masks' then masks(c)
    elseif e.page=='mix' then mix(c)
    elseif e.page=='join' then join(c)
    elseif e.page=='cover' then cover(c)
    elseif e.page=='history' then history(c)
    elseif e.page=='transform' then transform(c)
    elseif e.page=='packs' then packs(c)
    elseif e.page=='files' then library(c)
    elseif e.page=='shelf' then sheet(c)
    elseif e.page=='replace' then review(c)
    else rooms(c);living(c);palette(c) end
    c:box(0,c.H-56,c.W,56,panel)
    c:box(0,c.H-56,c.W,1,edge)
    local msg=e.scribe and tr(e,'正在备份','Backing up') or e.saveIssue and tr(e,'检查备份','Check backups')
        or e.protectDraft and tr(e,'保留恢复稿','Draft protected')
        or e.lastSave and tr(e,'已备份','Backed up')
    c:text(20,c.H-36,status(e),cream,c.W-(msg and 495 or 334))
    if msg then c:text(c.W-465,c.H-36,msg,e.saveIssue and alert or mint,160) end
    local used,limit=e.layers and e:usedSpace() or 0,e.capacity or 512
    local color=used>=limit and alert or used*10>=limit*9 and gold or mint
    c:text(c.W-301,c.H-36,('%d / %d'):format(used,limit),color)
    c:box(c.W-301,c.H-15,92,3,edge)
    if used>0 then c:box(c.W-301,c.H-15,math.max(1,math.min(92,92*used//limit)),3,color) end
    c:text(c.W-186,c.H-36,'Ctrl-S    Ctrl-L',mint)
end
function render(t,driver,p,r)
    return easel.frame(t,driver,p,function(c)
        local e=t.screen
        c.e=e
        e.hitPool,e.hitCount,e.buttons=e.hitPool or {},0,nil
        e.scale=c.scale
        c.mx,c.my=e:pointer()
        paint(c)
        for i=#e.hitPool,e.hitCount+1,-1 do e.hitPool[i]=nil end
        e.buttons=e.hitPool
    end)
end
