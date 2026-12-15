# 更新日志（Changelog）

本文档记录 **Atelier Chess · 格弈**（HarmonyOS NEXT / API 26）的所有重要变更，遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/) 规范。

## [0.8.0] - 2026-12-14（公测里程碑）

### 新增（Added）
- **Apple 风格极简纯白手写开屏动画**：
  - 重制 `LaunchSplashOverlay`，在纯白极简画布上以 4.2s 柔和笔迹书写 `Atelier Chess` 并定格 1.0s 后丝绒揭幕进入主页；冷启动延迟挂载主舞台并锁定纯白窗口底色，彻底消除系统图标闪现与首帧底色透视。
- **华为账号登录（Account Kit，免短信验证码）**：
  - 新增 `AccountService.ets`，原生集成 `@kit.AccountKit`（`HuaweiIDProvider` + `LoginWithHuaweiIDRequest`，含设备能力检查、`client_id` 前置校验、防重复拉起并发锁、CSRF `state` 校验、`nonce` 防重放、`PS256` 及 `getHuaweiIDState` 系统账号状态离线校验），个人开发者免费可用、零短信费用；同步内置「游客快速体验」无缝兜底。
- **公网在线联机（6 位好友房间码 + 实时快速匹配）**：
  - 新增 `server/` 免费公网联机后端：支持 **Cloudflare Workers + SQLite Durable Objects**（免费版 ¥0/月，WebSocket Hibernation API）与零第三方依赖的 `Node.js` 本地/自建服务双模运行，附 6 项端到端服务端集成测试（`server/test/server.test.mjs` 全通过）。
  - 新增客户端 `OnlineProtocol.ets`、`OnlineChessService.ets` 与双主题液态玻璃大厅 `OnlineLobbyOverlay.ets`：支持一键复制/智能识别微信邀请口令中的 6 位房间码、按棋钟档位实时快速匹配、服务器地址界面内免重编配置与 `/health` 一键测速。
  - 首页底部升级为对称 2×2 液态玻璃架构网格（`同机双人 | 残局研习` + `在线联机 | 局域网联机`），对弈舞台完整适配 `'online'` 模式（自动翻转、实时 `ms` 延迟、棋钟同步、远程提和/认输/互换黑白再战、赛后 Stockfish 分析与实名 PGN 导出）。
- **零服务器局域网联机对弈（LAN P2P）**：
  - 新增 `LanProtocol.ets`（字节流拆粘包 UTF-8 NDJSON 协议、IPv4 私有网段优选、地址解析与 mDNS 元数据编解码）、`LanChessService.ets`（原生 `TCPSocketServer` / `TCPSocket` + `mDNS` 自动发现与广播 + 5 秒心跳保活与 15 秒断线检测）与双主题大厅 `LanLobbyOverlay.ets`。

### 修复与加固（Fixed & Hardened）
- **公网联机与登录全链路加固**：客户端新增 10s 建连握手超时、12s 匹配入房超时、20s 心跳断线检测、前台切回即刻探活、发送失败保护与 **25 秒宽限期自动指数退避重连 + 漏步/棋钟快照同步（`reconnect` / `resync`）**；大厅输入框未点保存时自动同步落盘，对局状态机完全隔离旧会话；双端服务端（Cloudflare Workers & Node.js）补齐防幽灵匹配、已开局房间拒绝迟入、同账号重入挤下线、原身份校验重连、单帧 8 KB 上限、消息白名单、单连接限流及 RFC6455 分片帧支持（9 / 9 服务端集成测试全过）。
- **每日一题与「仅最优解」全链路修复**：修复棋盘飞行动画层拦截回吃点击的问题；「仅最优解」支持等效将杀与 Stockfish 等效最优着法核验；修复选题竞态锁死、Lichess FEN / 易位 UCI / 50 步半回合计数归零及 `p41` 闪将校验。
- **发版文案与版本收口**：将登录报错与联机大厅提示润色为面向普通玩家的友好文案（保留 `hilog` 工程诊断日志）；配置华为 AGC `client_id` 与国内免代理直连公网节点 `https://chess.atelierchess.dpdns.org` 开箱即用；统一版本号为 `0.8.0`（`versionCode: 1000800`），并更新 `obfuscation-rules.txt` 与 `RELEASE_CHECKLIST.md`。

---

## [0.7.0] - 2026-12-13（单机完整版基线）

