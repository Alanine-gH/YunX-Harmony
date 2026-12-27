# 迅雷登录与设置页修复记录（2026-12-26）

## 1. 设置页「死页面 / 死数据」

- 根因：SettingsTab.ets 用 @Builder + 按值传参渲染设置行。ArkTS 按值 Builder 的参数是渲染那一刻的快照，
  this.settings 后续变化不会回灌到 Toggle 与摘要文本，因此开关拨不动、摘要不刷新，看起来「全都不能设置」。
  前一版改成按引用（$$:）仍未生效，按引用同样拿不到实时状态。
- 修复：放弃 Builder 传参，34 处设置行全部改为在 build() 内联渲染，直接读取 this.settings.*，
  保证状态变更即触发重绘；保存链路 StorageService.saveSettings 依旧写 preferences。
- 附加：设置页顶部新增「已保存 · 时间」反馈，保存后立即落盘并重新应用主题。

## 2. 迅雷登录

- 根因：整段 credentials_*.json 被直接当作 Bearer token，且缺 X-Device-Id → 服务端报「token 无效」「请求参数缺失」。
- 修复：
  - 新增 XunleiApi.parseCredential，兼容凭据 JSON / 带引号 JSON / 裸 token，取 access_token、device_id、captcha_token；
  - 请求头补齐 X-Device-Id（网页 deviceid Cookie，缺失时用 token 派生的稳定 32 位设备号）、X-Client-Version、X-Captcha-Token；
  - 登录页脚本支持子账号 credentials_<clientId>@<sub>，并抓取网页 captcha_<clientId>；
  - 迅雷不再拦截 scheme 跳转官方 App（无回调通道），改为网页登录后自动捕获凭据。

## 3. 新增鸿蒙原生特性

- 系统文件选择器备份：新增 FileBackupService（@kit.CoreFileKit DocumentViewPicker），
  设置页支持「导出到系统文件 / 从系统文件导入」AES-256-GCM 加密备份。
- 系统分享面板：HarmonyFeatureService.shareText() 走 ohos.want.action.sendData，解析页新增「分享」按钮（带提取码）。
- 服务卡片实时刷新：卡片注册时记录 formId，下载进度变化时调用 formProvider.updateForm 实时更新卡片标题与速率。

## 4. 验证

- hvigorw assembleHap（release）构建成功；Hypium 单测 17/17 通过。
- 真机交互（设置项即时生效、迅雷登录）需用户安装后实测。
