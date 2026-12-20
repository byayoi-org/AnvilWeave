-- Graphical detail pages. The catalog, selection model, scrollbar, panel
-- controls and action callbacks are shared with the text-mode manager.
--@ module=true
local host=reqscript('internal/anvilweave/host-ui')
local widgets=host.widgets()
local art=reqscript('internal/anvilweave/center-art')
local glyphs=reqscript('internal/anvilweave/glyphs')
local home=reqscript('internal/anvilweave/center-home')
local text=home.drawText

local labels={
    Retest={'建议复验','建議複驗'}, ['Affected mods']={'受影响模组','受影響模組'},
    ['Ctrl-B shows affected mods.']={'按 Ctrl-B 只看受影响的模组。','按 Ctrl-B 只看受影響的模組。'},
    ['Still available. Retest after updating.']={'当前仍可用，建议更新后复验。','目前仍可用，建議更新後複驗。'},
    ['Review unavailable. Check diagnostics.']={'无法评估影响，请查看依赖诊断。','無法評估影響，請查看相依診斷。'},
    ['Provider version']={'前置版本','前置版本'}, ['Upstream mod']={'关联前置','關聯前置'},
    Compare={'对照报告','對照報告'}, Select={'选取','選取'}, Comparison={'报告对照','報告對照'},
    ['New only']={'仅新增','僅新增'}, ['New findings only']={'仅显示已确认的新增记录','僅顯示已確認的新增記錄'},
    ['Choose first report']={'选择更新前的报告','選擇更新前的報告'},
    ['Choose second report']={'选择当前游戏或更新后的报告','選擇目前遊戲或更新後的報告'},
    ['Comparison with gaps']={'报告对照 · 部分记录证据不足','報告對照 · 部分記錄證據不足'},
    ['First report']={'前一份报告','前一份報告'}, ['Second report']={'后一份报告','後一份報告'},
    ['Current game']={'当前游戏','目前遊戲'}, ['Live comparison']={'即时对照','即時對照'},
    ['Compare with the game now. No file will be saved.']={'读取当前游戏进行对照，不保存文件。','讀取目前遊戲進行對照，不儲存檔案。'},
    ['Only open reports you trust in the game folder.']={'请只打开游戏目录内可信的报告。','請只開啟遊戲目錄內可信的報告。'},
    ['Selection order determines before and after.']={'按选择顺序确定前后，时间为 UTC。','按選擇順序確定前後，時間為 UTC。'},
    ['Showing the newest 100 reports.']={'仅列出最新的 100 份报告。','僅列出最新的 100 份報告。'},
    ['No reports']={'暂无报告','暫無報告'},
    ['Export a report with Ctrl-E in Conflict center.']={'按 Esc 返回冲突中心，按 Ctrl-E 导出首份报告。','按 Esc 返回衝突中心，按 Ctrl-E 匯出首份報告。'},
    ['Cannot list reports. Check the game folder.']={'无法列出报告，请检查游戏目录。','無法列出報告，請檢查遊戲目錄。'},
    ['All findings']={'全部记录','全部記錄'}, ['Limited coverage']={'核对范围有限','核對範圍有限'},
    ['New finding']={'新增记录','新增記錄'}, ['Finding changed']={'判断或建议有变化','判斷或建議有變化'},
    ['Still present']={'持续出现','持續出現'}, ['No longer seen']={'本次未见','本次未見'},
    ['Absence does not prove a fix.']={'本次未见不代表已修复。','本次未見不代表已修復。'},
    Before={'前','前'}, After={'后','後'}, Source={'来源','來源'}, Subject={'对象','對象'},
    Details={'详情','詳情'}, Focus={'界面','介面'},
    ['Package changes']={'安装包变化','安裝包變化'}, ['Package added']={'新增安装包','新增安裝包'},
    ['Package removed']={'移除安装包','移除安裝包'}, ['Package changed']={'安装包有变化','安裝包有變化'},
    ['Builds on disk / in world']={'磁盘版本号 / 世界版本号','磁碟版本號 / 世界版本號'},
    ['Incomplete inventory']={'清单不完整','清單不完整'}, ['Title and world differ']={'标题界面与世界范围不同','標題介面與世界範圍不同'},
    ['Unknown host version']={'宿主或 AW 版本未知','宿主或 AW 版本未知'},
    ['Incomplete shortcut check']={'快捷键检查不完整','快捷鍵檢查不完整'},
    ['Some packages cannot be matched']={'部分安装包无法核对','部分安裝包無法核對'},
    ['Some findings cannot be compared']={'部分记录无法对照','部分記錄無法對照'},
    ['Missing from first inventory']={'前一份清单中没有该包','前一份清單中沒有該包'},
    ['Missing from second inventory']={'后一份清单中没有该包','後一份清單中沒有該包'},
    ['Disk build changed']={'磁盘版本号变化','磁碟版本號變化'}, ['World build changed']={'世界版本号变化','世界版本號變化'},
    ['Active status changed']={'启用状态变化','啟用狀態變化'}, ['No package mapping']={'没有对应的安装包','沒有對應的安裝包'},
    ['Unknown classification']={'无法确认问题类型','無法確認問題類型'},
    Plans={'联合修复','聯合修復'}, Shown={'列出方案','列出方案'}, Unlisted={'未列出','未列出'},
    Recommended={'推荐方案','推薦方案'}, Alternative={'备选方案','備選方案'},
    ['Isolation preview']={'隔离试算','隔離試算'}, ['New issues']={'有新增风险','有新增風險'},
    ['Preview input']={'预演输入','預演輸入'}, ['Baseline version']={'基准版本','基準版本'},
    ['Check preview inputs']={'请核对预演输入','請核對預演輸入'},
    ['Ctrl-P returns to your preview. Check the version or clear the plan.']={'按 Ctrl-P 返回预演，核对版本或清空预演。','按 Ctrl-P 返回預演，核對版本或清空預演。'},
    ['Search incomplete. Other plans may exist.']={'未搜索完，可能还有其他方案。','尚未搜尋完畢，可能還有其他方案。'},
    ['No loss-free plan to recommend.']={'已试算的方案均有代价，暂无推荐。','已試算的方案均有代價，暫無推薦。'},
    ['No recovery found']={'暂未找到有效方案','暫未找到有效方案'},
    ['No candidates']={'暂无候选','暫無候選'},
    ['No candidates to compare.']={'暂无可比较的候选调整。','暫無可比較的候選調整。'},
    ['No recovery found among the tested changes.']={'已试算的调整均未恢复模组或可选功能。','已試算的調整均未恢復模組或選用功能。'},
    ['Ctrl-P opens Update preview. Enter versions and press Ctrl-P to compare.']={'按 Ctrl-P 打开更新预演。输入候选版本，再按 Ctrl-P 比较。','按 Ctrl-P 開啟更新預演。輸入候選版本，再按 Ctrl-P 比較。'},
    ['Manual removals were ignored.']={'未把手动模拟移除的项作为候选。','未將手動模擬移除的項目列為候選。'},
    ['Plans tested']={'已试算方案','已試算方案'},
    ['Other useful plans not shown']={'未列出的有效方案','未列出的有效方案'},
    Advice={'修复建议','修復建議'}, Issues={'问题','問題'},
    ['No matching advice']={'当前问题无对应建议','目前問題無對應建議'},
    ['No advice to show']={'暂无修复建议','暫無修復建議'},
    ['No common version']={'版本要求不相容','版本要求不相容'},
    ['AW component unavailable']={'AW 组件不可用','AW 元件無法使用'},
    ['Check installation and AW registration.']={'核对前置是否已安装并登记到 AW。','確認前置是否已安裝並登記到 AW。'},
    ['Check for a newer release within the range.']={'查找符合范围的较高版本。','尋找符合範圍的較高版本。'},
    ['Check for an older release within the range.']={'查找符合范围的较低版本。','尋找符合範圍的較低版本。'},
    ['Check for another release within the range.']={'查找其他符合范围的版本。','尋找其他符合範圍的版本。'},
    ['Check for compatible releases of the dependent mods.']={'检查依赖此项的模组是否有彼此兼容的版本。','檢查依賴此項的模組是否有彼此相容的版本。'},
    ['Test one provider at a time in a separate world.']={'在独立测试世界中逐个启用资源提供方。','在獨立測試世界中逐一啟用資源提供者。'},
    ['Check for multiple packages registering the same ID.']={'检查是否有多个模组包登记了同一标识。','檢查是否有多個模組包登記了相同識別碼。'},
    ['Ask the author to check the AW declaration.']={'请作者核对 AW 登记声明。','請作者核對 AW 登記宣告。'},
    ['Check the installed AW components.']={'核对已安装的 AW 组件。','核對已安裝的 AW 元件。'},
    ['Keep required dependencies working first.']={'可选要求无法同时满足，优先保留必需依赖。','選用條件無法同時滿足，優先保留必要相依項目。'},
    ['Preview limit reached. Try Update preview.']={'预演数量已达上限，其他方案可用“更新预演”查看。','預演數量已達上限，其他方案可用「更新預演」檢視。'},
    ['Baseline preview']={'模拟基准版本','模擬基準版本'},
    ['Outside the common range.']={'此版本未满足全部要求。','此版本未滿足全部要求。'},
    ['Restored / new blocks']={'预计恢复 / 新增受阻','預計恢復 / 新增受阻'},
    ['Optional loss / gain']={'可选功能降级 / 恢复','選用功能降級 / 恢復'},
    ['Still blocked in total']={'预演后受阻总数','預演後受阻總數'},
    ['Check release availability separately.']={'请另行确认该版本是否可获取。','請另行確認能否取得該版本。'},
    Host={'宿主','宿主'}, ['Common range']={'共同范围','共同範圍'},
    ['Directly involved']={'直接相关','直接相關'}, Affected={'受影响','受影響'},
    ['Version watch']={'版本巡检','版本巡檢'}, ['Version changed']={'版本变化','版本變化'},
    ['Session baseline']={'本次载入的基准','本次載入的基準'}, ['Fortress baseline']={'要塞已保存的基准','要塞已儲存的基準'},
    ['New registration']={'新增登记','新增登記'}, ['No longer registered']={'不再登记','不再登記'},
    ['Status changed']={'状态变化','狀態變化'}, Status={'状态','狀態'}, Platform={'平台','平台'},
    Changed={'有变化','有變化'}, Remember={'记为基准','記為基準'}, Dismiss={'暂时忽略','暫時忽略'}, Forget={'移除基准','移除基準'},
    ['Added / removed / updated']={'新增 / 移除 / 改版','新增 / 移除 / 改版'},
    ['Remember to compare after loading this fortress again.']={'记为基准后，重载此要塞可自动对比。','記為基準後，重載此要塞可自動對比。'},
    ['Save the game to keep the baseline.']={'记得保存游戏，保留巡检基准。','記得儲存遊戲，保留巡檢基準。'},
    ['Only registered mods and declared dependencies.']={'仅对比已登记模组及声明的依赖。','僅比較已登記模組及宣告的相依項目。'},
    ['No changes since the baseline.']={'与基准相比暂无变化。','與基準相比暫無變化。'},
    ['Check registration in Diagnostics.']={'请在依赖诊断中核对登记信息。','請在相依診斷中核對登記資訊。'},
    ['Try remove']={'模拟移除','模擬移除'}, Undo={'撤销此项','復原此項'}, ['Clear plan']={'清空预演','清空預演'},
    Planned={'计划变更','計畫變更'}, ['New blocks']={'新增受阻','新增受阻'}, ['Opt. loss']={'可选降级','選用降級'},
    ['Newly blocked']={'新增受阻','新增受阻'}, ['Already blocked']={'原已受阻','原已受阻'},
    ['Removal preview']={'模拟移除','模擬移除'}, ['Version preview']={'模拟改版','模擬改版'},
    ['Optional loss']={'可选功能降级','選用功能降級'}, ['Optional restored']={'可选功能恢复','選用功能恢復'},
    Restored={'恢复可用','恢復可用'}, ['In range']={'符合版本要求','符合版本要求'},
    Unchanged={'未见变化','未見變化'}, Change={'变化','變化'},
    ['Dependency chain']={'依赖链','相依鏈'}, ['Previous cause']={'原受阻原因','原受阻原因'},
    ['Check first']={'优先检查','優先檢查'},
    ['Enter a target version, e.g. 2.1.0.']={'按 Enter 输入目标版本，例如 2.1.0。','按 Enter 輸入目標版本，例如 2.1.0。'},
    ['Ctrl-X previews removal.']={'按 Ctrl-X 模拟移除。','按 Ctrl-X 模擬移除。'},
    ['Uses current declarations only. No files are changed.']={'仅按当前声明推演，不会修改文件。','僅按目前宣告推演，不會修改檔案。'},
    ['Select a mod to preview a version change or removal.']={'选择模组，预演更新或移除的影响。','選擇模組，預演更新或移除的影響。'},
    ['Export TSV']={'导出报告','匯出報告'},
    ['Command source unclear']={'命令来源待核实','指令來源待確認'},
    ['Entry scope unclear']={'入口范围待核实','入口範圍待確認'},
    ['Provider not verified']={'前置来源待核实','前置來源待確認'},
    ['Game only']={'仅游戏内','僅遊戲內'},
    ['SDK only']={'仅离线','僅離線'},
    ['Blocked by AW']={'AW 已阻止启用','AW 已阻止啟用'},
    ['Observed in game']={'当前已观测到','目前已觀測到'},
    ['Needs verification']={'可能冲突，需验证','可能衝突，需驗證'},
    ['For reference']={'仅供参考','僅供參考'},
    ['Insufficient evidence']={'证据不足','證據不足'},
    ['Same-package override']={'同包入口覆盖','同套件入口覆寫'},
    ['Selected scope']={'当前生效范围','目前生效範圍'},
    ['Install the required mod and check its AW registration.']={'安装缺少的前置，并核对其 AW 登记。','安裝缺少的前置，並核對其 AW 登記。'},
    ['Compare the installed version with the required range.']={'对照版本要求，检查已安装的前置版本。','對照版本要求，檢查已安裝的前置版本。'},
    ['Ask the authors to check the dependency chain.']={'请作者检查依赖链，解除循环依赖。','請作者檢查相依關係，解除循環相依。'},
    ['Check the declarations. Test one choice per test world.']={'核对冲突声明，在独立测试世界中分别启用。','核對衝突宣告，在獨立測試世界中分別啟用。'},
    ['Check the supported DF and DFHack versions.']={'核对模组支持的 DF 和 DFHack 版本。','核對模組支援的 DF 和 DFHack 版本。'},
    ['Check whether you use this optional mod feature.']={'检查自己是否使用这项可选功能。','檢查是否使用這項選用功能。'},
    ['Check which package supplies this command in Discovery.']={'查看脚本来源，核对实际生效的命令来自哪个包。','檢視指令碼來源，核對實際生效的指令來自哪個套件。'},
    ['Check whether this mod uses a world-specific command.']={'核对模组是否为当前世界提供了专用命令。','核對模組是否為目前世界提供了專用指令。'},
    ['Check which mod registers the required AW ID.']={'确认哪个模组登记了所需的 AW 标识。','確認哪個模組登記了所需的 AW 識別碼。'},
    ['Ask both authors if the shared callback key is intended.']={'请双方作者确认是否有意共用回调键。','請雙方作者確認是否有意共用回呼鍵。'},
    ['Scan coverage']={'检查范围','檢查範圍'},
    ['AW declarations']={'AW 登记项','AW 登記項'},
    ['Current inventory']={'当前游戏清单','目前遊戲清單'},
    ['Offline sample']={'离线样本','離線樣本'},
    ['Missing dependency']={'缺少前置','缺少前置'},
    ['Version mismatch']={'前置版本不符','前置版本不符'},
    ['Dependency blocked']={'前置受阻','前置受阻'},
    ['Optional version']={'可选前置版本不符','選用前置版本不符'},
    ['Optional mod blocked']={'可选前置受阻','選用前置受阻'},
    ['Declared conflict']={'已声明的冲突','已宣告的衝突'},
    ['Exclusive resource']={'资源独占冲突','資源獨佔衝突'},
    ['Dependency cycle']={'循环依赖','循環相依'},
    ['Invalid declaration']={'登记信息无效','登記資訊無效'},
    ['Mod unavailable']={'模组不可用','模組不可用'},
    ['Host version mismatch']={'宿主版本不符','宿主版本不符'},
    ['Host version unknown']={'宿主版本未知','宿主版本未知'},
    ['Duplicate ID']={'标识重复','識別碼重複'},
    ['Unmatched source']={'来源不符','來源不符'},
    ['Build mismatch']={'构建号不符','組建編號不符'},
    ['Source changed']={'来源变化','來源變更'},
    ['Unresolved command']={'入口未确定','入口未確認'},
    ['Command shadowed']={'命令被遮蔽','指令被遮蔽'},
    ['Hotkey overlap']={'按键可能重叠','按鍵可能重疊'},
    ['Missing AW provider']={'缺少 AW 前置','缺少 AW 前置'},
    ['Duplicate RAW']={'RAW 定义重复','RAW 定義重複'},
    ['Shared callback key']={'同名状态回调','同名狀態回呼'},
    ['Shortcut in source']={'源码中的按键重叠','原始碼的按鍵重疊'},
    ['Build numbers match']={'构建号相符','組建編號相符'},
    ['Build not confirmed']={'版本待核实','版本待確認'},
    ['Package not found']={'未找到对应包','未找到對應模組包'},
    ['Package ID ambiguous']={'无法确定对应包','無法確認對應模組包'},
    ['Different build']={'样本版本不符','樣本版本不符'},
    ['Report loaded']={'已读取离线报告','已讀取離線報告'},
    ['Invalid report']={'离线报告无效','離線報告無效'},
    ['Report unreadable']={'无法读取报告','無法讀取報告'},
    ['No report']={'未放入离线报告','未放入離線報告'},
    ['Check the save and disk builds before changing packages.']={'先核对存档与磁盘版本，再决定是否更换模组。','先核對存檔與磁碟版本，再決定是否更換模組。'},
    ['Ask the authors to use distinct callback keys.']={'请作者分别给回调键加上自己的模组标识。','請作者分別給回呼鍵加上自己的模組識別碼。'},
    ['Compare the in-game keys before changing a shortcut.']={'请先在游戏内核实按键和适用界面。','請先在遊戲內核實按鍵和適用介面。'},
    ['Check world activation and compare these definitions.']={'核对本世界启用的包，并对比两处定义。','核對本世界啟用的模組包，並比對兩處定義。'},
    ['Open dependency diagnostics for the affected AW ID.']={'查看相关模组的依赖诊断。','查看相關模組的相依診斷。'},
    ['Rescan the installed builds before acting on this sample.']={'请用当前安装版本重新生成报告。','請用目前安裝版本重新產生報告。'},
    ['Same text. Check whether sharing was intended.']={'定义文本一致，请核实是否有意共用。','定義文字一致，請核實是否有意共用。'},
    ['Same definition text']={'定义文本相同','定義文字相同'},
    ['Different definition text']={'定义文本不同','定義文字不同'},
    ['Definition text unknown']={'定义内容待核实','定義內容待確認'},
    ['Shared focus']={'共同界面','共同介面'},
    ['Sample / disk']={'样本与磁盘版本','樣本與磁碟版本'},
    ['Source line']={'文件位置','檔案位置'},
    ['Offline evidence cannot prove a live conflict.']={'离线结果仅供核对，仍需在游戏内验证。','離線結果僅供核對，仍需在遊戲內驗證。'},
    ['Commands']={'涉及的命令','涉及的指令'},
    ['Resolved by']={'实际来源','實際來源'},
    ['Packages in sample']={'样本包数','樣本包數'},
    ['Incomplete sample']={'离线样本不完整','離線樣本不完整'},
    ['ID not in sample']={'样本中没有此包','樣本中沒有此包'},
    ['Optional SDK report. Live checks work without it.']={'离线报告可选，不影响游戏内检查。','離線報告可選，不影響遊戲內檢查。'},
    ['SDK export']={'SDK 导出','SDK 匯出'},
    ['Report file']={'报告位置','報告位置'},
    ['Verify the actual features in game.']={'请在游戏内核实实际功能。','請在遊戲內核實實際功能。'},
    ['Result limit reached. Filter by package ID.']={'已达结果上限，请按包标识查询。','已達結果上限，請按模組包識別碼查詢。'},
    ['World and disk builds differ']={'世界与磁盘版本不同','世界與磁碟版本不同'},
    Inspect={'查同名包','查同名包'},
    ['Hotkey check incomplete']={'快捷键检查不完整','快速鍵檢查不完整'},
    ['Possible hotkey overlap']={'快捷键可能重叠','快速鍵可能重疊'},
    ['Check both actions on this screen. Rebind one if needed.']={'在对应界面核对两个操作，必要时改绑其中一个。','在對應介面核對兩個操作，必要時改綁其中一個。'},
    ['Wait for loading to finish, then press Ctrl-R to recheck.']={'加载完成后按 Ctrl-R 复查。','載入完成後按 Ctrl-R 複查。'},
    ['Open dependency diagnostics for the blocked AW ID.']={'请查看受阻模组的依赖诊断。','請查看受阻模組的相依診斷。'},
    ['DF package']={'模组包','模組包'}, ['World active']={'当前世界已启用','目前世界已啟用'},
    ['No world loaded']={'尚未载入世界','尚未載入世界'},
    ['Outside world list']={'未列入当前世界','未列入目前世界'},
    ['AW declaration']={'已关联声明','已關聯宣告'}, ['No AW declaration']={'未登记','未登記'},
    ['No script mount']={'无挂载脚本','無掛載指令碼'}, ['ID only']={'仅名称相同','僅名稱相同'},
    ['Incomplete inventory']={'清单不完整','清單不完整'},
    ['Selected ahead of another package']={'此入口优先于其他包','此入口優先於其他包'},
    ['Command resolves elsewhere']={'入口被遮蔽','入口被遮蔽'},
    ['Override within this package']={'包内同名覆盖','包內同名覆蓋'},
    ['Command source unknown']={'入口来源未知','入口來源未知'},
    ['Source changed during scan']={'扫描期间来源变化','掃描期間來源變更'},
    ['Multiple packages share this ID']={'包标识重复','模組包識別碼重複'},
    ['Same AW ID, source not matched']={'同名声明来源未匹配','同名宣告來源未比對成功'},
    ['Same-ID client, ownership unknown']={'同名客户端归属未知','同名用戶端歸屬未知'},
    ['Blocked AW declaration']={'声明受阻','宣告受阻'},
    ['Required AW provider missing']={'缺少必需的 AW 前置','缺少必要的 AW 前置'},
    ['Check script search order and use distinct command names.']={'请核对脚本搜索顺序，作者可改用独立命令名。','請核對指令碼搜尋順序，作者可改用獨立指令名稱。'},
    ['Check the installed versions and registration source.']={'请核对安装版本和登记来源。','請核對安裝版本與登記來源。'},
    ['A package ID alone cannot satisfy an AW dependency.']={'仅同名的包不能满足 AW 前置要求。','僅同名的模組包無法滿足 AW 前置需求。'},
    ['No observed entry conflict.']={'未观察到入口冲突。','未觀察到入口衝突。'},
    ['No mounted entries to compare.']={'暂无可对比的入口。','暫無可比對的入口。'},
    ['Runtime compatibility unknown.']={'运行兼容性尚未验证。','執行相容性尚未驗證。'},
    Command={'入口','入口'}, Declared={'已登记','已登記'},
    Home={'首页','首頁'}, Close={'关闭','關閉'}, Check={'诊断','診斷'}, Refresh={'刷新','重新整理'},
    Settings={'设置','設定'}, Diagnose={'诊断','診斷'}, ['View mod']={'查看模组','查看模組'},
    Unread={'未读','未讀'}, ['Show all']={'全部','全部'}, ['Mark read']={'已读','已讀'},
    Category={'分类','分類'}, ['All types']={'全部类型','全部類別'}, ['Mute mod']={'静音','靜音'},
    Unmute={'取消静音','取消靜音'}, Skills={'技能','技能'}, Traits={'性格','性格'},
    Needs={'需求','需求'}, Nearby={'附近','附近'}, View={'视图','檢視'}, Trace={'追踪','追蹤'},
    Freeze={'冻结','凍結'}, Live={'实时','即時'}, Export={'导出','匯出'}, Priority={'优先级','優先順序'},
    Contents={'内容','內容'}, Preview={'预览','預覽'}, ['Next sample']={'下一项','下一項'},
    Replay={'重播','重播'}, ['Reset all packs']={'全部重置','全部重設'},
    Previous={'上一页','上一頁'}, Next={'下一页','下一頁'}, Group={'分组','分組'},
    Default={'默认值','預設值'}, Open={'打开','開啟'}, Disable={'禁用','停用'}, Enable={'启用','啟用'},
    Reset={'重置','重設'}, ['Reset mod']={'重置模组','重設模組'}, Memories={'回忆','記憶'},
    ['All mods']={'全部模组','全部模組'}, ['This mod']={'此模组','此模組'},
    Stats={'统计','統計'}, Back={'返回','返回'}, All={'全部','全部'}, Cause={'原因','原因'},
    Packs={'资源包','資源包'}, Languages={'语言','語言'}, Hotkeys={'快捷键','快速鍵'},
    Choose={'选择','選擇'}, Toggle={'切换','切換'}, Edit={'编辑','編輯'}, Stop={'停止','停止'},
    Adjust={'调整','調整'}, Read={'已读','已讀'}, Locate={'定位','定位'}, Use={'使用','使用'},
    ['Filter mod']={'筛选模组','篩選模組'}, Rebind={'改键','改鍵'}, ['Test backup']={'验证备份','驗證備份'},
    Start={'开始','開始'}, Clear={'清除','清除'}, Run={'执行','執行'}, Relations={'关系','關係'},
    Citizen={'居民','居民'}, Version={'版本','版本'}, Ready={'可用','可用'}, Blocked={'受阻','受阻'},
    Warning={'警告','警告'}, Required={'必需','必要'}, Optional={'可选','選用'}, Conflicts={'冲突','衝突'},
    Exclusive={'独占','獨佔'}, Error={'错误','錯誤'}, Entries={'条目','項目'},
    Current={'当前值','目前值'}, Bounds={'范围','範圍'}, Options={'可选值','可選值'},
    Enabled={'已启用','已啟用'}, Disabled={'已禁用','已停用'},
    ['This switch uses the owning mod settings.']={'此开关使用所属模组的设置。','此開關使用所屬模組的設定。'},
    ['Managed by the mod. Ctrl-D restores this option.']={'由模组管理。按 Ctrl-D 恢复默认值。','由模組管理。按 Ctrl-D 還原預設值。'},
    ['This fortress only. Save the game to keep changes.']={'仅对当前要塞生效。保存游戏以保留更改。','僅適用目前要塞。儲存遊戲以保留變更。'},
    ['No declared conflicts.']={'未发现已声明的冲突。','未發現已宣告的衝突。'},
    ['Shared library for registered mods.']={'为已登记模组提供公共接口。','為已登記模組提供共用介面。'},
    ['Select a mod to check its dependencies.']={'选择左侧模组，查看前置要求。','選擇左側模組，查看相依需求。'},
    ['See Discovery for unregistered packages.']={'未登记的模组可在“模组包与脚本来源”查看。','未登記的模組可在「模組包與指令碼來源」檢視。'},
}
local states={READY={'Ready',COLOR_LIGHTGREEN},BLOCKED={'Blocked',COLOR_LIGHTRED},WARNING={'Warning',COLOR_YELLOW}}
local styles={[COLOR_YELLOW]='gold',[COLOR_LIGHTGREEN]='good',[COLOR_LIGHTRED]='alert',[COLOR_GREY]='muted'}
local function paper(m) return m.atlas.frame[4][5] end
local function caption(m,key,pen)
    local col=m.lang=='zh-cn' and 1 or m.lang=='zh-tw' and 2
    local names=home.captions[key]
    local en=names and names[1] or key
    local translated=col and (names and names[col+1] or labels[key] and labels[key][col])
    if not translated then return en end
    local style=styles[pen] or 'normal'
    local id=style..translated
    if m.lines[id]==nil then
        local ok,line=pcall(glyphs.prepare,translated,style)
        m.lines[id]=ok and line or false
    end
    return en,m.lines[id]
