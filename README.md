# 选矿计算助手

面向选矿专业学生、实验室人员和选厂技术人员的中文 Android 计算工具。核心计算、计算历史、自定义公式与应用设置均离线存储在本机 SQLite 中，无广告，不申请危险存储权限，可通过系统文件选择器导入和导出公式。仅在检查与下载应用更新时按需访问 GitHub Releases，并按需申请应用内安装权限。

## 界面截图

| 工作台 | 批次试验指标汇总 |
| :---: | :---: |
| <img src="docs/screenshots/workbench.jpg" alt="工作台的工具搜索和快速分类" width="260"> | <img src="docs/screenshots/batch-test-summary.jpg" alt="批次试验指标汇总的精矿产率和干重结果" width="260"> |

| 按药剂质量计算配制体积 | 通用计算器 |
| :---: | :---: |
| <img src="docs/screenshots/reagent-preparation.jpg" alt="根据药剂质量和浓度计算配制体积" width="260"> | <img src="docs/screenshots/general-calculator.jpg" alt="带科学模式入口的通用计算器键盘" width="260"> |

## 功能

| 模块 | 内置工具 |
| --- | ---: |
| 选矿指标 | 12 |
| 药剂配制与用量 | 7 |
| 矿浆计算 | 8 |
| 粒度分析，含 v0.7.0 快速筛析 | 3 |
| 通用科学计算器与单位换算 | 2 |

应用包含 **32 项内置计算器**和 **1 本单位手册**。快速筛析支持直接录入满水壶重，或由壶容积与空壶重推算满水壶重。

- 集中定义 7 类物理量和 21 个单位。核心使用强类型区分密度、质量浓度和其他量纲，通过 `ExactAmount` 与 `ExactRatio` 进行十进制和精确有理数中间运算。
- 提供二维积木式自定义公式编辑器，支持 13 种函数、每个公式最多 12 个变量、无损去壳、冻结历史快照，以及 `.miningformula` 文件导入和导出。
- 专业工具与通用科学计算器可双向切换并保留输入。历史保存输入原文，支持按工具和关键词查询并带入原表单。
- v0.7.1 起支持应用内自动与手动检查 GitHub Releases 更新，包含下载进度展示与 SHA-256 完整性校验，并可从左上角 Logo 融合的「关于与更新」入口进入。

## 下载与安装

在 [GitHub Releases](https://github.com/HoshinoLunis/mining-assistant/releases) 下载正式签名 APK，在 Android 设备上打开并安装。支持 Android 7.0 及以上（`minSdk 24`，`targetSdk 36`）。通用 APK 包含 `arm64-v8a`、`armeabi-v7a` 和 `x86_64`。

完整工具目录、公式口径、文件协议和验证数据见 [v0.7.0 功能与技术说明文档](docs/v0.7.0-technical-documentation.md)。

## 工程结构

| 目录 | 内容 |
| --- | --- |
| `packages/mining_core/` | 纯 Dart 计算内核、单位、数学表达式及单元测试 |
| `lib/app/`、`lib/presentation/` | 导航、主题、计算器、公式编辑与历史界面 |
| `lib/application/`、`lib/data/` | 公式交换、记录快照、仓储与 SQLite 迁移 |
| `android/`、`assets/` | Android 工程、文件交换桥接与应用资源 |
| `test/` | 应用逻辑、界面交互与数据库迁移测试 |

## 本地开发与测试

安装 Flutter SDK（含 Dart SDK）和 Android SDK，将 `flutter` 和 `dart` 加入 PATH。项目以 Flutter 3.50.1 和 Dart 3.14.0 验证。

```sh
git clone https://github.com/HoshinoLunis/mining-assistant.git
cd mining-assistant
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

从仓库根目录运行计算内核单测。

```sh
cd packages/mining_core
dart pub get
dart test
```

正式签名构建需要在当前进程设置 `MINING_RELEASE_STORE_FILE`（密钥库绝对路径）、`MINING_RELEASE_STORE_PASSWORD`、`MINING_RELEASE_KEY_ALIAS` 和 `MINING_RELEASE_KEY_PASSWORD`，再运行 `flutter build apk --release`。请按本机的密钥管理方式注入凭据。

## 使用边界

目前提供 Android 版。药剂用量按有效药剂成分计算，商品纯度折算由使用者另行处理。当前尚未提供历史或表格 CSV 导出。用于生产或实验决策前，请按现场计量条件复核输入和计算口径。

## 协议与致谢

本项目采用 [MIT License](LICENSE)。

- 项目发起与设计为梅零落（HoshinoLunis）
- Gemini、DeepSeek 与 GPT 参与 AI 联合研发协作
