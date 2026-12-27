# 云析鸿蒙版（YunX-Harmony · API 26）

本分支（`harmony`）为云析（YunX）的 **HarmonyOS NEXT 原生 ArkTS（Stage 模式）** 版本，完整适配 **HarmonyOS SDK API 26（`26.0.0`）** 与 **DevEco Studio 26.0**，支持手机（`phone`）、平板（`tablet`）与鸿蒙 PC（`2in1`）多端自适应布局。

## 核心能力

- **全 10 大网盘分享解析与转存**：支持阿里云盘（含 `/folder/{id}`）、夸克网盘、UC 网盘、百度网盘、123 云盘（含账密登录）、115 网盘、光鸭云盘、迅雷网盘、139 网盘（`mcloud-sign` + AES-128-CBC）、蓝奏云 / 蓝奏云优享版（AES-128-ECB）、GitHub 仓库及 Releases，以及通用 HTTP(S) 直链探测。
- **7 大视频与图文平台解析**：内置 `VideoResolveApi`，支持哔哩哔哩、抖音、小红书、Pixiv、快手、微博与 AcFun，支持作品封面展示与单文件/批量下载。
- **阿里云盘深度适配**：
  - 纯 ArkTS `BigInt` 实现 secp256k1 可恢复 Lower-S 设备会话签名（`AlipanDeviceSigner`），零原生第三方库依赖。
  - 支持 `user.alipan.com/v2/user/get` 与 `driveMigrate` 资源库 ID 自动补全，个人云盘支持「资源库 / 备份盘」一键切换。
  - 支持 OSS4 签名 `x-oss-additional-headers=referer` 自动探测与节点缓存，杜绝 403 `SignatureDoesNotMatch`。
- **个人云盘全功能管理**：空间容量汇总、目录浏览、全局搜索、新建文件夹、重命名、目标目录选择弹窗移动、删除/移入回收站、创建分享链接（永久/1天/7天/30天 + 提取码）、单文件及整夹递归批量下载。
- **双模式登录与多账号**：内置 `@kit.ArkWeb` 网页登录（支持提取 Cookie 与阿里云盘 `localStorage.token`）以及手动粘贴 Cookie / Token 登录；支持同平台多账号管理（设主账号、备注、复制凭据、移除）与 `@kit.CryptoArchitectureKit` AES-256-GCM 加密备份导入导出。
- **原生多线程直写分片下载引擎**：基于 `@kit.NetworkKit` 流式下载与 `@kit.CoreFileKit` 随机偏移写入，支持并发 Range 分片、断点续传、实时网速/剩余时间计算、临时转存文件下载后自动清理，以及通过系统 `DocumentViewPicker` 导出到公共文件目录。
- **API 26 多端响应式 UI**：自动感知窗口宽度与避让区，手机端采用底部导航栏，平板与 2in1 端切换为左侧导航栏与多列网盘网格，原生支持跟随系统 / 浅色 / 深色主题。

## 环境要求与构建

- **IDE**：DevEco Studio `26.0.0` 及以上
- **SDK**：HarmonyOS SDK `26.0.0`（`compatibleSdkVersion` / `targetSdkVersion` / `modelVersion` 均为 `26.0.0`）
- **构建工具**：`hvigorw 6.26+`、`ohpm 26.0+`

### 命令行构建与测试

```powershell
# 安装 ohpm 依赖
ohpm install --all

# 构建 Debug HAP
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon

# 构建 Release HAP
hvigorw assembleHap --mode module -p product=default -p buildMode=release --no-daemon

# 运行 Hypium 本地单元测试
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=test --no-daemon
```

打包产物路径：`entry/build/default/outputs/default/entry-default-unsigned.hap`。在 DevEco Studio 中打开本仓库根目录并配置自动签名后，即可直接安装到鸿蒙真机或模拟器运行。
