# 咕嘟便当 2.0（Simmer Pack: Kitchen Brawl）— 项目开发总规范

> 本文件位于 `D:\2 GAME\GEMINI.md`，供每次打开 `D:\2 GAME` 工作区自动读取。本项目独立存放在 `D:\2 GAME`，引擎复用 `D:\first game\tools\godot\Godot_v4.7.2-stable_win64.exe`（严禁向 C 盘写入大文件）。

## 1. 游戏定位与 2.0 核心玩法循环
- **一句话定位**：面向 **TapTap / Google Play / App Store** 的竖屏《背包乱斗》风格「实时料理自走棋 × 跨食材融合进化 × 拼装格子袋」肉鸽独立手游。
- **核心循环**：`选主厨开局 → 商店运营(买料理/买格子袋/锁定/半价/刷新) → 6×5 便当盘排布(旋转/★星标联动/拉出金色融合线) → 点击「开餐！」进入 15–25 秒实时厨房对抗(独立 CD 扫光·火候消耗·美食弹丸齐射·食客挑食反击·暴击震屏) → 战后自动触发融合进化 + DPS 贡献复盘榜 + 5 颗口碑红心容错 → 10 关通关 / 无尽挑战 + 局外天赋树与图鉴收集`。
- **关键锁定决策**：
  1. **5 颗口碑红心生命制**：单关失利扣 1 颗红心，仍发本轮安慰金币继续调整背包；5 心归零才结束整局；
  2. **12 条跨食材传说融合配方**：M1–M3 先用双素材精绘叠绘 + 传说金框跑通全套玩法与打击感，M6 统一补齐 12 张同画风专属手绘透明 PNG；
  3. **取消备战期剧透预计分**：备战期展示策略联动（★星标亮线、金色融合线、火候收支提示），开餐后真刀真枪实时结算，保留核心悬念与爽感。

## 2. 引擎、工具与目录规范
- **引擎**：**Godot 4.7.2-stable (GDScript, Mobile 渲染器)**，基准竖屏分辨率 `720×1280`（`canvas_items` + `expand`，开启触屏模拟）。
- **工具路径**：
  - 便携版 Godot GUI：`D:\first game\tools\godot\Godot_v4.7.2-stable_win64.exe`（启动：`D:\2 GAME\open-godot.cmd`）
  - 便携版 Godot CLI：`D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe`（始终传 `--path "D:\2 GAME\game"`）
  - 静态编译检查：`D:\first game\agent-skills\awesome-gamedev-agent-skills\skills\godot\godot-gdscript\assets\check_scripts_compile.gd`
- **工程目录（`D:\2 GAME\`）**：
  - `game/scripts/core/` — 纯逻辑层（零 UI 依赖，支持无头确定性 60Hz 仿真与批量平衡测试）
  - `game/scripts/ui/` — 表现层（厨房对战舞台、便当拼格棋盘、弹丸/震屏/飘字、商店与 DPS 复盘、大厅/选主厨/图鉴/天赋）
  - `game/assets/sprites/` — 手绘绘本水彩美术（暖可可 `#4B2E20` 描边，256×256 透明 PNG）
  - `game/assets/audio/` — 备战/战斗 BGM 与全套交互/打击音效
  - `game/tests/` — 无头自动化单测与 100 局多流派平衡模拟（`test_runner_v2.gd`）
  - `docs/` — 策划总案 `GDD_V2.md` 与各阶段设计文档

## 3. 开发与验证红线
1. **分阶段扎实推进**：按 `D:\2 GAME\PROGRESS.md` 的 **M1 ～ M6** 逐阶段推进，宁可做深做扎实，拒绝敷衍简陋占位。
2. **小步分批写入 + 改完必测**：每次修改核心逻辑或新增脚本后，必须跑通 `--import`、`check_scripts_compile.gd`（0 编译错）与 `res://tests/test_runner_v2.gd`（0 失败用例）。
3. **Godot 4.7 静态类型规范**：禁止用 `:=` 接 `Variant`（如 `Dictionary.get()`、`ResourceLoader.load()`），数值夹逼用 `maxi`/`mini`/`maxf`/`minf`/`clampi`/`clampf`。
4. **同步进度**：每完成一个阶段必须同步更新 `D:\2 GAME\PROGRESS.md`。
