<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="120" alt="云析 YunX-Harmony" />

# 云析鸿蒙版 · YunX-Harmony

**粘贴分享链接，直接高速下载 —— 云析（YunX）HarmonyOS NEXT 原生鸿蒙版（适配 API 26）**

[![HarmonyOS](https://img.shields.io/badge/HarmonyOS-API%2026%20(26.0.0)-0A59F7?style=flat-square)](docs/HARMONY_API26.md)
[![ArkTS](https://img.shields.io/badge/ArkTS-Stage%20Mode-3178C6?style=flat-square)](entry/src/main/module.json5)
[![Devices](https://img.shields.io/badge/Devices-Phone%20%7C%20Tablet%20%7C%202in1-10B981?style=flat-square)](#多端自适应)
[![License](https://img.shields.io/badge/License-AGPL--3.0-blue?style=flat-square)](./LICENSE)

[功能特性](#核心功能) · [上游项目与同步基线](#上游项目与同步基线) · [支持平台](#支持平台) · [构建与测试](#构建与测试) · [API 26 说明](docs/HARMONY_API26.md)

</div>

---

> **云析永远免费开源。** 如果你在任何地方「花钱买到」本软件，说明你被骗了，请立即退款。
> **本项目遵循 AGPL-3.0 开源协议**（与上游桌面版 [tidain/YunX-Desktop](https://github.com/tidain/YunX-Desktop) 及安卓原版 [CYQawa/YunX](https://github.com/CYQawa/YunX) 保持一致）。若你使用了本项目代码，请同样以 AGPL-3.0 协议开放源代码。

## 简介

`YunX-Harmony` 是基于云析桌面版协议架构使用 **HarmonyOS NEXT 原生 ArkTS（Stage 模式）** 从零构建的独立鸿蒙应用，完整适配 **HarmonyOS SDK API 26（`26.0.0`）** 与 **DevEco Studio 26.0**，原生支持手机（`phone`）、平板（`tablet`）与鸿蒙 PC（`2in1`）。

## 上游项目与同步基线

本项目协议规范、图标资源与产品交互设计源自云析（YunX）上游开源家族，现已独立拆分为纯鸿蒙代码仓库：

| 项目 | 仓库地址 | 角色与同步基线 | 开源协议 |
| :--- | :--- | :--- | :--- |
| **云析安卓原版（YunX）** | https://github.com/CYQawa/YunX | 云析原始上游项目 | AGPL-3.0 |
| **云析 Windows 桌面版（YunX-Desktop）** | https://github.com/tidain/YunX-Desktop | 桌面端上游基线：`v1.3.5`（commit `04bdd5c`） | AGPL-3.0 |
| **阿里云盘全功能扩展（Desktop PR）** | https://github.com/tidain/YunX-Desktop/pull/171 | `Alanine-gH/YunX-Desktop`（commit `506b660`），阿里云盘 secp256k1 签名、`driveMigrate` 资源库补全与 OSS4 Referer 探测来源 | AGPL-3.0 |
| **云析鸿蒙版（YunX-Harmony，本仓库）** | https://github.com/Alanine-gH/YunX-Harmony | 独立 HarmonyOS API 26 原生 ArkTS 工程（`harmony` 分支） | AGPL-3.0 |

## 核心功能

- **全 10 大网盘分享解析与转存**：完整支持阿里云盘、夸克、UC、百度、123、115、迅雷、139、光鸭、蓝奏云及蓝奏云优享版；自动识别粘贴文案中的链接与提取码，支持目录浏览、关键词筛选、多选批量转存、**整夹递归下载**、历史记录与书签收藏。
- **7 大视频与图文平台解析**：内置 `VideoResolveApi`，支持哔哩哔哩（含短链追踪）、抖音（无水印解析）、小红书（视频与多图集）、Pixiv（多页原图）、快手、微博与 AcFun，支持作品封面预览与单个/批量下载。
- **阿里云盘深度支持**：
  - 纯 ArkTS `BigInt` 实现 **secp256k1 可恢复 Lower-S** 设备会话签名（`AlipanDeviceSigner`），零原生第三方库依赖。
  - 对齐官方前端的 `user.alipan.com/v2/user/get` + `driveMigrate` 策略，自动补全资源库 ID；个人盘支持**资源库 / 备份盘**切换。
  - 自动探测并缓存 OSS4 签名 `x-oss-additional-headers=referer`，避免 403 `SignatureDoesNotMatch`。
- **个人云盘全功能管理**：空间容量总览、目录浏览、全局搜索、新建文件夹、重命名、**目标目录选择移动**、删除/移入回收站、创建分享链接（永久 / 1 天 / 7 天 / 30 天 + 提取码）与单文件/整夹递归批量下载。
- **已安装 App 检测便携登录 + 多模式登录**：通过 `bundleManager.canOpenLink` + 14 个官方网盘 `querySchemes` 自动检测手机已安装的网盘客户端（账号页显示「已装App·快登」徽标），登录页支持一键跳转目标 App、`ArkWeb` 自动拦截网页内 OAuth Scheme 拉起本机 App 授权、`yunx://auth/callback` 深链回传、返回自动捕获、**123 云盘账密直登**及鸿蒙安全控件 `PasteButton` 免弹窗粘贴凭据。
- **对齐安卓原版布局 & 桌面/安卓全量设置**：保留 `CYQawa/YunX` 安卓原版柔性大标题顶栏（解析历史/书签、网盘隐藏未登录快捷按钮）、底部胶囊导航条（平板/2in1 自动切左侧 `NavigationRail`）及 MD3 Expressive 分组卡片；完整承接 `CYQawa/YunX` 与 `tidain/YunX-Desktop` 的全部分组设置（按平台独立下载线程、最大并发/限速/重试、百度 CDN/P2P 策略、夸克免转存、阿里云盘资源库偏好、6 套动态主题强调色、GitHub 镜像与代理、逐平台链接唤起开关、诊断模式/全量 SHA-256 校验、AES-256-GCM 加密备份）。
- **HarmonyOS API 26 原生特性**：**桌面服务卡片**（`EntryFormAbility` / `WidgetCard` 2×2 与 2×4 极速入口）、`DATA_TRANSFER` 后台长时任务与 `@kit.NotificationKit` 实况下载进度通知、`PasteButton` 安全剪贴板、系统拖拽落放解析、跨端接续流转（`onContinue`）、桌面长按快捷方式、`@kit.UserAuthenticationKit` 人脸/指纹凭据安全锁与 `@kit.SensorServiceKit` 细腻触感反馈。
- **鸿蒙原生多线程分片下载引擎**：基于 `@kit.NetworkKit` 流式下载与 `@kit.CoreFileKit` 偏移直写（零合并开销），支持 Range 并发分片、断点续传、实时网速/ETA、临时转存文件自动清理，以及通过系统 `DocumentViewPicker` 导出至公共文件目录。

## 支持平台

| 分类 | 平台 | 分享解析 | 个人云盘 | 转存 / 直链下载 |
| :--- | :--- | :---: | :---: | :---: |
| **网盘** | 阿里云盘（`alipan.com` / `aliyundrive.com`） | ✅ | ✅（资源库/备份盘） | ✅ |
| **网盘** | 夸克网盘（`pan.quark.cn`） | ✅ | ✅ | ✅ |
| **网盘** | UC 网盘（`drive.uc.cn`） | ✅ | ✅ | ✅ |
| **网盘** | 123 云盘（`123pan` / `123865` 等） | ✅ | ✅ | ✅ |
| **网盘** | 百度网盘（`pan.baidu.com`） | ✅ | ✅（CRUD/搜索/移动/分享） | ✅（转存 + 直链） |
| **网盘** | 115 网盘（`115.com` / `115cdn`） | ✅ | ✅（CRUD/搜索/移动/分享） | ✅（转存 + 直链） |
| **网盘** | 光鸭云盘（`guangyapan.com`） | ✅ | ✅（CRUD/移动/分享） | ✅（免登直链 + 转存） |
| **网盘** | 迅雷网盘（`pan.xunlei.com`） | ✅ | ✅（浏览/建夹/移动/删除） | ✅（转存 + 直链） |
| **网盘** | 139 网盘（`yun.139.com`） | ✅（AES-CBC + `mcloud-sign`） | ✅（CRUD/移动） | ✅（直链） |
| **网盘** | 蓝奏云（`lanzou*`） & 蓝奏云优享版（`ilanzou`） | ✅（免登解析） | ✅（优享版 CRUD/移动） | ✅（免登直链） |
| **代码与直链** | GitHub（仓库 / Releases 加速镜像） & HTTP(S) 直链 | ✅ | - | ✅ |
| **视频与图文** | 哔哩哔哩 / 抖音 / 小红书 / 快手 / 微博 / AcFun / Pixiv | ✅ | - | ✅（视频/封面/图集批量下） |

> **提示**：与上游桌面版一致，不建议高频使用百度网盘接口，避免触发账号风控；BT / 磁力 / ed2k 链接在鸿蒙端目前会识别并提示通过网盘离线转存后下载。

## 多端自适应

- **手机端（`sm` < 600vp）**：底部 4 标签导航栏 + 单列网盘卡片 + 顶部/底部系统避让区适配。
- **平板端（`md` 600~839vp）与鸿蒙 PC / 2in1（`lg` ≥ 840vp）**：左侧 Navigation Rail 导航栏 + 居中最大宽度内容区 + 2~3 列网盘网格。
- **深浅色主题**：通过 `ConfigurationConstant.ColorMode` 支持「跟随系统 / 浅色模式 / 深色模式」即时切换。

## 目录结构

```text
YunX-Harmony/
├── AppScope/                       # 应用级配置与图标（com.yunx.harmony）
├── hvigor/                         # Hvigor 26.0.0 构建配置
├── docs/HARMONY_API26.md           # API 26 详细构建说明
├── build-profile.json5             # targetSdkVersion / compatibleSdkVersion = 26.0.0
├── oh-package.json5                # OHPM 依赖配置（含 @ohos/hypium）
└── entry/src/
    ├── main/
    │   ├── module.json5            # EntryAbility、权限与多端 deviceTypes
    │   ├── resources/              # 浅色/深色主题色板、应用与 18 个平台图标
    │   └── ets/
    │       ├── common/             # 响应式断点、主题、HTTP、AES-GCM/SHA256/MD5、剪贴板
    │       ├── model/              # 全平台统一数据模型与分享有效期映射
    │       ├── data/               # Preferences + 沙箱 JSON 持久化与加密备份
    │       ├── protocol/           # 链接解析器、secp256k1/AES 签名、10 大网盘与 7 大视频图文协议
    │       ├── download/           # 原生多线程 Range 直写分片下载引擎
    │       ├── components/         # 解析/网盘/下载/设置标签页与平台头像组件
    │       └── pages/              # Index 主壳、WebLoginPage 登录页、CloudDrivePage 云盘页
    └── test/                       # Hypium 本地单元测试套件（15 项核心用例）
```

## 构建与测试

### 环境要求

- **DevEco Studio**：`26.0.0` 及以上
- **HarmonyOS SDK**：API `26.0.0`
- **CLI 工具**：`hvigorw 6.26+`、`ohpm 26.0+`

### 命令行编译与单元测试

```powershell
# 1. 安装依赖
ohpm install --all

# 2. 编译 Debug / Release HAP
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
hvigorw assembleHap --mode module -p product=default -p buildMode=release --no-daemon

# 3. 运行 Hypium 本地单元测试
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=test --no-daemon
```

使用 DevEco Studio 打开本项目根目录并在 `Project Structure → Signing Configs` 勾选自动签名，即可部署至鸿蒙真机或模拟器运行。
