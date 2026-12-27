# 选矿计算助手（Mining Assistant）

面向选矿（矿物加工）专业学生、实验室人员和选厂工程技术人员的 **Android + Windows x64 双端离线优先中文计算工具**。

核心计算、试验历史、自定义公式与应用设置均离线保存在本机 SQLite 数据库中，无广告、不申请危险存储权限，支持绿色便携运行模式与纯 Dart 动态公式 Excel（`.xlsx`）导出。Android 端仅在检查与下载更新时按需访问 GitHub Releases，并支持 SHA-256 完整性校验。

## v0.8.1 更新

- 修复删除组分后的历史品位错位，并保留零净重产品的实测品位。
- 保留窗口缩放前的表单输入。编辑公式信息时，物理键盘只操作当前文本框。计算纸带使用每笔计算原先引用的 Ans。
- 校核相对误差的绝对值严格大于 5% 才预警。无效品位会在输入框提示，Excel 导出将无定义指标与真实的数值零区分开。
- 修正跨栏历史搜索匹配数提示。原有数据库继续使用，无需手动转换。

## 界面预览

### Windows x64 桌面端

| 工作台双栏仪表盘 | 批次试验指标汇总 v2（左录右表） |
| :---: | :---: |
| <img src="docs/screenshots/win-dashboard.png" alt="Windows 工作台双栏仪表盘与 2×2 快速分类" width="440"> | <img src="docs/screenshots/win-batch-balance.png" alt="Windows 批次试验多组分录入与实时汇总表" width="440"> |

| 通用科学计算器（5 行齐平动态缩放键盘 + 纸带） | 二维积木公式编辑器（顶部工具栏 + 实时试算） |
| :---: | :---: |
| <img src="docs/screenshots/win-general-calculator.png" alt="Windows 通用科学计算器与本次计算纸带" width="440"> | <img src="docs/screenshots/win-formula-editor.png" alt="Windows 二维自定义公式编辑器与实时试算" width="440"> |

### Android 移动端

| 批次试验汇总表（首列冻结 + 多组分筛选） | 多批次对比与实测给矿校核 |
| :---: | :---: |
| <img src="docs/screenshots/android-batch-v2-table.jpg" alt="Android 批次试验 v2 汇总表" width="260"> | <img src="docs/screenshots/android-batch-comparison.jpg" alt="Android 多批次对比误差校核" width="260"> |

| 工作台 | 按药剂质量计算配制体积 | 通用计算器 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/workbench.jpg" alt="Android 工作台" width="220"> | <img src="docs/screenshots/reagent-preparation.jpg" alt="药剂配制计算" width="220"> | <img src="docs/screenshots/general-calculator.jpg" alt="Android 通用计算器" width="220"> |

## 核心功能

| 模块 | 内置工具数 |
| --- | ---: |
| 选矿指标（含批次试验 v2、三品位法、三角互算） | 12 |
| 药剂配制与用量（含多段加药点累加） | 7 |
| 矿浆计算（含浓度壶法、调水与多股合流） | 8 |
| 粒度分析（含分位粒径 `Dx`、单筛与快速筛析） | 3 |
| 通用科学计算器与单位换算 | 2 |

应用内置 **32 项中文计算器**与 **1 本单位手册**，支持 **7 类物理量 · 22 个单位**（严格区分密度、质量浓度、药剂单耗与品位 `g/t`）。

- **高精度纯 Dart 内核**：使用 `ExactAmount` 与 `BigInt` 精确有理数 `ExactRatio` 完成中间运算，避免浮点漂移；SQLite 永久保留输入原文与未舍入结果。
- **批次试验指标汇总 v2**：支持动态多组分与杂质标记（≥2 组分必填且不区分大小写判重）、三态产品角色（未标记 / 精矿 / 尾矿）、零标记直出全表与合计，以及同组分混用单位自动按首行输入单位折算输出。
- **多批次对比与动态公式 Excel 导出**：历史记录按「常规记录｜批次试验」双栏隔离（带跨栏搜索提示）；支持多选批次对齐组分并录入实测给矿品位进行误差校核（相对误差超 5% 柔和预警）；零第三方依赖纯 Dart 生成带动态公式的 `.xlsx`（单次单 Sheet，多批次双 Sheet 跨表引用）。
- **自定义公式与跨端文件交换**：二维积木式公式编辑器（支持 13 种函数、每公式最多 12 个变量、无损去壳、冻结历史快照及桌面快捷键 `/` 出分式、`Ctrl+Z/Y/S`），通过 `.miningformula` 文件在 Android 与 Windows 间导入导出。
- **Windows x64 桌面端重排版**：工作台双栏仪表盘、分类与历史 Master-Detail、计算器左录右实时结果与推导、全局快捷键 `Ctrl+1~4` 与 `Ctrl+K`、通用计算器 5 行齐平动态缩放键盘（含小键盘、中文全角符号、`F9` 取反、科学速录键与本次计算纸带），支持便携模式（同级 `portable.flag` → `data\mining_assistant.sqlite`）。
- **Android 应用内自动更新**：支持按需自动/手动检查 GitHub Releases 更新，提供下载进度、多源镜像降级与 SHA-256 完整性校验。

