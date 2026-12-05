# 咕嘟便当 2.0（Simmer Pack: Kitchen Brawl）— 移动端上架清单与宣发素材指南

> 适用平台：**TapTap（国内安卓 / 篝火测试 / 正式服）**、**Google Play（海外全球发行）**  
> 当前构建版本：`v2.0.1`（`versionCode = 201`） · 包名：`com.simmerpack.kitchenbrawl` · 引擎：`Godot 4.7.2-stable (GL Compatibility / OpenGL ES 3.0)`

---

## 一、包体与技术合规清单（发版前必核）

| 检查项 | 规范要求 | 本项目现状 | 备注 |
| :--- | :--- | :--- | :--- |
| **包名与版本** | 唯一反向域名，每次提审递增 `versionCode` | `com.simmerpack.kitchenbrawl` · `v2.0.0 (200)` | 见 [export_presets.cfg](file:///D:/2%20GAME/game/export_presets.cfg) |
| **ABI 架构** | Google Play 强制 64 位（`arm64-v8a`），TapTap 建议双架构兼容老机 | `arm64-v8a` + `armeabi-v7a` 双开 | `x86` / `x86_64` 已关，控体积 |
| **目标 API 等级** | Google Play 要求 Target SDK ≥ 35（Android 15+） | 本机 SDK 36 + `edge_to_edge=true` | 已启用刘海/手势条 Safe Area |
| **竖屏与异形屏适配** | 锁定竖屏，刘海屏/挖孔屏/底部手势条零遮挡 | `orientation=1` + `DisplayServer.get_display_safe_area()` | 已通过模拟刘海屏实机截屏验证 |
| **签名证书（Keystore）** | 正式上架密钥终身不可丢失、不可入公开 Git 仓库 | `D:\2 GAME\keystore\simmer_pack_release.keystore` | **务必离线备份至加密盘**；Google Play 建议开启 Play App Signing |
| **包体格式** | TapTap 传签名 **Release APK**；Google Play 强制传 **Release AAB** | 已配置双导出预设（APK + AAB）；**签名 Release APK 已实测导出并验证通过（`56.95 MB`，Scheme v2+v3）** | AAB 的 Godot Gradle 8.11.1 构建需切换 JDK 17/21 与可直连 Gradle 仓库网络 |
| **权限最小化** | 无广告/内购首版不申请定位、通讯录、存储读写权限 | 零危险权限，存档使用 `user://` 私有沙盒 | 过审极快，隐私合规简单 |
| **中文与字库** | 真机无方块字（Tofu）、无系统缺失 Emoji | 全部 UI 图标采用矢量自绘 + `Noto Sans SC` 系统回退 | 已全界面零方块字核验 |
| **离线可玩** | 单机肉鸽无强联网依赖，随时切后台不断档 | 每操作自动写 `meta_profile_v2.json` 断点存档 | 支持「继续营业」秒恢复 |

---

## 二、命令行签名打包复现指令（PowerShell）

```powershell
# 1. 资源导入 + 静态编译检查 + 全量无头测试（140+ 项全绿）
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --import
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --script "D:\first game\agent-skills\awesome-gamedev-agent-skills\skills\godot\godot-gdscript\assets\check_scripts_compile.gd"
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --script "res://tests/test_runner_v2.gd"

# 2. 导出签名 Release APK（适用于 TapTap / 真机直装）
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --export-release "Android Release APK" "D:\2 GAME\build\android\SimmerPack_v2.0.0_release.apk"

# 3. 验证 APK V2/V3 签名有效性
& "C:\Users\1\AppData\Local\Android\Sdk\build-tools\36.1.0\apksigner.bat" verify --verbose "D:\2 GAME\build\android\SimmerPack_v2.0.0_release.apk"

# 4. 导出签名 Release AAB（适用于 Google Play；注：Gradle 插件要求 JDK 17/21）
& "D:\first game\tools\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "D:\2 GAME\game" --export-release "Android Release AAB" "D:\2 GAME\build\android\SimmerPack_v2.0.0_release.aab"
```

---

## 三、TapTap 与 Google Play 商店页面文案与资产规格

### 1. 基础信息
- **中文名（TapTap）**：`咕嘟便当 2.0：厨王背包乱斗`
- **英文名（Google Play）**：`Simmer Pack: Kitchen Brawl`
- **一句话短简介（≤ 30 字 / 80 chars）**：
  - 中文：`日系绘本风《背包乱斗》！拼装便当格、跨食材融合 12 道传说大菜，实时弹幕喂饱挑食 Boss！`
  - English: `Cozy storybook backpack auto-battler! Pack dishes, fuse 12 legendary recipes & feed picky bosses!`
- **核心卖点（商店详情 5 条）**：
  1. **6×5 拼装格子袋策略**：旋转摆盘、购买疾风/糖霜/聚宝功能格，点亮 `★` 星标联动光束；
  2. **12 道跨食材传说融合**：相邻配方自动拉出金色融合线，战后免费进化（或 2 金提前催熟）成专属手绘传说大菜；
  3. **15 秒高燃实时厨房对抗**：独立冷却水波扫光、火候收支博弈、美食抛物线齐射与暴击震屏；
  4. **5 颗口碑红心容错 + 3 位主厨**：波波（炙烤火球）/ 露露（护盾反伤）/ 阿福（招财暴击），越玩越上头；
  5. **完整局外成长与离线单机**：4 项永久厨房天赋树、32 道料理 + 12 配方图鉴、随时断点续玩，零强制广告。
- **标签推荐**：`背包管理` / `自走棋` / `Roguelike` / `手绘绘本` / `美食` / `单机` / `策略`

### 2. 商店图标与视觉素材清单
| 素材项 | 推荐尺寸与格式 | 本项目产物 / 备注 |
| :--- | :--- | :--- |
| **应用图标（Icon）** | `512×512` PNG（32-bit，无透明角） | [app_icon.png](file:///D:/2%20GAME/game/assets/branding/app_icon.png)（已就绪） |
| **Android 自适应图标** | 前景 `432×432` + 背景 `432×432` PNG | [app_icon_fg.png](file:///D:/2%20GAME/game/assets/branding/app_icon_fg.png) / [app_icon_bg.png](file:///D:/2%20GAME/game/assets/branding/app_icon_bg.png) |
| **启动画面（Splash）** | `720×1280` 竖屏 PNG | [boot_splash.png](file:///D:/2%20GAME/game/assets/branding/boot_splash.png)（已就绪） |
| **置顶横幅（Feature Graphic）** | `1024×500`（Google Play） / `1920×1080`（TapTap） | 建议以 `bg_kitchen.png` 为底，左放 3 位主厨，中放大标题与便当盘，右放喷火小幼龙与传说料理 |
| **实机宣传视频（30s）** | 竖屏 `1080×1920` 或横版拼框，带 `bgm_battle.wav` | 0–5s 摆盘拉金线 → 5–18s 2× 极速美食弹幕 + 暴击震屏 → 18–25s 战后传说融合揭晓 → 25–30s 图标落版 |

---

## 四、5 张高转化竖屏宣传截屏建议（`720×1280` 或 `1080×1920`）

| 序号 | 宣传焦点 | 顶部卖点大字（建议） | 画面构图与实机对应状态 |
| :---: | :--- | :--- | :--- |
| **图 1** | **核心爽点：传说融合拉金线** | `相邻摆盘拉金线 · 融合 12 道传说大菜！` | 6×5 便当盘上放满传说融合大菜 + 1 条流动金色融合线 + `★` 星标亮线（参考 `m6_03_gameplay_legendary_board.png`） |
| **图 2** | **高燃瞬间：实时弹幕喂饱 Boss** | `15 秒实时齐射 · 美食弹幕击碎挑剔盾！` | 第 6 关「喷火小幼龙」或第 10 关「大胃王蛋糕龙」战斗中：多发美食抛物线 + 蓝盾受击闪白 + 暴击大字 + 高 `COMBO` |
| **图 3** | **策略深度：拼袋扩容 × 商店博弈** | `拼装疾风/糖霜/聚宝格 · 商店锁单淘半价！` | 购买「聚宝木盒」进入拼袋预览态，同时商店展示 `50% OFF` 红签与锁单状态 |
| **图 4** | **成长复盘：传说进化揭晓 + MVP 榜** | `战后免费进化传说 · 逐料理 DPS 复盘！` | 战后复盘弹窗展示 `[素材A] + [素材B] >> [专属传说料理]` 揭晓卡片 + MVP 皇冠贡献条 |
| **图 5** | **耐玩度：3 主厨 × 图鉴 × 天赋树** | `三大特色主厨 · 44 项全图鉴与永久天赋！` | 主厨选择页（展示波波/露露/阿福立绘与 `6×5` 迷你阵型预览）或 12 条传说配方全开图鉴页（参考 `m6_01` / `m6_02`） |

---

## 五、国内与海外合规提审提醒

1. **TapTap 提审要点**：
   - 无内购纯免费单机测试可走 **TapTap 篝火测试 / 试玩测试**（无需版号即可开放下载收集真实玩家反馈与评分）；
   - 正式商业化上线需准备**软件著作权登记证书**、**ICP 备案**与**网络游戏出版物号（版号）**，并在主界面/启动页底部补充适龄提示徽章（建议 **8+**）与健康游戏忠告。
2. **Google Play 提审要点**：
   - 必须上传 **签名 AAB** 并使用 **Play App Signing**；
   - 填写 **Data Safety（数据安全表）**：声明「不收集也不向第三方共享任何用户数据」；
   - 填写 **IARC 年龄分级问卷**（无暴力写实、无赌博、无社交互动，预计获评 Everyone / PEGI 3）；
   - 个人开发者新账号需先完成 **12 名测试者连续 14 天封闭测试（Closed Testing）** 才可申请发布生产轨道。
3. **密钥安全红线**：
   - `D:\2 GAME\keystore\simmer_pack_release.keystore` 及其密码、Alias（`simmerpack`）切勿提交至任何公开代码仓库，建议立即加密备份两份离线副本。
