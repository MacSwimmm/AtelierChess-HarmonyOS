# 隐私政策（Privacy Policy）

**应用名称**：Atelier Chess · 格弈  
**包名**：`com.macswimmm.atelierchess`  
**最后更新日期**：2026-12-13

## 1. 数据收集声明

**Atelier Chess · 格弈** 是一款以本地离线体验为核心的国际象棋应用。我们**不收集、不上传、不出售**任何个人身份信息（PII），不集成第三方广告 SDK，也不进行用户行为追踪或数据画像。

## 2. 本地存储的数据

为提供完整的对弈与研习体验，以下数据仅保存在您的设备本地（HarmonyOS `Preferences` 沙箱存储），不会上传至任何开发者服务器：

- 应用偏好设置（视觉主题、棋盘/棋子皮肤、棋力、棋钟、音效/触感开关、专业模式、残局偏好与局域网联机昵称）
- 未完成的棋局进度与棋钟余时（用于断点续弈）
- 本地对局战绩统计与残局通关记录
- 离线缓存的每日一题与已拉取的 Lichess 公开战术题

卸载应用或清除应用数据即可彻底删除上述所有本地数据。

## 3. 权限使用说明

| 权限 | 用途说明 | 是否必需 |
| --- | --- | --- |
| `ohos.permission.VIBRATE` | 落子与按钮按压的触感震动反馈（可在设置页随时关闭） | 可选功能 |
| `ohos.permission.INTERNET` | 1）向 Lichess 公开免登录 API（`https://lichess.org/api/puzzle/*`）发起只读 HTTPS GET 请求以同步每日一题；2）用于**局域网联机（LAN P2P）**在同一 Wi-Fi 或手机热点下通过本地 TCP Socket 与 mDNS 直连另一台设备进行双人对弈，全部对局数据仅在局域网内两台设备之间传输，不经过任何第三方或开发者云端服务器。 | 可选功能 |
| `ohos.permission.GET_NETWORK_INFO` | 仅在打开「局域网联机」大厅时读取本机当前 Wi-Fi/局域网私有 IPv4 地址，用于在房主页面展示直连地址，绝不上传至任何外部服务器。 | 可选功能 |

## 4. 第三方服务

当您在线联网打开应用或主动点击「同步 Lichess」时，设备将直接向第三方开源国际象棋平台 **Lichess**（`https://lichess.org`）请求公开题库 JSON 数据，不附带任何账号凭据或设备标识符。该网络访问受 [Lichess 隐私政策](https://lichess.org/privacy) 约束。

## 5. 开源许可

本应用内嵌的 Stockfish 11 国际象棋引擎及本工程源码遵循 **GNU General Public License v3.0 (GPLv3)** 开源许可协议。

## 6. 联系我们

如对本隐私政策有任何疑问，请通过 GitHub 仓库 Issue 与开发者联系：  
https://github.com/MacSwimmm/AtelierChess-HarmonyOS/issues