end
local function label(m,dc,x,y,key,pen,w,bg)
    local en,line=caption(m,key,pen)
    if line and glyphs.height(line,w)==2 then glyphs.draw(dc,line,x,y,w,2)
    else text(dc,x,y,en,pen,w,bg or paper(m)) end
end

function button(self,dc)
    local m,over=self.parent_view,self:getMousePos()~=nil
    if not self.back then return art.drawClose(dc,1,m.atlas,over) end
    local hub=m.atlas.hub
    local bg=over and art.drawBand(dc,hub.hover,0,0,10) or paper(m)
    art.drawSprite(dc,1,0,hub.anvil)
    label(m,dc,5,0,'Home',over and COLOR_YELLOW or COLOR_WHITE,5,bg)
end

-- The same slots drive hover and click, whether the current page list
-- belongs to a Home category or includes all registered pages.
Header=defclass(Header,widgets.Widget)
local function direction(self)
    local x=self:getMousePos()
    if not x then return end
    local offset=x-self.frame_body.width
    local span=self.frame_body.width<55 and 7 or 10
    if offset>=-span then return 1 elseif offset>=-2*span-7 and offset< -span-7 then return -1 end
end
function Header:onInput(keys)
    local m=self.parent_view
    local delta=keys.CUSTOM_CTRL_T and 1 or keys.CUSTOM_CTRL_Y and -1
    if keys._MOUSE_L then delta=direction(self)
    elseif self:getMousePos() then
        if keys.CONTEXT_SCROLL_UP then delta=-1 elseif keys.CONTEXT_SCROLL_DOWN then delta=1 end
    end
    if not delta then return end
    m:selectPage((m.page-1+delta)%#m.pages+1)
    return true
end
function Header:onRenderBody(dc)
    local m,w,over=self.parent_view,self.frame_body.width,direction(self)
    local page=m.pages[m.page]
    local bg,span=paper(m),w<55 and 7 or 10
    local limit=w-2*span-10
    local x=0
    if m.route_group then
        local size=#home.captions[m.route_group][1]
        if limit>=size+3+#home.captions[page.id][1] then
            label(m,dc,0,0,m.route_group,COLOR_GREY,size,bg)
            x=size+1
        end
    end
    text(dc,x,0,'>',COLOR_GREY,1,bg)
    if page.owner then text(dc,x+2,0,page.title,COLOR_YELLOW,limit-x,bg)
    else label(m,dc,x+2,0,page.id,COLOR_YELLOW,limit-x,bg) end
    local function arrow(x,d,s)
        local field=over==d and art.drawBand(dc,m.atlas.hub.hover,x,0,span) or bg
        text(dc,x+1,0,s,over==d and COLOR_YELLOW or COLOR_LIGHTGREEN,8,field)
    end
    arrow(w-2*span-7,-1,span==7 and '< C-Y' or '< Ctrl-Y')
    local pos=m.page..'/'..#m.pages
    text(dc,w-span-7+math.max(0,(7-#pos)//2),0,pos,COLOR_GREY,7,bg)
    arrow(w-span,1,span==7 and 'C-T >' or 'Ctrl-T >')
end

Key=defclass(Key,widgets.Widget)
Key.ATTRS{key=DEFAULT_NIL,label=DEFAULT_NIL,on_activate=DEFAULT_NIL}
function Key:setLabel(s) self.label=s end
function Key:onInput(keys)
    if keys[self.key] or keys._MOUSE_L and self:getMousePos() then
        self.on_activate()
        return true
    end
end
function Key:onRenderBody(dc)
    local m,w,over=self.parent_view,self.frame_body.width,self:getMousePos()~=nil
    local bg=over and art.drawBand(dc,m.atlas.hub.hover,0,0,w) or paper(m)
    if self.view_id=='find' then return art.drawSprite(dc,1,0,m.atlas.hub.find) end
    local key=self.key=='SELECT' and 'Enter' or self.key=='LEAVESCREEN' and 'Esc'
        or (w<18 and 'C-' or 'Ctrl-')..self.key:sub(-1)
    text(dc,1,0,key,over and COLOR_YELLOW or COLOR_LIGHTGREEN,#key,bg)
    label(m,dc,#key+2,0,self.label,over and COLOR_YELLOW or COLOR_WHITE,w-#key-2,bg)
end

local actions={'action','impact_remove','impact_undo','impact_clear','plans_open','watch_dismiss','watch_forget','watch_focus','repair_open','conflict_export','conflict_compare','refresh','diagnose','settings_filter','impact_open','reset','reset_all','restore_key','disable_key',
    'panel_prev','panel_next','panel_group','panel_reset','pack_priority','pack_filter','pack_preview',
    'pack_defaults','unread','read','category','mute','skills','personality','needs','nearby','memory',
    'debug_mode','debug_trace','debug_live','debug_save'}
local function layout_keys(m,body,update)
    local v,keys=m.subviews,{}
    for _,id in ipairs(actions) do
        if v[id].visible then keys[#keys+1]=v[id] end
    end
    -- Home and close always have buttons in the header. Give dense pages
    -- room for their contextual controls without disabling either shortcut.
    v.next_tab.visible=false
    v.home_link.visible=#keys<3
    if v.home_link.visible then keys[#keys+1]=v.home_link end
    v.exit.visible=#keys<4 or #keys>4 and #keys<8
    if v.exit.visible then keys[#keys+1]=v.exit end
    local rows=(#keys+3)//4
    local cols=(#keys+rows-1)//rows
    local step=body.width//cols
    for i,k in ipairs(keys) do
        k.frame={l=((i-1)%cols)*step,b=2*(rows-1-(i-1)//cols),w=step,h=2}
        if update then k:updateLayout() end
    end
    m.bar=body.height-(rows==1 and 4 or 5)
end

local function render_list(list,dc)
    local m=list.parent_view
    -- Panel authors can supply their own tile tokens, checkboxes and
    -- progress bars. Preserve those exactly as the panel renderer wrote them.
    if m.pages[m.page].id=='panels' then return widgets.List.onRenderBody(list,dc) end
    local hub,over=m.atlas.hub,list:getIdxUnderMouse()
    local w=list.frame_body.width-2
    for i=list.page_top,math.min(#list.choices,list.page_top+list.page_size-1) do
        local item=list.choices[i].item
        local y=(i-list.page_top)*list.row_height
        local active=list.selected==i
        local band=active and hub.chosen or i==over and hub.hover
        local bg=band and art.drawBand(dc,band,0,y,w) or paper(m)
        local color=active and COLOR_YELLOW or COLOR_WHITE
        if m.comparison and not item.delta and not item.package and not item.file then
            label(m,dc,2,y,item.title,color,w-3,bg)
        else text(dc,2,y,tostring(item.label or item.title):gsub('%c',' '),color,w-3,bg) end
        local state=states[item.state]
        if item.target~=nil and item.impact then text(dc,0,y,'*',COLOR_YELLOW,1,bg) end
        if item.repair or item.watch or item.impact or item.unavailable or item.discovery
                or m.pages[m.page].id=='plans' or m.pages[m.page].id=='conflicts' then
            label(m,dc,2,y+2,item.sub,state and state[2] or COLOR_GREY,w-3)
        elseif m.pages[m.page].id=='mods' and item.report and state then
            label(m,dc,2,y+2,state[1],state[2],8)
            text(dc,12,y+2,item.report.version or '?',COLOR_GREY,w-12,paper(m))
        else
            local sub=item.setting and tostring(item.value)..'  /  '..item.sub or item.sub or ''
            sub=tostring(sub):gsub('%c',' ')
            if #sub>w-3 then sub=sub:sub(1,w-6)..'...' end
            dc:seek(2,y+2):string(sub,state and state[2] or COLOR_GREY)
        end
    end
end

local function mod_lines(item,line)
    local r=item.report
    line('Version',r.version or '?',COLOR_GREY)
    line(states[item.state][1],nil,states[item.state][2])
    for _,s in ipairs(r.errors) do line('Error',s,COLOR_LIGHTRED) end
    for _,s in ipairs(r.warnings) do line('Warning',s,COLOR_YELLOW) end
    if item.state=='READY' then line('No declared conflicts.',nil,COLOR_GREY) end
    local function dependencies(key,map)
        local ids={}
        for id in pairs(map) do ids[#ids+1]=id end
        table.sort(ids)
        for _,id in ipairs(ids) do line(key,id..' '..map[id],COLOR_GREY) end
    end
    dependencies('Required',r.requires)
    dependencies('Optional',r.optional)
    dependencies('Conflicts',r.conflicts)
    for _,s in ipairs(r.exclusive) do line('Exclusive',s,COLOR_GREY) end
    if r.id=='anvilweave' then
        line('Shared library for registered mods.')
        line('Select a mod to check its dependencies.')
        line('See Discovery for unregistered packages.')
    elseif #r.configKeys>0 then line('Settings',table.concat(r.configKeys,', '),COLOR_GREY) end
end

local function setting_lines(item,line)
    local f=item.field
    line('',item.owner..'/'..item.setting)
    line('Current',tostring(item.value),COLOR_GREY)
    line('Default',tostring(f.default),COLOR_GREY)
    if f.help then line('',f.help) end
    if f.min or f.max then line('Bounds',(f.min or '...')..' - '..(f.max or '...'),COLOR_GREY) end
    if f.choices then
        local choices={}
        for i,choice in ipairs(f.choices) do choices[i]=tostring(choice) end
        line('Options',table.concat(choices,', '),COLOR_GREY)
    end
    line(item.option and 'Managed by the mod. Ctrl-D restores this option.'
        or 'This fortress only. Save the game to keep changes.',nil,COLOR_GREY)
end

local function feature_lines(item,line)
    local f=item.feature
    line('',f.owner..' / '..f.key)
    if f.error then return line('Error',f.error,COLOR_LIGHTRED) end
    line(f.enabled and 'Enabled' or 'Disabled',nil,f.enabled and COLOR_LIGHTGREEN or COLOR_GREY)
    line('This switch uses the owning mod settings.',nil,COLOR_GREY)
end
local function renderer(m)
    local item,page=m.item,m.pages[m.page].id
    if not item then return end
    -- Large inventories use the existing scrollable text fallback. Avoid
    -- constructing two rows of texture tokens for every file in a big pack.
    if page=='plans' and #item.detail<=4096 then
        return reqscript('internal/anvilweave/plans-view').draw
    end
    if page=='repair' and #item.detail<=4096 then
        return reqscript('internal/anvilweave/repair-view').draw
    end
    if page=='watch' and #item.detail<=4096 then
        return reqscript('internal/anvilweave/watch-view').draw
    end
    if page=='impact' and #item.detail<=4096 then
        return reqscript('internal/anvilweave/impact-view').draw
    end
    if page=='conflicts' and #item.detail<=4096 then
        if m.comparison then return reqscript('internal/anvilweave/conflict-history').draw end
        return reqscript('internal/anvilweave/conflict-center').draw
    end
    if page=='discovery' and item.discovery and #item.detail<=4096 then
        return reqscript('internal/anvilweave/discovery').draw
    end
    if page=='mods' and item.report then return mod_lines end
    if page=='settings' and item.field then return setting_lines end
    if page=='features' and item.feature then return feature_lines end
end

-- Build a scrollable label only when the selected row or the width changes.
-- Third-party IDs, versions, constraints and diagnostics remain verbatim.
local function report(m,width)
    local item=m.item
    local render=renderer(m)
    if not render then return end
    local out={}
    local function line(key,value,pen)
        pen=pen or COLOR_WHITE
        local en,prepared=caption(m,key,pen)
        local top,bottom={},{}
        local function flush()
            for _,t in ipairs(top) do out[#out+1]=t end
            out[#out+1]=NEWLINE
            for _,t in ipairs(bottom) do out[#out+1]=t end
            out[#out+1]=NEWLINE
            top,bottom={},{}
        end
        local function native(s,color)
            for spaces,word in s:gmatch('(%s*)(%S+)') do
                if #top>0 and (#top+#spaces+#word>width or spaces:find('\n')) then flush() end
                local part=#top>0 and spaces..word or word
                for i=1,#part do
                    if #top>=width then flush() end
                    local ch=part:byte(i)
                    top[#top+1]={tile={ch=ch,tile=paper(m),fg=color,write_to_lower=true,top_of_text=true}}
                    bottom[#bottom+1]={tile={ch=ch,tile=paper(m),fg=color,write_to_lower=true,bottom_of_text=true}}
                end
            end
        end
        if prepared then
            for _,g in ipairs(prepared) do
                if #top+g.width>width then flush() end
                for i,h in ipairs(g.tiles) do
                    local row=i<=g.width and top or bottom
                    row[#row+1]={tile={ch=32,tile=host.texpos(h),fg=COLOR_WHITE,keep_lower=true}}
                end
            end
        else native(en,pen) end
        if value then native('   '..value,COLOR_WHITE) end
        flush()
        out[#out+1]=NEWLINE
    end
    render(item,line)
    local view=m.subviews.mod_report
    local old=view.start_line_num or 1
    view:setText(out)
    if old>1 then view:scroll(old-1) end
    m.report_width=width
end

function arrange(m,body)
    layout_keys(m,body)
    local width=math.max(4,body.width-37)
    if m.subviews.mod_report.visible and m.report_width~=width then report(m,width) end
end

function describe(m)
    local v=m.subviews
    layout_keys(m,m.frame_body,true)
    v.mod_report.visible=renderer(m)~=nil
    if v.mod_report.visible then
        v.detail.visible=false
        v.mod_report.start_line_num=1
        report(m,math.max(4,m.frame_body.width-37))
    end
end

function install(m)
    m.lines={}
    m:addviews{
        Key{view_id='exit',label='Back',key='LEAVESCREEN',on_activate=function() m:back() end},
        widgets.Label{view_id='mod_report',frame={t=9,l=34,r=0,b=5},visible=false,
            auto_height=false,scroll_keys={},text=''},
    }
    local v=m.subviews
    v.list.onRenderBody=render_list
    v.title.onRenderBody=function(self,dc)
        local width=self.frame_body.width
        local bg=art.drawBand(dc,m.atlas.hub.cursor,0,0,width)
        if m.comparison and m.item and not m.item.delta and not m.item.package and not m.item.file then
            label(m,dc,2,0,m.item.title,COLOR_YELLOW,width-3,bg)
        elseif m.item or m.pages[m.page].owner then
            text(dc,2,0,self.text,COLOR_YELLOW,width-3,bg)
        else label(m,dc,2,0,m.pages[m.page].id,COLOR_YELLOW,width-3,bg) end
    end
    v.heading_line.visible=false
end

function updatePage(m,heading,items)
    local v,page=m.subviews,m.pages[m.page]
    local mods=page.id=='mods'
    local height=(mods or page.id=='conflicts' or page.id=='impact' or page.id=='watch' or page.id=='repair' or page.id=='plans') and 4 or 3
    if v.list.row_height~=height then
        v.list.row_height=height
        v.list:updateLayout()
    end
    m.subtitle,m.counts,m.preview_counts=heading,nil,nil
    if page.id=='settings' then
        m.entries=#items
        m.subtitle=nil
        return
    end
    if m.query and m.query~='' then return end
    if page.id=='plans' and items[1] then
        local r=items[1].plans
        if r then
            m.counts={#r.plans,r.blocked,r.omitted}
            m.preview_counts='plans'
        end
    elseif page.id=='repair' and items[1] then
        local r=items[1].repair
        m.counts={#r.items,r.blocked,r.warnings}
        m.preview_counts='repair'
    elseif page.id=='watch' and items[1] then
        local r=items[1].watch
        if m.watch_only then
            m.counts={r.review.counts.check,r.review.counts.blocked,r.review.counts.lost}
            m.preview_counts='affected'
        else
            m.counts={#r.mods+#r.host,r.counts.blocked,r.counts.lost}
            m.preview_counts='watch'
        end
    elseif page.id=='impact' and items[1] then
        local s=items[1].summary
        if s then
            m.counts={s.planned,s.blocked,s.lost}
            m.preview_counts=true
        end
    elseif mods and items[1] then
        local s=items[1].summary
        m.counts={s.registered,s.blocked,s.warnings}
    elseif page.id=='features' then
        m.entries=#items
        m.subtitle=nil
    end
end

local counters={'registered','blocked','warnings'}
local repair_labels={'Issues','blocked','warnings'}
local plan_labels={'Shown','blocked','Unlisted'}
local affected_labels={'Retest','New blocks','Opt. loss'}
local watch_labels={'Changed','New blocks','Opt. loss'}
local preview_labels={'Planned','New blocks','Opt. loss'}
local icons={'layers','stop','warn'}
function paint(m,dc)
    local hub,w,h=m.atlas.hub,m.frame_body.width,m.frame_body.height
    local bar=m.bar or h-4
    art.drawRule(dc,hub.rule[1][1],0,2,w-1,2)
    art.drawRule(dc,hub.rule[1][1],0,bar,w-1,bar)
    art.drawRule(dc,hub.rail[1][1],30,6,30,bar-1)
    if m.subviews.message.visible then return end
    if m.pages[m.page].id=='settings' then
        local query=m.query and m.query~='' and m.query
        local space=w-20
        local width=query and space//2 or space
        if m.scope then text(dc,1,3,m.scope,COLOR_WHITE,width,paper(m))
        else label(m,dc,1,3,'All mods',COLOR_WHITE,width) end
        if query then
            art.drawSprite(dc,width+2,3,hub.find)
            text(dc,width+6,3,query,COLOR_GREY,space-width-5,paper(m))
        end
        label(m,dc,w-17,3,'Entries',COLOR_GREY,8)
        text(dc,w-8,3,tostring(m.entries),COLOR_WHITE,7,paper(m))
    elseif m.comparison and not (m.query and m.query~='') and m.subtitle then
        label(m,dc,1,3,m.subtitle,m.comparison.report and m.comparison.report.partial and COLOR_YELLOW or COLOR_WHITE,w-2)
    elseif m.counts then
        local names=m.preview_counts=='plans' and plan_labels or m.preview_counts=='affected' and affected_labels or m.preview_counts=='watch' and watch_labels or m.preview_counts=='repair' and repair_labels
            or m.preview_counts and preview_labels or counters
        for i,n in ipairs(m.counts) do
            local x=(i-1)*w//3+1
            local icon=i>1 and n==0 and 'quiet_'..icons[i] or icons[i]
            art.drawSprite(dc,x,3,hub[icon])
            label(m,dc,x+4,3,names[i],COLOR_WHITE,10)
            local color=i==1 and COLOR_WHITE or n==0 and COLOR_GREY or i==2 and COLOR_LIGHTRED or COLOR_YELLOW
            text(dc,x+15,3,tostring(n),color,5,paper(m))
        end
    elseif (m.pages[m.page].id=='impact' and not m.impact_plan or m.pages[m.page].id=='plans')
            and (not m.query or m.query=='') and m.item then
        label(m,dc,1,3,m.subtitle,COLOR_GREY,w-2)
    elseif m.subtitle then
        text(dc,1,3,m.subtitle,COLOR_GREY,w-2,paper(m))
    else
        label(m,dc,1,3,'Entries',COLOR_GREY,8)
        text(dc,10,3,tostring(m.entries),COLOR_WHITE,6,paper(m))
    end
end
