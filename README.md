<div align="center">

<img src="game/assets/branding/app_icon.png" alt="咕嘟便当 2.0 图标" width="144" />

# 咕嘟便当 2.0：厨王背包乱斗
### Simmer Pack: Kitchen Brawl

**日系绘本水彩风《背包乱斗》实时料理自走棋 × 12 道跨食材传说融合 × 6×5 拼装格子袋肉鸽独立手游**

![Godot 4.7](https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?logo=godotengine&logoColor=white)
![Renderer](https://img.shields.io/badge/Renderer-OpenGL%20ES%203.0%20(Compatibility)-E88B44)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Windows-3DDC84?logo=android&logoColor=white)
![Tests](https://img.shields.io/badge/Headless%20Tests-142%2F142%20Passing-2EA043)
![License](https://img.shields.io/badge/License-MIT%20%2F%20CC0--1.0%20Audio-F2B705)

[🎮 下载最新 Android APK (Releases)](https://github.com/sanriyue298/simmer-pack-kitchen-brawl/releases) · [📖 策划总案](docs/GDD_V2.md) · [📋 上架清单](docs/store_checklist.md) · [🗂️ 研发里程碑](PROGRESS.md)

</div>

---

## 📸 实机画面预览

| 烘焙屋主大厅（20:9 全面屏） | 3 位特色主厨与初始阵型 | 6×5 便当盘 × 传说大菜备战 | 44 项图鉴与 12 条传说融合 |
| :---: | :---: | :---: | :---: |
| ![主大厅](docs/screenshots/01_lobby.png) | ![主厨选择](docs/screenshots/02_chef_select.png) | ![传说备战](docs/screenshots/03_legendary_board.png) | ![融合图鉴](docs/screenshots/04_fusion_codex.png) |

---

## ✨ 核心玩法与特色

- **🍱 6×5 拼装格子袋策略**：购入「暖木双格 / 疾风烤盘 / 糖霜托盘 / 聚宝木盒」扩展便当空间，自由旋转并摆放 `1×1 / 1×2 / L形3格` 多形态料理，点亮星标联动光束并平衡实时火候收支。
- **✨ 12 条跨食材传说融合配方**：将特定食材正交相邻摆盘即可拉出**流动金色融合线**，战后免费自动进化（或花 2 金提前催熟）为专属手绘传说大菜，继承最高星级与跨关永久成长。
- **🔥 15–25 秒高燃实时厨房对抗**：60Hz 确定性自走棋战斗引擎，支持 `1× / 2×` 倍速、水波/扇形独立冷却扫光、美食抛物线弹丸齐射、食客挑食蓄力反击、轮廓闪白、暴击震屏与 18 秒破盾狂热加时。
- **❤️ 5 颗口碑红心容错 + 3 位主厨**：
  - **波波（焦糖烘焙学徒）**：疾风烤盘 + 叠层炙烤自动发射美味火球；
  - **露露（甜点护盾魔女）**：糖霜托盘 + 护盾吸收反伤与幸运暴击；
  - **阿福（招财金牌掌柜）**：聚宝木盒 + 首刷免费与持金增伤；
  - 单关败北扣 1 颗红心并领安慰金币继续调盘，10 关通关后可直入无尽挑战。
- **🌟 完整局外循环与商业级原创声景**：
  - **4 项永久厨房天赋树**（厨神星强化）+ **32 道料理 & 12 条配方图鉴** + **局中断点自动续玩**；
  - 100% 原创程序化合成 **17 个立体声 WAV**（F 大调 3/4 拍备战/战斗同拍位无缝循环华尔兹 BGM + C 大调五声音阶连击打击音效，CC0-1.0 自由商用）。
- **📱 移动端深度适配**：内置 `DisplayServer.get_display_safe_area()` 刘海屏 / 手势条安全区适配、`20:9` 全面屏响应式排布与 OpenGL ES 3.0（`gl_compatibility`）稳定渲染。

---

## 🎮 下载试玩（Android）

前往本仓库右侧 **[Releases](https://github.com/sanriyue298/simmer-pack-kitchen-brawl/releases)** 下载最新签名版 `SimmerPack_v2.0.1_release.apk`（`arm64-v8a` + `armeabi-v7a`，Android 设备可直接安装离线游玩，零权限申请、零强制广告）。

---

## 🛠️ 本地运行与开发构建

### 1. 环境要求
- **Godot Engine `4.7.2-stable`**（推荐标准版，无需 Mono）
- （可选）Python 3.10+（仅在重新合成音频或批量精修贴图时使用，依赖 `pillow` / `numpy`）
- （可选）Android SDK + JDK（仅在自行导出 Android APK 时使用）

### 2. 在 Godot 中打开与试玩
1. 克隆仓库：
   ```bash
   git clone https://github.com/sanriyue298/simmer-pack-kitchen-brawl.git
   ```
2. 使用 Godot 4.7.2 导入项目文件：`game/project.godot`。
3. 直接按 `F5` 运行主场景 `res://scenes/main.tscn`。

### 3. 运行无头自动化单测与 90 局平衡模拟
纯逻辑层 `game/scripts/core/` 与 UI 零耦合，支持命令行全量无头回归测试（包含 142 项功能/资产/安全区单测 + 90 局零天赋三主厨平衡模拟 + 15 局满级天赋终检）：

```bash
godot --headless --path game --import
godot --headless --path game --script res://tests/test_runner_v2.gd
```

### 4. 自行导出 Android APK（不含私密签名密钥）
为保障安全，本仓库**不包含任何私密 `.keystore` 文件及签名密码**。如需自行签名打包：
1. 复制模板配置：
   ```bash
   cp game/export_presets.cfg.example game/export_presets.cfg
   ```
2. 使用 `keytool` 生成你自己的签名证书（妥善离线保管，勿提交 Git）：
   ```bash
   keytool -genkeypair -v -keystore my_release.keystore -storetype PKCS12 -alias mykey -keyalg RSA -keysize 2048 -validity 10000
   ```
3. 在 Godot 编辑器导出面板（或本地 `game/export_presets.cfg`）填入你的本地证书路径、Alias 与密码后，执行：
   ```bash
   godot --headless --path game --export-release "Android Release APK" build/android/SimmerPack_release.apk
   ```

---

## 📁 目录结构

```text
.
├── game/
│   ├── project.godot               # Godot 4.7 项目配置（720×1280 竖屏，GL Compatibility）
│   ├── export_presets.cfg.example  # Android 导出预设模板（不含任何密钥与密码）
│   ├── scenes/main.tscn            # 主入口场景
│   ├── scripts/
│   │   ├── core/                   # 纯逻辑核心层（0 UI 依赖，60Hz 确定性自走棋引擎）
│   │   └── ui/                     # 表现层（对战舞台、6×5 便当盘、商店、复盘、大厅/图鉴/天赋）
│   ├── assets/
│   │   ├── sprites/                # 32 道手绘料理（含 12 道传说融合）+ 8 位食客 + 3 位主厨 + 厨房背景
│   │   ├── branding/               # 应用图标、Android 自适应图标与启动画面
│   │   └── audio/                  # 2 首无缝循环华尔兹 BGM + 15 个打击/交互 WAV（CC0-1.0）
│   └── tests/test_runner_v2.gd     # 142 项无头单测与多主厨平衡验证脚本
├── tools/                          # 离线程序化音频合成、绘本抠图精修与接触表质检脚本
├── docs/                           # 策划总案 GDD_V2.md、上架清单 store_checklist.md 与实机预览图
├── PROGRESS.md                     # M0–M6 完整研发与验收里程碑记录
└── LICENSE                         # MIT 开源许可
```

---

## 📄 开源许可

- 项目代码与文档采用 **[MIT License](LICENSE)**；
- `game/assets/audio/` 下全部 17 个原创程序化音频资产采用 **CC0-1.0**（详见 [AUDIO_LICENSE.md](game/assets/audio/AUDIO_LICENSE.md)）。
