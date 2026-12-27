# 迅雷登录与设置页修复记录（2026-12-26）

## 1. 设置页「死页面」
- 根因：`SettingsTab.ets` 中 `navRow` / `switchRow` 两个 `@Builder` 按值传参，ArkTS 按值 Builder 不随状态刷新，开关与数值点击后界面无变化。
- 修复：改为按引用传参（`$$: SettingsNavRowParam` / `SettingsSwitchRowParam`），保存链路（`StorageService.saveSettings`）本身无需改动。

## 2. 迅雷登录
- 根因：整段 `credentials_*.json` 被直接当作 Bearer token，且缺少 `X-Device-Id` / `X-Client-Version` 请求头，导致「Token 无效或已过期」。
- 修复：新增 `XunleiApi.parseCredential`，兼容凭据 JSON、带引号 JSON、裸 token，取 `access_token` / `device_id` / `captcha_token` 并补齐请求头；错误信息附带服务端原因。
- 跳转 App：迅雷 App 授权没有回调通道，登录页不再拦截 scheme 跳转、也不再展示「跳转快登」，保持在网页登录后自动捕获 localStorage 凭据。

## 3. 验证
- `hvigorw assembleHap`（release）构建成功。
- Hypium 单测 17/17 通过（新增 `xunleiCredentialParsedInsteadOfWholeJson`）。
- 未在真机上实测迅雷登录，需用户安装后确认。