## 下载与安装

前往 [GitHub Releases](https://github.com/HoshinoLunis/mining-assistant/releases/latest) 下载正式发布产物（可配合 `SHA256SUMS.txt` 校验完整性）：

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| Android 7.0+ | `mining-assistant-0.8.1-release.apk` | 正式签名通用 APK（`minSdk 24`，`targetSdk 36`，含 `arm64-v8a` / `armeabi-v7a` / `x86_64`） |
| Windows x64（安装版） | `mining-assistant-0.8.1-windows-x64-setup.exe` | Inno Setup 安装向导，支持用户级 `.miningformula` 文件关联（无需管理员权限） |
| Windows x64（便携版） | `mining-assistant-0.8.1-windows-x64-portable.zip` | 解压即用；保留同级 `portable.flag` 时数据写入本目录 `data\mining_assistant.sqlite` |

**Windows 便携版升级**  请先退出所有实例，备份 `data\mining_assistant.sqlite` 与同名的 `-wal`、`-shm`、`-journal` 文件（如有）。将新版完整解压至新的可写目录，第一次启动前仅将备份的数据库及附属文件复制到新 `data` 目录。该目录也包含程序和资源，切勿整目录覆盖。请保留 `portable.flag` 并确保目录可写，否则程序会使用系统用户目录。核对版本、历史与设置后再处理旧目录。

历史 v0.7.0 完整公式口径与文件协议说明见 [v0.7.0 技术说明文档](docs/v0.7.0-technical-documentation.md)。

## 工程结构

| 目录 | 内容 |
| --- | --- |
| `packages/mining_core/` | 纯 Dart 计算内核、物理量单位、数学表达式及独立单元测试 |
| `lib/app/`、`lib/presentation/` | 导航、主题、响应式桌面/移动端计算器、二维公式编辑器与历史界面 |
| `lib/application/`、`lib/data/` | 批次快照、纯 Dart `.xlsx` 导出、公式交换、便携存储与 SQLite 迁移 |
| `android/`、`windows/`、`packaging/` | Android / Windows x64 原生宿主、文件与外链桥接、Inno Setup 打包脚本 |
| `assets/`、`test/` | 应用图标与资源、单元/Widget/数据库迁移回归测试 |

## 本地开发与构建

环境基准：Flutter `3.50.1`、Dart `3.14.0`。

```sh
git clone https://github.com/HoshinoLunis/mining-assistant.git
cd mining-assistant
flutter pub get
flutter analyze --no-pub
flutter test --no-pub

cd packages/mining_core
dart pub get
dart test
```

- **Android 调试包**：`flutter build apk --debug`
- **Android 正式签名包**：在当前进程注入 `MINING_RELEASE_STORE_FILE`、`MINING_RELEASE_STORE_PASSWORD`、`MINING_RELEASE_KEY_ALIAS`、`MINING_RELEASE_KEY_PASSWORD` 后运行 `flutter build apk --release`。
- **Windows x64 双产物**（需 Visual Studio Build Tools 2022 C++ 桌面组件与 Inno Setup 6）：

```powershell
powershell -ExecutionPolicy Bypass -File .\tooling\Build-WindowsRelease.ps1
```

## 使用边界

- 药剂相关公式按有效药剂成分计算，商品药剂纯度折算请结合实际产品规格另行处理。
- 批次试验现已支持动态公式 `.xlsx` 导出；其余常规计算记录暂未提供通用 CSV 导出。
- 用于生产或试验决策前，请结合现场计量条件复核输入口径与结果。

## 协议与致谢

本项目采用 [MIT License](LICENSE)。

- 项目发起与设计：梅零落（HoshinoLunis）
- AI 联合研发协作：Gemini、DeepSeek、GPT
