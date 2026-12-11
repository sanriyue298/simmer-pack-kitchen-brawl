# 咕嘟便当 2.0：厨王背包乱斗（Simmer Pack: Kitchen Brawl）— 研发进度与分阶段计划

**最后更新**：2026-12-11 · **线上基准**：TapTap `v1.0.0 (100)` → `v1.1.0 (110)` → `v1.2.0`（Phase 1）→ **`v2.0.0 (200)`（Phase 2 + Phase 3 UI 大改版与正式签名 APK 完成）** · **工作区根目录**：`D:\2 GAME` · **规范总纲**：`GEMINI.md` · **核心策划**：`docs/GDD_V2.md`

---

## 一、【已完成】M0～M6 全量里程碑（核心引擎 / 实时对战舞台 / 拼袋商店复盘 / 商业声景 / 大厅·主厨·图鉴·天赋树 / 专属传说手绘·安全区适配·Android 签名发版）

### ✅ M0：独立工作区与资产就位
- 建立独立工作区 `D:\2 GAME`，复用便携版 Godot 4.7.2（[open-godot.cmd](file:///D:/2%20GAME/open-godot.cmd)），落盘 [GEMINI.md](file:///D:/2%20GAME/GEMINI.md)、[GDD_V2.md](file:///D:/2%20GAME/docs/GDD_V2.md)、[project.godot](file:///D:/2%20GAME/game/project.godot) 与 [main.tscn](file:///D:/2%20GAME/game/scenes/main.tscn)。
- 迁入已清尘精修的全部 **29 张手绘 PNG**（`bg_kitchen.png` + 8 张食客 + 20 张基础料理），已通过 Godot `--import`。

### ✅ M1：实时自走棋核心引擎与全量平衡验证
- **核心纯逻辑层（5 个脚本，0 UI 依赖）**：
  - [v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)：`6×5` 拼格类型、形状与 ★星标同步旋转算法、6 大状态、料理/格子袋/配方/主厨/食客/战斗事件与 DPS 统计数据结构。
  - [item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)：**20 种基础料理 + 12 种跨食材传说融合料理 + 12 条双向融合配方 + 4 种功能格子袋 + 3 位主厨职业 + 8 项主厨秘技 + 10 关食客/挑食 Boss（含无尽缩放）**。
  - [bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)：`6×5` 拼袋扩容（暖木/疾风/糖霜/聚宝）、多格旋转/同星合成、★星标邻格图谱与金色跨食材自动融合检测/执行。
  - [battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)：60Hz 确定性实时自走棋引擎（支持逐帧实时演出与无头批量仿真），涵盖独立 CD、火候/耐力消耗与溢出伤害、🔥炙烤/🍯甜蜜/🌶️辛香/🍀幸运/🧊凉掉/🪙招财、3 位主厨被动、食客挑食反击、18 秒破盾狂热加时与逐料理 DPS 统计。
  - [run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd)：**5 颗口碑红心生命制**（单关败北扣 1 心领安慰金续调背包，战后自动触发融合进化）、5 格商店（4 料理 + 1 格子袋）、单品锁定、随机半价特惠、2 金提前催熟融合、过关利息与完整 `to_dict/from_dict` 断点存档。
- **自动化验证结果**（[test_runner_v2.gd](file:///D:/2%20GAME/game/tests/test_runner_v2.gd)）：
  - `check_scripts_compile.gd`：**6 / 6 脚本 0 错**；
  - `test_runner_v2.gd`：**62 / 62 项全绿**；
  - **90 局三主厨模拟（每主厨 30 局）**：
    - 波波（烘焙快攻）：**63.3%** 通关率 · 均融合 `4.80` 次
    - 露露（甜点护盾）：**83.3%** 通关率 · 均融合 `4.70` 次
    - 阿福（招财暴击）：**73.3%** 通关率 · 均融合 `5.33` 次
    - 综合 10 关通关率：**73.3%（66/90）** · 平均单场战斗时长：**10.7 秒** · 局均融合传说料理：**4.94 道**。

### ✅ M2：厨房实时对战舞台与强打击感演出
- **表现层新增与接入（4 个脚本 + 主场景，未改动 `scripts/core/` 核心数值）**：
  - [ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd)：暖绘本烘焙色板（`#4B2E20` 暖可可描边）、`Noto Sans SC / Microsoft YaHei UI` 无方块字中文 `Theme`、纹理缓存、4 阶稀有度与流派样式，以及全套自绘矢量小图标（6 大状态/红心/护盾/星芒，零 Emoji 依赖）。
  - [dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)：支持 `1×1 / 1×2 / L形3格 / 2×2` 多形态料理拼片、12 道融合传说料理**双素材叠绘 + 双层传说流光金框 + 传说角标**、战斗实时**水波上升 + 扇形弧线冷却扫光**、触发 Q 弹脉冲、火候不足红闪抖动与气泡提示、外缘 `☆/★` 激活星标与自适应完整中文名标签。
  - [kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)：顶部 `38%` 暖光烘焙吧台舞台，涵盖关卡/Boss 标、5 颗口碑红心、计时与 18 秒狂热加时燃红标、`1× / 2×` 倍速按钮、主厨与食客对阵、口碑/护盾/火候/饱食度/挑剔盾条、食客挑食蓄力预警环与红光脉动、6 大状态实时角标栏、跨屏不裁切美食抛物线弹丸与渐变彗星拖尾、食客轮廓闪白 Shader + Q 弹受击形变、暴击大字 + 冲击环 + 舞台微震及动态 `COMBO` 燃爆计数器。
  - [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd) 与 [main.tscn](file:///D:/2%20GAME/game/scenes/main.tscn)：可直接运行的 `720×1280` 实时对战试玩入口（含 3 主厨切换、3 套演示阵容含普通/Boss/传说融合/L形大锅，以及支持 `--m2-capture=<dir>` 自动实机截屏验收）。
- **验收结果**：
  - `check_scripts_compile.gd`：**10 / 10 脚本 0 错**；
  - `test_runner_v2.gd`：**62 / 62 项全绿**（核心战斗数值 100% 保持原样）；
  - **Godot 4.7.2 Vulkan Forward Mobile 实机 `720×1280` 截屏核验**：备战传说融合态、第 3 关嗜甜猫 Boss 实时弹丸与 CD 扫光态、第 6 关喷火小幼龙 2× 极速多弹齐射 + 受击闪白 + 暴击大字 + 护盾格挡态均确认**无截断、无重叠、无任何方块字**。

### ✅ M3：6×5 拼袋便当盘、金色融合线、商店博弈与战后 DPS 复盘
- **表现层新增与完整局内闭环（3 个新脚本 + `dish_tile_v2.gd` 微调 + `main.gd` 全面串联，`scripts/core/` 零改动）**：
  - [bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)：`6×5` 木质便当盘完整交互层，区分未解锁暗槽与 **暖木 / 疾风 / 糖霜 / 聚宝** 4 种功能格及左侧图例/秘技栏；支持格子袋拼装边界高亮预览、旋转与一键拼袋；支持盘内拖拽/同星合成/旋转/收进备菜区；选中或拖拽实时点亮 `☆/★` 星标联动光束；相邻配方自动拉出**流动金色虚线 + 可点击融合预告徽章**并支持 **2 金提前催熟**；顶栏展示解锁格数、联动数与**火候收支提示**（绝不剧透预计分），并完整承接战斗期水波/扇形冷却与弹丸发射坐标。
  - [shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)：经济顶栏（金币/过关利息/免费或 2 金刷新/`开餐！`主按钮）、**5 格商店**（4 料理 + 1 专属格子袋槽，含单品自绘矢量小锁锁定、`50% OFF` 半价红签、4 阶稀有度光效边框、格子袋缩略形状预览与「可融合!/可升星」智能角标）、**4 格备菜区**（点击自动摆盘或拖拽上盘）及动态高亮的**拖拽出售区**（实时显示回收 60% 金币数）。
  - [battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd)：全屏绘本复盘弹窗，包含**战后传说融合进化揭晓卡片**（双素材缩略 + 传说大菜落盘摘要）、胜负横幅与 **5 颗口碑红心反馈**（败北扣心动画与安慰金币明细）、**逐料理 MVP 贡献排行榜**（MVP 皇冠标 + 美味伤害/护盾/掉金分段进度条 + 触发/暴击统计）、**主厨秘技 3 选 1** 与 **10 关通关（无尽模式入口）/ 5 心失败重开结算**。
  - [dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd) 与 [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)：补齐选中/星标目标高亮态与透传交互；以 `RunStateV2` 驱动完整第 1 关～第 10 关及无尽模式局内循环、跨组件浮动拖影（商店→棋盘/备菜区、备菜区↔棋盘、棋盘/备菜区→出售区）、快捷键 `R`/右键旋转、3 主厨一键切换开局，以及 `--m3-capture=<dir>` 自动实机截屏验收流程。
- **验收结果**：
  - `check_scripts_compile.gd`：**13 / 13 脚本 0 错**；
  - `test_runner_v2.gd`：**62 / 62 项全绿**（核心战斗与 90 局平衡数值 100% 保持原样）；
  - **Godot 4.7.2 Vulkan Forward Mobile 实机 `720×1280` 4 态截屏目视核验**：备战拼袋+流动金色融合线+锁定/半价商店态、聚宝木盒拼袋模式态、第 3 关战后双传说融合揭晓+MVP 贡献复盘榜态、主厨秘技 3 选 1 态均确认**无重叠、无截断、无方块字**。

### ✅ M4：商业级声景与全套交互/战斗音效
- **音频资产与授权（`game/assets/audio/`，100% 原创程序化声学合成 / CC0-1.0 自由商用）**：
  - [generate_audio_v2.py](file:///D:/2%20GAME/tools/generate_audio_v2.py) 与 [AUDIO_LICENSE.md](file:///D:/2%20GAME/game/assets/audio/AUDIO_LICENSE.md)：可复现离线合成全部 **17 个立体声 16-bit WAV** 资产并记录 CC0-1.0 商用授权与声学参数。
  - **2 首同拍位无缝循环 BGM**（F 大调 · 3/4 拍 · 114 BPM · 16 小节 · `25.263s` · 环形立体声混响 · 首尾差 `0.000000` · Godot `LOOP_FORWARD` 烘焙）：
    - `bgm_prep.wav`：法式烘焙屋温暖治愈华尔兹（毛毡电钢七和弦 + 巴黎手风琴柔美主旋律 + 拨弦低音提琴 + 尼龙吉他分解 + 轻柔军鼓刷 + 钢片琴点缀）；
    - `bgm_battle.wav`：同调同动机开战轻快变奏（明亮手风琴 + 马林巴/钢片琴跳奏对位 + 行走贝斯 + 卡洪鼓/木鱼/军鼓刷厨房节拍），支持备战↔战斗**同拍位平滑交叉淡入淡出**。
  - **15 个交互与战斗音效 WAV**：木块落格、旋转咔哒、拉金线叮咚、传说融合金鸣、五声音阶打击基音、暴击重锤、食客反击警示、护盾格挡、破盾清脆声、金币哗啦、过关欢呼、失利叹息、拼袋扩容、轻木点击与操作受阻提示。
- **音频总控、顶栏独立开关与声画同步（`scripts/core/` 零改动）**：
  - [audio_manager_v2.gd](file:///D:/2%20GAME/game/scripts/ui/audio_manager_v2.gd)：双轨等功率同拍位 BGM 交叉淡化、12 路 SFX 并发池 + 防叠爆短节流、**C 大调五声音阶递增连击**（`C-D-E-G-A-C+-D+-E+`）及独立 BGM / SFX 静音与音量偏好持久化（`user://audio_settings_v2.cfg`）。
  - [ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd) 与 [kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)：新增绘本矢量音符/喇叭图标（含静音红斜杠、零 Emoji），精调 `720px` 顶栏接入独立的「音乐」与「音效」开关，并完成战斗弹丸命中连击/暴击重锤、食客蓄力 `78%` 反击警示、护盾格挡/破盾、掉金与胜负声画同步。
  - [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)：串联全套备战交互音效（落格、旋转、新增金色融合线侦测叮咚、提前催熟与战后传说融合金鸣、买卖刷新金币哗啦、拼袋扩容、锁单/切主厨/选秘技与受阻提示）、备战↔战斗 BGM 平滑切换及 `--m4-capture=<dir>` 实机截屏验收。
- **验收结果**：
  - `check_scripts_compile.gd`：**14 / 14 脚本 0 错**；
  - `test_runner_v2.gd`：**79 / 79 项全绿**（含原有 62 项核心逻辑与 90 局三主厨平衡 100% 保持原样 + 新增 17 项 M4 音频资源、无缝循环、五声音阶音高递增与偏好持久化单测，0 运行报错）；
  - **Godot 4.7.2 Vulkan Forward Mobile 实机 `720×1280` 顶栏双态截屏核验**：开启态与静音态顶栏 6 枚胶囊/按钮（关卡/BOSS、5 红心、计时、音乐、音效、倍速）排布紧凑均衡，确认**无重叠、无截断、无方块字**。

### ✅ M5：完整手游大厅、3 主厨选择、配方图鉴与厨房天赋树
- **持久化局外存档与无侵入天赋注入（1 个核心新脚本 + 2 个核心微调）**：
  - [meta_profile.gd](file:///D:/2%20GAME/game/scripts/core/meta_profile.gd)：纯逻辑局外持久化存档管理器（`user://meta_profile_v2.json`，支持测试隔离路径），完整记录 **厨神星（`chef_stars`/`total_stars_earned`）**、**4 项永久厨房天赋等级（备用零钱罐·初始金币 / 旺火灶台·火候上限与回复 / 星厨刀工·开战幸运暴击 / 熟客折扣券·半价率与刷新减费，各 0～5 级）**、**32 道料理 + 12 条融合配方解锁进度**、最高关卡/最高连击/各主厨通关次数，以及**防重复领取厨神星结算机制**与 `active_run` **局中断点续玩存档**。
  - [run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd) 与 [battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)：通过可选 `meta_bonuses: Dictionary = {}` 参数将永久天赋干净注入新开局与战斗引擎（并持久化于断点存档），默认空字典时原有 90 局三主厨平衡基准 **100% 保持原值**。
- **完整手游外围界面闭环（4 个 UI 新脚本 + 3 个 UI 串联）**：
  - [lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)：暖绘本烘焙屋主大厅（厨神星/最高记录/图鉴总进度顶栏、标题横幅与全局天赋加成条、当前主厨卡、高亮显示主厨/关卡/红心/金币摘要的「继续营业」与「开始营业」按钮、覆盖断点二次确认、底部 4 功能入口，以及内嵌「厨房设置与存档管理」弹窗含音乐/音效独立开关与音量滑块）。
  - [chef_select_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/chef_select_view_v2.gd)：**3 主厨选择页**（波波 / 露露 / 阿福），完整对比流派、被动、含天赋加成的初始金币、通关次数、2 道初始招牌料理及**真实 `6×5` 迷你初始便当盘预览**（含 2 格疾风/糖霜/聚宝专属色块与初始摆位）。
  - [codex_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/codex_view_v2.gd)：**食谱与料理图鉴页**，双页签支持 **32 道料理（按全部/烘焙/甜品/香料/招财/传说筛选）** 与 **12 条传说融合配方**；未解锁条目以**深可可剪影轮廓 + 融合流派线索提示**呈现，底部固定详情面板展示完整数值与配方关系。
  - [talent_tree_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/talent_tree_view_v2.gd)：**厨房永久天赋树页**，展示厨神星余额、总进度、4 大永久天赋 5 星进度条、当前→下一级效果对比与扣星一键升级声画反馈。
  - [battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd) 与 [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)：通关/失败结算页新增本局厨神星奖励明细条与「返回大厅」按钮；备战盘顶栏接入「< 回大厅」一键保存断点返回，并在火候收支计算中同步天赋回复加成；主入口默认启动进大厅，全程自动同步图鉴解锁与断点存档，并接入 `--m5-capture=<dir>` 实机截屏验收流程。
- **验收结果**：
  - `check_scripts_compile.gd`：**19 / 19 脚本 0 错**；
  - `test_runner_v2.gd`：**122 / 122 项全绿**（含原有 62 项核心逻辑与 90 局三主厨平衡 100% 保持原样 + 17 项 M4 音频单测 + 新增 43 项 M5 局外存档、天赋升级与注入、图鉴解锁、防重领厨神星结算与跨实例断点续玩单测）；
  - **Godot 4.7.2 Vulkan Forward Mobile 实机 `720×1280` 6 态截屏目视核验**：主大厅断点续玩态、设置与存档管理弹窗态、3 主厨选择与 6×5 迷你棋盘预览态、料理图鉴（已解锁+剪影）态、传说融合配方线索态、厨房永久天赋树态均确认**无重叠、无截断、无方块字**。

### ✅ M6：12 张专属传说融合手绘补全、终极平衡与移动端打包上架
- **专属绘本美术与抠图精修管线（`256×256` RGBA 透明 PNG，暖可可 `#4B2E20` 描边，零白边零杂点）**：
  - [refine_sprites_m6.py](file:///D:/2%20GAME/tools/refine_sprites_m6.py) 与 [craft_remaining_m6_art.py](file:///D:/2%20GAME/tools/craft_remaining_m6_art.py)：连通域去背、内孔精准抠除、暖可可边缘去白晕、孤立杂点清零、预乘 Alpha 居中缩放（`220×220` 居中于 `256×256`）与三底色（奶油/深可可/棋盘格）质检拼图工具。
  - **12 张传说融合专属 PNG**（`game/assets/sprites/dishes/<id>.png`）：`molten_butter_oven`、`caramel_mille_feuille`、`hurricane_skillet`、`berry_cloud_sundae`、`forest_honey_jelly`、`royal_gold_palace`、`star_spice_mill`、`inferno_chili_wok`、`kyoto_matcha_cup`（前 9 张由 `image-generator` 绘本原画精修）、`fortune_treasure_boat`、`michelin_codex`、`uji_berry_parfait`（后 3 张于生图配额 429 期间基于原手绘素材 4× 超采绘本水彩精绘，均已三底色目视核验）。
  - **3 位主厨头像立绘**（`game/assets/sprites/chefs/`：`bobo.png` / `lulu.png` / `afu.png`）及 **品牌与打包视觉资产**（`game/assets/branding/`：`app_icon.png` 512×512、`app_icon_fg.png` & `app_icon_bg.png` 432×432、`boot_splash.png` 720×1280）。
  - **全面替换临时显示**：更新 [v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)、[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)、[codex_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/codex_view_v2.gd)、[battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)、[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd) 与 [chef_select_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/chef_select_view_v2.gd)，全链路改用专属传说贴图与主厨立绘（并保留贴图缺失回退保护）。
- **刘海屏安全区适配、应用图标/启动图与 Android 签名打包**：
  - [project.godot](file:///D:/2%20GAME/game/project.godot)：接入 `app_icon.png` 与 `boot_splash.png`、`config/version="2.0.0"`。
  - [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd) 与 [shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)：接入 `DisplayServer.get_display_safe_area()` 移动端安全区换算（`compute_safe_insets` 含异常上限保护、支持 `--safe-area-sim` 桌面模拟验收），背景边到边铺满无黑边，并将商店卡牌内部排布升级为自适应高度响应，确保异形屏上下收窄后零重叠。
  - **导出模板、证书与构建验证**：将 Godot `4.7.2.stable` Android 导出模板精准拉取并 CRC 校验落盘至 D 盘（`D:\first game\tools\godot\editor_data\export_templates\4.7.2.stable\`，零写入 C 盘大文件）；生成独立签名密钥库 `D:\2 GAME\keystore\simmer_pack_release.keystore` 并配置 [export_presets.cfg](file:///D:/2%20GAME/game/export_presets.cfg)（含 `Android Release APK` 与 `Android Release AAB`，包名 `com.simmerpack.kitchenbrawl`，`arm64-v8a` + `armeabi-v7a`，`edge_to_edge=true`）。
  - **实测导出产物**：成功通过命令行导出 [SimmerPack_v2.0.1_release.apk](file:///D:/2%20GAME/build/android/SimmerPack_v2.0.1_release.apk)（`v2.0.1 / versionCode=201`，`56.95 MB`，切换至 `gl_compatibility` OpenGL ES 3.0 彻底消除 Android 真机 Vulkan 2D 扫描花屏/撕裂），经 Android SDK `apksigner verify` 验证通过 **APK Signature Scheme v2 + v3**（RSA 2048-bit）；同步记录 AAB 的 Godot Gradle 8.11.1 构建需切换 JDK 17/21 与可连 Gradle 仓库网络（本机当前为 OpenJDK 25 且直连 `services.gradle.org` 超时）。
- **Android 真机实测勘误与 `20:9` 全面屏深度优化（`v2.0.1`）**：
  - **渲染器修复**：[project.godot](file:///D:/2%20GAME/game/project.godot) 切换 `renderer/rendering_method` 与 `renderer/rendering_method.mobile` 为 `gl_compatibility`（OpenGL ES 3.0），根治部分安卓 GPU 在 Vulkan Mobile 下的 2D 横向撕裂/花屏带；
  - **零方块字与 CJK 换行**：[ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd) 扩充 Android 原生中文字体回退链（`Noto Sans CJK SC` / `MiSans` / `HarmonyOS Sans SC` / `Droid Sans Fallback`），新增 `draw_cjk_multiline()`（启用 `BREAK_GRAPHEME_BOUND | BREAK_ADAPTIVE` 彻底消除图鉴底部与主厨被动中文截断），清除 [codex_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/codex_view_v2.gd) 全角 `？？？`（改为「未知料理」）及 [bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd) 的 `★联动`（改为「星标联动」）；
  - **图鉴真裁剪平滑滚动与 `20:9` 屏平衡**：[codex_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/codex_view_v2.gd) 引入 `clip_contents = true` 子画布使第 7 行自然露出边缘 + 底部「上下滑动查看更多」提示 + 加粗滚动条；[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)、[talent_tree_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/talent_tree_view_v2.gd)、[chef_select_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/chef_select_view_v2.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd) 与 [shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd) 全面适配 `20:9` 全面屏纵向留白、补回便当盘左右功能格与秘技栏，并优化移动端「旋转」按钮文案。
- **上架指南与终极验收**：
  - 落盘 [store_checklist.md](file:///D:/2%20GAME/docs/store_checklist.md)（TapTap / Google Play 上架合规清单、签名打包命令、商店文案与 5 张高转化宣传截屏构图建议）。
  - `check_scripts_compile.gd`：**19 / 19 脚本 0 错**；
  - `test_runner_v2.gd`：**142 / 142 项全绿**（零天赋 90 局三主厨基准 `73.3%` 稳健不变；满级天赋 `Lv.5×4` 15 局对照通关率 `86.7%`，新增 20 项 M6 专属贴图尺寸/透明角、品牌图、安全区换算、导出预设与终局平衡单测）；
  - **Godot 4.7.2 Vulkan Forward Mobile 实机 `720×1280` 4 态截屏目视核验**：3 主厨立绘选择页、44/44 图鉴传说精绘页、传说大菜满盘实时备战态、以及模拟刘海+手势条安全区态均确认**无重叠、无截断、无方块字**。

### ✅ v1.1.0（versionCode = 110）：TapTap 首次中型更新（核心玩法深化 · 难度递进 · 全量漏洞修复 · 手游成熟度打磨）
- **线上兼容与基线保护**：
  - 先行将 TapTap 已上架的 `v1.0.0 (100)` 基线完整提交并打标签 `v1.0.0`（commit `4d599cb`），严格锁定包名 `com.simmerpack.kitchenbrawl`、应用名 `咕嘟便当`、同款发布密钥库与 `gl_compatibility`（OpenGL ES 3.0）渲染器，递增 `versionCode` `100 → 110`（`versionName = "1.1.0"`），支持 TapTap 无缝覆盖升级。
  - [meta_profile.gd](file:///D:/2%20GAME/game/scripts/core/meta_profile.gd)：升级至 `PROFILE_VERSION = 2`，新增 `v1.0.0 → v1.1.0` 无损自动迁移（老玩家自动跳过首局引导、已通关玩家直接解锁 `1★` 米其林进阶，保留全部厨神星/天赋/图鉴/局中断点），落盘改为 `.tmp` 原子写入 + `.bak` 自动灾备恢复，动态化主厨通关字典并修复无尽融合累计计数。
- **P0 / P1 / P2 漏洞、套利与手感全面根治**：
  - [v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)、[run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd) 与 [bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)：
    - 修复半价商品买进卖出无限刷金币套利（新增 `DishInstance.paid_cost`，售价严格封顶于实付成本）；
    - 持久化 `rng.state` 彻底堵死重开游戏刷新复读漏洞；
    - 修复备菜区 4/4 满格时战后传说融合产物被静默丢弃的问题（支持溢出格保留与读档无损恢复），并新增 `buy_offer_to_board()` 支持备菜满时直接从商店拖买上盘；
    - 商店格子袋刷新改为仅刷存在合法摆位的格子袋（满盘或无适配槽位自动标售罄）；
    - 修复无尽模式第 11 关起食客饱食/攻击/护盾断崖回落问题（严格单调递增于第 10 关）。
  - [shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)、[codex_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/codex_view_v2.gd)、[talent_tree_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/talent_tree_view_v2.gd)、[battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd)、[ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd) 与 [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)：
    - 商店锁单触控热区扩大至 `38×38`；新增拖拽中底部大号「旋转」悬浮按钮方便单手触屏；
    - 修复 7 字传说料理名（如「皇家金箔甜品殿」）标签截断、图鉴多段伤害显示（如 `16(2×8)`）与天赋树 CJK 换行；移除通关弹窗无效切主厨按钮；
    - 接入 `StyleBoxFlat` 静态缓存池与大厅/商店空闲 `15Hz` 重绘节流大幅降低安卓发热；接入安卓实体返回键分级响应（弹窗→备战暂停/回大厅→大厅二次确认退出）。
- **新增玩法深度（主厨主动大招 · 递进难度与真 Boss · 关间厨房奇遇 · 实时详情与首局轻引导）**：
  - **战斗中主厨主动必杀技 + 自动释放开关**（[battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)）：每场战斗随时间与连击充能，满 100% 可一键释放 1 次大招（波波「炽焰爆炒」清凉掉/解冻 + 3.8s 零耗火候 + 3 发火球；露露「圣霜甜盾」高额甜盾 + 回口碑 + 护盾反击；阿福「金雨满堂」+3 金币 + 必定暴击金雨），支持「手动释放 / 自动释放」一键切换并持久化偏好。
  - **难度递进与米其林星级（`0★～5★`）+ 4 大 Boss 专属机制**（[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)、[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)）：收紧第 3～10 关节奏，正式实装 4 大 Boss 机制（第 3 关「挑食霜冻」冰封料理且可被炙烤融冰、第 6 关「龙息咆哮」清炙烤+重击+叠盾、第 8 关「皇家冰盾反震」、第 10 关「暴食二阶段」提速叠盾但暴击易伤 +25%）；通关后逐级解锁 `1★～5★` 进阶难度（含红心收紧、开局凉掉、狂热提前与最高 `+100%` 厨神星加成）。
  - **8 大关间厨房奇遇事件**（[event_modal_v2.gd](file:///D:/2%20GAME/game/scripts/ui/event_modal_v2.gd)）：第 2/4/7 关及无尽每 4 关触发 3 选 1 原创事件（铁匠灶台改造师、深夜食材摊、口碑救星熟客、秘传香料瓶、格子袋清仓车、米其林赌局、神秘秘技盒、打烊休整站），完整支持 `EVENT_SELECT` 断点存档恢复。
  - **成熟度打磨与交互升级**（[dish_inspector_popup.gd](file:///D:/2%20GAME/game/scripts/ui/dish_inspector_popup.gd)、[tutorial_overlay_v2.gd](file:///D:/2%20GAME/game/scripts/ui/tutorial_overlay_v2.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)）：新增实时料理数值详情/状态规则/秘技百科弹窗、0.55s 金色融合汇聚动效、新玩家 4 步可跳过首局气泡轻引导、大厅「主厨更新黑板报 (`v1.1.0`)」与合规隐私说明弹窗。
  - **v1.1.0 实机反馈二次精修（手绘主厨立绘 · 20:9 大棋盘重构 · 拖拽互换 · 安卓缺字根治）**：
    - **三位主厨水彩绘本重绘**（`game/assets/sprites/chefs/`：`bobo.png` / `lulu.png` / `afu.png`）：彻底淘汰旧版程序几何多边形头像，重绘暖可可 `#4B2E20` 手绘描边 + 日系绘本水彩半身像并经三底色透明抠图质检，与食客/料理画风完全统一；
    - **全屏布局重构与大棋盘释放**（[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[dish_inspector_popup.gd](file:///D:/2%20GAME/game/scripts/ui/dish_inspector_popup.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：移除吃掉 30% 宽度的左右常驻杂乱侧栏，将「功能格加成/规则」收拢为顶栏「规则」一键速查弹窗，将「主厨秘技」与「金色融合线」整合为棋盘上方单条紧凑横排标签条，并改为响应式竖向预算 + `cell_px` 上限提升至 `108px`，`20:9` 全面屏下中央 `6×5` 便当格面积直接扩大约 **2 倍**；
    - **原子化拖拽直接互换**（[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：支持棋盘内同/异形料理直接互拖换位（含多格腾挪）及备菜区满 4/4 时与棋盘料理直接互换，拖拽预览新增天蓝色「松手互换位置」提示；
    - **安卓缺字方块根治**（[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)）：消除全角标点紧邻英文 `BOSS` 导致的安卓 `□` 缺字问题。
  - **v1.1.0 第三轮品质精修（启动页/安全圆图标 · 锁定交换朝向 · 无缝多格牌面 · 2 星商店 · CC0 原声音乐与拟真打击音效 · 全套 UI 去廉价感升格）**：
    - **启动页与安卓安全圆图标**（[rebuild_branding_v110.py](file:///D:/2%20GAME/tools/rebuild_branding_v110.py)）：将 `app_icon_fg.png` 严格收进 Android 12 `248×248` 安全圆内杜绝顶星被切；重绘上下无缝融合底色的 `boot_splash.png`（全员换上新版手绘水彩波波/露露/阿福 + 传说料理环绕）；
    - **交换锁死原朝向 + 无缝多格一体绘制**（[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)）：`plan_swap_place` 严格锁定被换料理的 `b.rotation` 绝不私自横竖翻转；`1×2 / 2×1 / 2×2 / L3` 改为整块连续无缝矩形/双臂绘制，彻底消灭腰部凹槽与传说内金框竖切线，并同步放大多格插画；
    - **商店低概率直出 2 星 + 全界面独立星级徽章**（[run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd)、[shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)）：第 4 关起按 `6% / 10% / 14%` 刷出 `2★` 闪金商店卡（含同星合成与防套利保护），商店/备菜区/棋盘统一使用独立圆角底色 `★ / ★★ / ★★★` 徽章；
    - **CC0 1.0 原声烘焙屋 BGM & Kenney 真实录采打击音效**（[audio_manager_v2.gd](file:///D:/2%20GAME/game/scripts/ui/audio_manager_v2.gd)、[AUDIO_LICENSE.md](file:///D:/2%20GAME/game/assets/audio/AUDIO_LICENSE.md)）：全面淘汰旧版 Python 合成 WAV，换装 `Cozy Puzzle`（95 BPM 备战 + 118 BPM 战斗 + 胜负短曲）与 Kenney Impact / RPG / Interface 真实录采多变体 Foley 音效；
    - **全套 UI 去廉价感升格**（[ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：参考 GitHub 成熟 Godot 4 UI 方案（`StyleBoxFancy` / `godot-liquid-ui` / `godot-handrow`），引入 3D 立体下沉按钮、果冻高光+白色延迟残影血条/饱食条、软色块压层去“套娃粗框”、精简 HUD 文案以及 1.06× 浮起+速度微倾拖拽手感。
- **v1.1.0 自动化验证与实机交付**：
  - `check_scripts_compile.gd`：**22 / 22 脚本 0 编译错**；
  - `test_runner_v2.gd`：**189 / 189 项全绿**（覆盖旧版存档迁移、`.bak` 灾备恢复、20 道基础菜零套利、RNG 持久化、满备菜直拖上盘、锁定原朝向拖拽互换、低概率 2 星商店直出、CC0 OGG/WAV 音频加载、满盘格子袋过滤、无尽单调递增、4 大 Boss 技能、3 主厨手动/自动大招、8 大厨房奇遇与渲染器防漂移守卫）；
  - **递进难度仿真验证**：
    - `0★` 零天赋 90 局三主厨综合通关率由 `73.3%` 收紧至 **`56.7%`**（波波 `46.7%` / 露露 `76.7%` / 阿福 `46.7%`，平均单场 `10.0s`，局均融合 `5.11` 道）；
    - `0★` 满天赋 `Lv.5×4` 15 局通关率：**`73.3%`**；
    - 米其林星级 0 天赋单调递增梯度（各 30 局）：**`0★ 63.3% → 1★ 60.0% → 3★ 36.7% → 5★ 30.0%`**；
  - **实机渲染截屏巡检**：通过 `--v110-capture` 在 OpenGL Compatibility 下抓取 5 张核心新界面（大厅米其林选星、更新黑板报、料理实时详情、厨房奇遇 3 选 1、战斗必杀就绪态），修复并复检确认 0 重叠、0 截断；
  - **正式签名包**：[SimmerPack_v1.1.0_release.apk](file:///D:/2%20GAME/build/android/SimmerPack_v1.1.0_release.apk)（`v1.1.0 / versionCode = 110`，`apksigner verify` 通过 Scheme v2 + v3）。

### ✅ v1.2.0（2.0 大更新 Phase 1）：视觉材质、绘本字体、物理手感与战斗演出全面升格
- **前置安全基线**：归档 `v1.1.1` 15 项回归修复、防套利与空闲重绘节流补丁（commit `5905883`，195 / 195 全绿）。
- **内嵌 SIL OFL 1.1 开源绘本字体 + 子集化管线**（[build_fonts_v120.py](file:///D:/2%20GAME/tools/build_fonts_v120.py)、[FONT_LICENSE.md](file:///D:/2%20GAME/game/assets/fonts/FONT_LICENSE.md)、[ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd)）：
  - 提取游戏全脚本字符 + GB2312 一级常用 3,755 汉字，子集化生成 `SimmerBody-Medium.otf`（791.2 KB）、`SimmerBody-Bold.otf`（799.6 KB）与 `SimmerDisplay-Heavy.ttf`（578.5 KB，思源宋体 Heavy 展示字），总增量 **2.12 MB**；
  - 全局接入 `FontVariation` + Android 系统字体回退链，彻底告别办公系统字体感与跨机型缺字方块。
- **4 张 CC0 无缝微纹理材质体系**（[build_textures_v120.py](file:///D:/2%20GAME/tools/build_textures_v120.py)、[TEXTURE_LICENSE.md](file:///D:/2%20GAME/game/assets/textures/TEXTURE_LICENSE.md)）：
  - 程序化生成 `tex_paper_grain.png`（水彩纸纹）、`tex_wood_grain.png`（暖木年轮）、`tex_gingham_cloth.png`（暖杏格子布）与 `tex_warm_vignette.png`（柔暖暗角），合计仅 **99.8 KB**；
  - 接入 `ui_theme_v2.gd`、`bag_board_v2.gd`、`shop_bar_v2.gd`、`lobby_view_v2.gd` 与 `kitchen_arena_view.gd`，为卡片、便当盘、商店柜台与舞台提供绘本纸张/木质/织布触感。
- **2D 箔金流光 Shader + 二阶弹簧动力学手感**（[foil_card_2d.gdshader](file:///D:/2%20GAME/game/assets/shaders/foil_card_2d.gdshader)、[spring_dynamics_v2.gd](file:///D:/2%20GAME/game/scripts/ui/spring_dynamics_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)、[shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：
  - 兼容 `gl_compatibility`（OpenGL ES 3.0）的 2D 箔金扫光与伪 3D 微倾 Shader，自动覆盖传说融合料理、2★/3★ 闪金卡及金色融合高亮菜品；商店半价/2★ 卡同步加入斜向金光扫过；
  - 引入 t3ssel8r 二阶弹簧求解器（`SpringDynamicsV2`），驱动浮动拖拽速度微倾、箔金反光联动、以及落格/互换/升星/旋转/开火的 Q 弹挤压回弹。
- **备战期单回合摆盘「撤销（Undo）」**（[run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：
  - 支持最多 16 步纯摆盘撤销（棋盘底栏紧凑「撤销」按钮 + `Ctrl+Z` 快捷键），覆盖移动/旋转/互换/合成/收进与拿出备菜区；
  - 任何商店购买、出售、刷新、拼袋、催熟、开战或读档操作均立即清空撤销栈，严格杜绝 SL 套利。
- **大厅活力化与电影级战斗演出升级**（[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)）：
  - 大厅新增轻摇吊灯暖光晕、上升面包热气粒子、暖杏格子布底纹、主厨轻呼吸待机与绘本大字主标题；
  - 战斗舞台新增**纯视觉 Hitstop 顿帧（0.04s，零侵入 60Hz 纯逻辑仿真）+ 镜头微推**、**0.68s 主厨大招漫画速度线 Cut-in 横幅**、**三时段营业光照（1–3 关晨光早市 / 4–6 关午市蒸汽高峰 / 7 关+ 深夜米其林吊灯）**及**食客三段饱食情绪视觉反馈**（挑剔 `?` / 腮红金星 / 幸福爱心）。
- **Phase 1 自动化验收结果**：
  - `check_scripts_compile.gd`：**23 / 23 脚本 0 编译错**；
  - `test_runner_v2.gd`：**226 / 226 项全绿（0 失败，0 脚本运行错）**；原有 90 局三主厨基准（`66.7%`，均时长 `10.0s`，局均融合 `5.10` 道）与米其林梯度（`0★ 66.7% → 1★ 63.3% → 3★ 43.3% → 5★ 23.3%`）100% 保持原值；新增 `[10/10]` 31 项断言覆盖内嵌字体、4 张微纹理、箔金 Shader、弹簧 180 帧无 NaN 收敛及摆盘撤销/防 SL 边界。

### ✅ v2.0.0 Alpha（2.0 大更新 Phase 2）：三大创新机制 + 第 4 位辛香主厨与 120 局四主厨平衡校准
- **第 4 位主厨「阿椒（爆炒川湘小当家）」与「猛火铁板格」**（[v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)、[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)、[meta_profile.gd](file:///D:/2%20GAME/game/scripts/core/meta_profile.gd)、[craft_ajiao_v200.py](file:///D:/2%20GAME/tools/craft_ajiao_v200.py)）：
  - 新增 `CellKind.SPICE_GRILL`（猛火铁板格：放在其上的料理每次触发额外给食客叠 +1 层辛香）与新格子袋 `pouch_spice`（铁板烤盘）；
  - 注册主厨 `ajiao`（自带 2 格猛火铁板格 + `cinnamon_stick`/`vanilla_pod`；被动：食客每层辛香使全队暴击倍率 `+0.02×`，上限 `+0.60×`；必杀「红油爆锅」：引爆当前辛香层数造成 2× 辛香爆发美味且不清空层数，附赠 +3 层辛香）；
  - 复用 `1024→256` 绘本水彩管线生成透明 RGBA 立绘 [ajiao.png](file:///D:/2%20GAME/game/assets/sprites/chefs/ajiao.png)（四角 Alpha 全 `0` 无白晕），并在 [ui_theme_v2.gd](file:///D:/2%20GAME/game/scripts/ui/ui_theme_v2.gd)、[chef_select_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/chef_select_view_v2.gd)、[lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)、[battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd) 与 [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd) 全面接入 4 主厨切换；`meta_profile.gd` 升级至 `PROFILE_VERSION = 3` 无损自动迁移老存档。
- **创新机制 1：「锅气传导（热链流水线）」**（[v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)、[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)）：
  - 新增随料理旋转同步变换的 `relay_offsets` / `relay_cd_boost`（6 道引擎基础菜 + 4 道传说融合菜配置 `+18%~+28%` 冷却推进），并在 60Hz 仿真中内置单秒每格 `MAX_RELAY_PER_SEC = 3` 防无限死循环保护；
  - 备战期选中/拖拽绘制暖金传导方向箭头，战斗期触发传导在棋盘格子间绘制流动暖金热浪光束。
- **创新机制 2：「不占格调味料 & 招牌菜附魔贴纸（Garnish）」**（[v2_types.gd](file:///D:/2%20GAME/game/scripts/core/v2_types.gd)、[item_catalog.gd](file:///D:/2%20GAME/game/scripts/core/item_catalog.gd)、[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd)、[shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[dish_tile_v2.gd](file:///D:/2%20GAME/game/scripts/ui/dish_tile_v2.gd)、[dish_inspector_popup.gd](file:///D:/2%20GAME/game/scripts/ui/dish_inspector_popup.gd)、[main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)）：
  - 设计 **7 种不占格调味瓶**（焦糖喷枪 / 金箔镊子 / 特辣干碟 / 蜜糖滴管 / 双倍份贴纸 / 扩香石 / 黑胡椒磨瓶），单道料理最多附魔 2 枚不重样风味，支持同星合成与传说融合无损继承、扩香石焊接外缘星标及 `version = 4` 完整断点序列化；
  - 商店新增第 6 专属调味瓶位（`SHOP_GARNISH_SLOT`），备菜区顶栏新增可点击/拖拽撒粉的「调味架」，支持商店直拖附魔、棋盘可附魔目标高亮、牌面风味小徽标与详情弹窗实时展示，并接入奇遇「时光调味罐」与悬赏奖励。
- **创新机制 3：「5 大套餐菜单羁绊（Course Synergy）」+「食客悬赏订单」**（[bag_grid.gd](file:///D:/2%20GAME/game/scripts/core/bag_grid.gd)、[battle_sim.gd](file:///D:/2%20GAME/game/scripts/core/battle_sim.gd)、[run_state_v2.gd](file:///D:/2%20GAME/game/scripts/core/run_state_v2.gd)、[bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[kitchen_arena_view.gd](file:///D:/2%20GAME/game/scripts/ui/kitchen_arena_view.gd)、[battle_recap_modal.gd](file:///D:/2%20GAME/game/scripts/ui/battle_recap_modal.gd)）：
  - 实装 **焦香烘焙坊 / 甜蜜下午茶 / 滚烫川湘宴 / 满汉全席 / 主厨精选** 5 大全局套餐羁绊，备战顶栏实时徽章展示、战斗期生效（含满汉全席传说彩弹演出）；
  - 第 2–9 关备战期自动生成 1 条可选食客悬赏订单（闪电上菜 / 行云流水 / 五星口碑 / 星厨暴击），显示于舞台底栏悬赏条，达成即在结算页发放「小费礼盒」（免费调味瓶或 +3 金币）。
- **Phase 2 自动化验收与 120 局四主厨平衡校准结果**（[test_runner_v2.gd](file:///D:/2%20GAME/game/tests/test_runner_v2.gd)）：
  - `Godot --headless --import`：退出码 `0`；`check_scripts_compile.gd`：**23 / 23 脚本 0 编译错**；
  - `test_runner_v2.gd`：**268 / 268 项全绿（0 失败）**，新增 `[11/11]` 覆盖阿椒与铁板格、锅气传导旋转与防死循环、调味料附魔继承与读档、5 大套餐羁绊触发、第 2–9 关悬赏奖励及 v2→v3 存档无缝迁移；
  - **120 局四主厨平衡模拟（`0★` 零天赋，每主厨 30 局）**：
    - 波波 (`bobo`)：**53.3%**（16/30）· 均关 `9.1` · 均融合 `4.37`
    - 露露 (`lulu`)：**70.0%**（21/30）· 均关 `9.7` · 均融合 `4.93`
    - 阿福 (`afu`)：**63.3%**（19/30）· 均关 `9.9` · 均融合 `5.60`
    - 阿椒 (`ajiao`)：**56.7%**（17/30）· 均关 `9.5` · 均融合 `5.10`
    - **综合通关率**：**60.8%（73/120）** · 平均单场战斗时长：**9.8 秒** · 局均融合传说料理：**5.00 道**；
    - 米其林 0 天赋单调梯度（各 30 局）：**`0★ 70.0% → 1★ 70.0% → 3★ 50.0% → 5★ 46.7%`**；满级天赋（`Lv.5×4`）15 局对照通关率 **`66.7%`**。

### ✅ v2.0.0（versionCode = 200 · Phase 3）：手绘水彩阿椒换装 · 全界面骨架大改版 · 正式签名发版
- **手绘水彩阿椒立绘导入与 4 主厨启动页重建**（[import_ajiao_portrait.py](file:///D:/2%20GAME/tools/import_ajiao_portrait.py)、[rebuild_branding_v110.py](file:///D:/2%20GAME/tools/rebuild_branding_v110.py)）：
  - 将 `2048×2048` 同画风手绘水彩阿椒原画经连通域去背、孤立噪点剔除与预乘 Alpha 超采精修为 `256×256 RGBA` 透明立绘 [ajiao.png](file:///D:/2%20GAME/game/assets/sprites/chefs/ajiao.png)（有效主体框 `216×232`，四角 Alpha 全 `0`，主体占比 `49.43%`）；
  - 重绘 `720×1280` 无缝启动页 [boot_splash.png](file:///D:/2%20GAME/game/assets/branding/boot_splash.png)，纳入全部 4 位水彩主厨（露露 / 波波 / 阿椒 / 阿福）并将副标题同步为「暖火手作便当屋 · SIMMER PACK」。
- **全界面 UI 骨架大改版与局内体验精修**：
  - [chef_select_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/chef_select_view_v2.gd)：彻底取消拥挤的 4 条横卡，重构为「深胡桃木顶梁 + 上方主厨专属大展示台（大尺寸呼吸立绘、流派配色底板、完整不截断的天赋/必杀分栏、2 道初始招牌菜与木纹 6×5 便当盘）+ 底部 4 主厨实木切换托盘」；
  - [lobby_view_v2.gd](file:///D:/2%20GAME/game/scripts/ui/lobby_view_v2.gd)：移除底部说明文案改为右下角极简 `v2.0.0` 水印，清除副标题「自走棋」模板词，新增顶部红白烘焙屋雨棚与黄铜吊链胡桃木实木招牌，并升级「更新公告 (v2.0.0)」黑板报；
  - [bag_board_v2.gd](file:///D:/2%20GAME/game/scripts/ui/bag_board_v2.gd)、[shop_bar_v2.gd](file:///D:/2%20GAME/game/scripts/ui/shop_bar_v2.gd)、[dish_inspector_popup.gd](file:///D:/2%20GAME/game/scripts/ui/dish_inspector_popup.gd) 与 [main.gd](file:///D:/2%20GAME/game/scripts/ui/main.gd)：便当盘顶栏与商店底框升级为深胡桃木材质拉开界面层次；精调商店 6 槽窄卡字号与半价/锁单热区；棋盘顶栏套餐区接入 5 大套餐实时进度弹窗（`DishInspectorPopup.Mode.SYNERGIES`）。
- **字体防缺字重编、`v2.0.0 (200)` 对齐与 Android 正式签名打包**：
  - 重跑 [build_fonts_v120.py](file:///D:/2%20GAME/tools/build_fonts_v120.py) 覆盖全部新字形（`SimmerBody-Medium/Bold` 各 `3,942` 字、`SimmerDisplay-Heavy` `2,074` 字，总计 `2.13 MB`）；
  - 统一升级 [project.godot](file:///D:/2%20GAME/game/project.godot)、[export_presets.cfg](file:///D:/2%20GAME/game/export_presets.cfg) 与 [test_runner_v2.gd](file:///D:/2%20GAME/game/tests/test_runner_v2.gd) 版本守卫至 `2.0.0`（`versionCode = 200`，保持包名 `com.simmerpack.kitchenbrawl`、`gl_compatibility` 渲染器与原发布密钥库支持无缝覆盖升级）；
  - **终极验收结果**：`Godot --headless --import` 退出码 `0`；`check_scripts_compile.gd` **23 / 23 脚本 0 编译错**；`test_runner_v2.gd` **270 / 270 项全绿（0 失败）**；
  - **正式签名包**：成功导出 [SimmerPack_v2.0.0_release.apk](file:///D:/2%20GAME/build/android/SimmerPack_v2.0.0_release.apk)（`63.32 MB`），经 Android SDK `apksigner verify --verbose` 验证通过 **APK Signature Scheme v2 + v3**。

### 常用命令行验证与打包（PowerShell）
```powershell
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --import
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --script "D:\first game\agent-skills\awesome-gamedev-agent-skills\skills\godot\godot-gdscript\assets\check_scripts_compile.gd"
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --script "res://tests/test_runner_v2.gd"
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --export-release "Android Release APK" "D:\2 GAME\build\android\SimmerPack_v2.0.0_release.apk"
```

---

## 二、【项目状态】《咕嘟便当》v2.0.0（versionCode = 200）已全量通过 270/270 自动化测试并产出正式签名 APK，可直接真机覆盖安装验证与 TapTap 提审 🚀