### 核心特性（Added）
- **原生 Stockfish 11 C++ NAPI 引擎**：通过 HarmonyOS NDK / NAPI（`libstockfish_napi.so`）集成 Stockfish 11，支持 `arm64-v8a` 与 `x86_64` 双架构；采用单队列串行异步工作泵与代次取消机制，零阻塞主线程。
- **人机对弈与赛后全盘分析**：
  - 5 档梯度棋力（入门 ELO ~900 ～ 宗师 ELO 3000+）、执白/执黑选边、4 档费舍尔棋钟（不限时 / 3+2 / 5+0 / 10+0）。
  - 专业模式开关：普通模式提供极简大白话局势解读；专业模式解锁精准厘兵评分、搜索深度、64 格火力热力场「态势透视镜」、悬子预警与落点安危预判环。
  - 恶手刹停（Blunder Brake）一念重演与赛后逐手 Stockfish 全盘分析（Lichess 胜率准确率模型、妙手/好棋/欠妥/失误/恶手分级、胜势走势曲线与最大转折手定位）。
- **同机双人对弈（Tabletop 180°）**：默认支持面对面 180° 倒置视角（棋子、顶部信息条、兵升变弹层与提和弹窗同步自适应翻转），并支持一键切换经典同向模式。
- **每日一题 & 60+ 战术残局题库**：
  - 内置 60 道经战术完备性单测校验的经典杀棋、捉双、牵制、弃子与残局题目。
  - 接入 Lichess 公开免费 API（`lichess.org/api/puzzle/daily` 与精选扩展题库），离线自动平滑回退本地日历映射题。
  - 支持「自由破局」（引擎实时接招，不死板）与「仅最优解」双模式切换，以及独立最优解提示开关。
- **视觉与交互体系**：
  - 电影级 GPU 冷启动开屏动画（建筑 8×8 鎏金细线底纹、双层扩散金环、旋转星轨、白玉骑士徽章流金扫光、杂志级「格弈 / ATELIER CHESS」排印揭示，无缝承接系统启动窗并丝绒揭幕至海洋首页，支持轻触立即跳过）。
  - 跟随系统 / 晴澜素影浅色 / 影金暗色三态主题实时切换，自动联动系统状态栏文字颜色。
  - GPU 硬件合成流动海洋光影、晶透液态玻璃弹层、5 套棋盘皮肤 × 4 套棋子皮肤、GPU 零卡顿落盘动画与木质落子音效 / 高振幅触感反馈。
- **完整 FIDE 规则、断点续弈与 PGN 导出**：
  - 完整 FIDE 合法走法、王车易位、吃过路兵、兵升变、将杀/逼和/五十步/三次重复/子力不足判定、42 条经典开局百科识别。
  - 未完棋局无损持久化存档与后台同步落盘；支持标准 PGN 棋谱预览、剪贴板复制、`.pgn` 文件导出与鸿蒙系统分享。

### 稳定性修复与发布前加固（Fixed & Hardened）
- **Stockfish C++ NAPI**：校验双方王棋合法性防畸形 FEN 崩溃；过滤 `VALUE_INFINITE`/`VALUE_NONE` 哨兵评分防 `+M0` 异常；去除重复线程池重建。
- **内置题库严谨性修复**：修复 6 道存在反杀或防守漏洞的战术题（`p27`/`p32`/`p50`/`p51`/`p52`/`p55`）、消除 3 道两步杀题的一步杀捷径（`p08`/`p29`/`p31`）并平衡 `p38` 子力；新增 Hypium 战术完备性自动化校验。
- **棋钟与对局状态机**：修复升变弹窗与切后台期间棋钟继续走时及超时后仍可升变的问题；修复 AI 思考期间进入复盘/全盘分析导致的盘面错位与退出复盘后死锁；修复提和竞态、悔棋/续局后恶手教练状态失步与复盘退出重弹终局卡。
- **残局与 Lichess 同步**：修复自由破局偏离主线后切「仅最优解」导致的死锁、异常断网时 6 连超时卡顿、每日一题 UTC 时区缓存错位、以及每日一题 ID 导致已破题数超过题库总数的问题。
- **资源与持久化安全**：修复 `FeedbackService` 异常路径下的 `rawFd` 与 `SoundPool` 生命周期泄漏；全量迁移至非废弃 `preferences.getPreferences(context, { name })` 接口；加固 `GameSessionService` 反序列化校验与后台 `flushSync`；修复 `AppSettingsService` 切换手动主题后污染系统深浅色记录。
- **发布混淆与 UI 适配**：为 `release` 构建启用 ArkGuard 代码混淆并在 `obfuscation-rules.txt` 中完整保留 NAPI、Lichess JSON 与存档 DTO 属性名；为设定/终局/分析弹层增加可滚动约束防止小屏裁切；修复面对面 180° 翻转同步与多处 `ForEach` 键稳定性问题。
