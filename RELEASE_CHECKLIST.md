# Atelier Chess · 格弈 Release 发布操作清单（v0.8.0）

> 本文档为正式发布前的核对与执行手册。客户端核心代码、混淆规则、单元测试、服务端集成测试与 Release 混淆构建均已验证通过；剩余的公网直连域名、AGC 华为账号配置、正式发布签名及打 Tag 发版按下方分步清单完成即可。

## 一、已完成核查项

- [x] **应用元数据**：`AppScope/app.json5`（`bundleName: com.macswimmm.atelierchess`、`vendor: macswimmm`、`versionCode: 1000800`、`versionName: 0.8.0`）；`oh-package.json5` 与 `entry/oh-package.json5` 描述/作者/协议完善
- [x] **开源与隐私合规**：仓库根目录已补齐 `LICENSE`（GNU GPL v3.0，符合内嵌 Stockfish 11 GPLv3 源码许可要求）与 `PRIVACY.md`（含本地存储、Lichess、局域网与公网联机及 Account Kit 说明）
- [x] **签名密钥安全**：`.gitignore` 已屏蔽 `.sign/`、`*.p12`、`*.cer`、`*.p7b`、`*.csr`、`*.jks`、`*.keystore`
- [x] **代码静态检查**：`devecocli check lint` **0 Error**
- [x] **自动化测试**：`hvigorw test --no-daemon`（**31 / 31**，含 FIDE 全规则、60 道题库战术完备性、PGN、Lichess、分析引擎、手写路径、LAN 与公网重连协议）与 `node server/test/server.test.mjs`（**9 / 9** 服务端端到端集成测试，含断线重连补步与安全限流防护）全部通过
- [x] **Release 混淆配置**：`entry/build-profile.json5` 已在 `release` 模式启用 ArkGuard 混淆，`entry/obfuscation-rules.txt` 已保护 NAPI、Lichess、本地存档、LAN NDJSON、公网 WebSocket 及 Account Kit 全部 JSON 属性名
- [x] **Debug & Release 构建**：`devecocli build --build-mode debug` 与 `devecocli build --build-mode release` 均已验证编译打包成功

- [x] **公网联机后端与默认直连节点**：Cloudflare Workers + SQLite Durable Objects 已发布并绑定国内可直连免费自定义域名 `https://chess.atelierchess.dpdns.org`，且已设为 `AppSettingsService.DEFAULT_ONLINE_SERVER_URL` 开箱即用
- [x] **华为账号登录（Account Kit）**：已在 `entry/src/main/module.json5` 配置 AGC 应用级 `client_id`（`6917624527480812508`）并登记当前调试证书 SHA-256 指纹

---

## 二、正式上架 AppGallery 前需确认的步骤

### 1. 准备华为正式发布签名（上架 AppGallery 时必做）
1. 在 AGC 申请 **发布证书（`.cer`）** 与 **发布 Profile（`.p7b`）**，并搭配您的正式 `.p12` 密钥库，同时将发布证书的 SHA-256 指纹补录进 AGC 后台（保证正式签名包同样支持华为账号登录）。
2. 在 DevEco Studio（`File → Project Structure → Signing Configs`）中为 `release` 配置正式签名（**切勿提交私钥或密码到 Git 仓库**）。
3. 若上架 AppGallery，建议评估收紧 `entry/src/main/resources/base/profile/network_config.json` 的全局明文 HTTP 放行策略（公网正式服仅需 `https/wss`，局域网联机走原生 `TCPSocket` 不依赖明文 HTTP）。

### 2. 确认 Release ABI 策略（可选减包）
当前 `entry/build-profile.json5` 包含 `arm64-v8a` 与 `x86_64`（方便本地模拟器直接跑 Release 包）：
- 若上传 **华为应用市场（仅真机 arm64）** 且希望进一步缩小安装包体积（约可减少 ~1.5 MB），可在打包 `.app` 前临时仅保留 `"abiFilters": ["arm64-v8a"]`。
- 若同时发布 GitHub Release `.hap` 供模拟器与真机测试，保持双架构即可。

