<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="120" alt="云析鸿蒙版 · YunX-Harmony" />

# 云析鸿蒙版 · YunX-Harmony

**粘贴分享链接，直接高速下载 —— 云析 YunX 的 HarmonyOS NEXT 原生鸿蒙版**

适配 HarmonyOS SDK API 26（26.0.0）与 DevEco Studio 26.0，原生支持手机（phone）、平板（tablet）与鸿蒙 PC（2in1）。
支持阿里云盘、夸克、UC、百度、123、115、迅雷、139、光鸭、蓝奏云及 7 大视频与图文平台解析下载。

[![Release](https://img.shields.io/github/v/release/Alanine-gH/YunX-Harmony?style=flat-square&label=release&color=4C8BF5)](https://github.com/Alanine-gH/YunX-Harmony/releases/latest) [![Stars](https://img.shields.io/github/stars/Alanine-gH/YunX-Harmony?style=flat-square&logo=github&color=4C8BF5)](https://github.com/Alanine-gH/YunX-Harmony/stargazers) [![License](https://img.shields.io/badge/license-AGPL--3.0-blue?style=flat-square)](./LICENSE) ![platform](https://img.shields.io/badge/platform-HarmonyOS%20API%2026-0A59F7?style=flat-square) ![ArkTS](https://img.shields.io/badge/ArkTS-Stage%20Mode-3178C6?style=flat-square) ![devices](https://img.shields.io/badge/devices-Phone%20%7C%20Tablet%20%7C%202in1-10B981?style=flat-square)

[简介](#简介) · [上游基线](#上游项目与同步基线) · [功能](#核心功能) · [构建](#构建与测试) · [许可](#许可证)

</div>

---

> **云析永远免费开源。** 如果你在任何地方「花钱买到」本软件，说明你被骗了，请立即退款。

> 本项目使用 **AGPL-3.0** 开源协议，与上游桌面版 [tidain/YunX-Desktop](https://github.com/tidain/YunX-Desktop) 及安卓原版 [CYQawa/YunX](https://github.com/CYQawa/YunX) 保持一致；若你使用了本项目代码，请同样以 AGPL-3.0 开放源代码。

## 简介

`YunX-Harmony` 是基于云析桌面版协议架构，使用 **HarmonyOS NEXT 原生 ArkTS（Stage 模式）** 从零构建的独立鸿蒙应用。应用完整适配 **HarmonyOS SDK API 26（`26.0.0`）** 与 **DevEco Studio 26.0**，原生覆盖手机（`phone`）、平板（`tablet`）与鸿蒙 PC（`2in1`）多端形态。

## 上游项目与同步基线

| 项目 | 仓库地址 | 角色与同步基线 | 开源协议 |
| :--- | :--- | :--- | :--- |
| 云析安卓原版（YunX） | [CYQawa/YunX](https://github.com/CYQawa/YunX) | 原始上游项目 | AGPL-3.0 |
| 云析 Windows 桌面版（YunX-Desktop） | [tidain/YunX-Desktop](https://github.com/tidain/YunX-Desktop) | 桌面端上游基线：`v1.3.5`（commit `04bdd5c`） | AGPL-3.0 |
| 阿里云盘扩展 PR | [tidain/YunX-Desktop#171](https://github.com/tidain/YunX-Desktop/pull/171) | 阿里云盘 secp256k1 签名与资源库补全来源 | AGPL-3.0 |
| 云析鸿蒙版（本仓库） | [Alanine-gH/YunX-Harmony](https://github.com/Alanine-gH/YunX-Harmony) | 独立 HarmonyOS API 26 原生工程 | AGPL-3.0 |

## 核心功能

- **10 大网盘分享解析与转存**：支持阿里云盘、夸克、UC、百度、123、115、迅雷、139、光鸭、蓝奏云及蓝奏云优享版；自动识别粘贴文案中的链接与提取码，支持目录浏览、关键词筛选、批量转存与整夹递归下载。
- **7 大视频与图文平台解析**：内置 `VideoResolveApi`，支持哔哩哔哩（含短链追踪）、抖音无水印、小红书（视频与多图集）、Pixiv（多页原图）、快手、微博与 AcFun。
- **阿里云盘深度支持**：纯 ArkTS `BigInt` 实现 secp256k1 可恢复 Lower-S 设备会话签名，提升协议兼容性。
- **多端自适应**：基于 Stage 模式适配手机、平板与鸿蒙 PC（2in1）窗口尺寸。

## 构建与测试

1. 安装 **DevEco Studio 26.0** 及 **HarmonyOS SDK API 26（`26.0.0`）**。
2. 克隆本仓库并用 DevEco Studio 打开工程目录（`build-profile.json5` / `oh-package.json5`）。
3. 在工程设置中配置本机调试签名（请勿将私钥与证书提交到 Git），同步依赖后运行至模拟器或真机。
4. 详细 API 26 适配说明见 [docs/HARMONY_API26.md](docs/HARMONY_API26.md)。

## 许可证

本项目遵循 [AGPL-3.0](./LICENSE) 开源协议。仅供个人学习与合法内容备份使用，请遵守各目标平台服务条款与相关法律法规。