### 3. 生成正式 Release 安装包（`.hap` / `.app`）
```powershell
# 1) 生成 Release HAP（用于真机/模拟器安装测试与 GitHub Release 附件）
devecocli build --build-mode release

# 2) 生成上架 AppGallery Connect 所需的正式签名 APP 包
$env:DEVECO_SDK_HOME = 'D:\DevTools\DevEcoStudio\sdk'
hvigorw assembleApp --mode project -p product=default -p buildMode=release --no-daemon
```
产物路径：
- HAP：`entry\build\default\outputs\default\entry-default-signed.hap`
- APP：`build\outputs\default\Chess-default-signed.app`
- 混淆映射（**请妥善归档保存，用于线上崩溃栈还原**）：`entry\build\default\outputs\default\mapping\`

### 4. 真机 Release（含混淆）终检清单
请在真机安装 **签名后的 Release HAP** 后快速过一遍以下关键路径：
- [ ] 冷启动 Apple 风格手写开屏动画顺滑无闪屏，揭幕后首页双棋子交互顺畅，主题「跟随系统 / 素影 / 影金」切换与状态栏文字颜色一致
- [x] **人机对弈（Stockfish 11 Release 混淆验证）**：已在 HUAWEI Mate 70 Pro 真机 Release 混淆包实测 `1. e4 Nc6` 应着与开局识别正常（上架前可按需补测执黑/提和/恶手刹停全路径）
- [ ] **升变 + 棋钟 + 切后台**：升变弹窗弹出时棋钟暂停；切后台再返回前台棋钟不误扣时间；杀后台重开能自动无损恢复棋局
- [ ] **复盘 & 赛后全盘分析**：对局中点击记谱进入复盘再退出不死锁；终局运行全盘分析并查看两张胜势曲线图（终局卡 + 报告卡）
- [ ] **同机双人面对面 180°**：翻转棋盘后，上方棋子、顶部信息条、兵升变弹窗与提和确认窗旋转方向全部一致
- [ ] **每日一题 & Lichess 同步（重点验证混淆后 JSON 解析）**：联网同步今日 Lichess 真题成功；自由破局与仅最优解切换无死锁
- [ ] **局域网联机（LAN P2P）**：同 Wi-Fi / 热点下 mDNS 发现或 IP 直连成局，落子、棋钟、提和/认输、互换黑白再战正常
- [x] **公网在线联机 & 华为账号登录**：已在 HUAWEI Mate 70 Pro 5G-A 零代理环境下实测华为账号一键授权成功（`error_code: 0`）、6 位好友房、断线 25 秒重连同步、和棋、`3+2` 快速匹配与认输结算全部通过
- [ ] **PGN 导出与分享**：复制剪贴板、保存 `.pgn` 文件、调用鸿蒙系统分享正常

### 5. 发布 GitHub Release（等您确认后执行）
```powershell
# 打版本标签并推送
git tag -a v0.8.0 -m "Atelier Chess v0.8.0 — 格弈公测版（Stockfish 11 + 双联机 + 华为账号）"
git push origin v0.8.0

# （如已安装 GitHub CLI）创建 Release 并附上 CHANGELOG 内容与签名 HAP
gh release create v0.8.0 `
  entry\build\default\outputs\default\entry-default-signed.hap `
  --title "Atelier Chess · 格弈 v0.8.0" `
  --notes-file CHANGELOG.md
```

### 6. AppGallery Connect 上架材料清单
- 应用名称：`格弈 Chess`（副标题可填 `原生鸿蒙国际象棋 · Stockfish 引擎`）
- 隐私政策链接：可将本仓库 `PRIVACY.md` 托管链接填入 AGC 隐私政策 URL
- 软著 / 备案：按中国大陆应用市场要求准备 APP 备案号与实名开发者资质
- 宣传截图：建议分别截取「素影浅色首页」「影金暗色人机对弈」「态势透视镜 + 专业模式」「同机双人面对面 180°」「每日一题 & 赛后分析报告」5 张真机截图
