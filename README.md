# Atelier Chess · 格弈

[![Release](https://img.shields.io/badge/version-v0.8.0-0F5C4E.svg)](https://github.com/MacSwimmm/AtelierChess-HarmonyOS/releases/tag/v0.8.0)
[![HarmonyOS](https://img.shields.io/badge/HarmonyOS%20NEXT-API%2026-0A59F7.svg)](#编译测试与发布)
[![Engine](https://img.shields.io/badge/Engine-Stockfish%2011%20C%2B%2B%20NAPI-2D3748.svg)](#1-人机对弈--原生-stockfish-11-c-引擎)
[![Online](https://img.shields.io/badge/Online-Cloudflare%20Workers%20%C2%B7%20%C2%A50-F38020.svg)](#3-公网在线联机华为账号登录--好友-6-位房间码--实时匹配)
[![License](https://img.shields.io/badge/License-GPLv3-blue.svg)](./LICENSE)

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，内置 **原生 Stockfish 11 C++ NAPI 引擎**、**公网在线联机（华为账号一键登录 + 国内免代理直连 + 6 位好友房 + 快速匹配 + 25 秒断线自动重连）**、**零服务器局域网联机（LAN mDNS + TCP）**、**「跟随系统 / 素影浅色 / 影金暗色」三态主题切换**、**GPU 硬件合成流动海浪丝绸光影**、**晶透液态玻璃交互**、**态势透视镜与赛后全盘分析**，以及 **60+ 经典与 Lichess 在线战术残局题库**。

## 核心特性

### 1. 人机对弈 × 原生 Stockfish 11 C++ 引擎
- 通过 HarmonyOS NDK / NAPI（`entry/src/main/cpp/stockfish_napi.cpp`）将官方 **Stockfish 11** 直接编译为 `libstockfish_napi.so`，同时支持真机 `arm64-v8a` 与模拟器 `x86_64`。
- 采用**单队列串行异步工作泵**与代次取消机制，冷启动预热、新局重置与深度搜索全在后台执行，零阻塞 ArkUI 主线程。
- 提供 **5 档梯度棋力**（入门 ELO ~900 ～ 宗师 ELO 3000+）、执白/执黑选边、**4 档费舍尔棋钟**（不限时 / 3+2 / 5+0 / 10+0）、智能提和/认输、未完棋局无损断点续弈（含后台同步落盘）。

### 2. 态势透视镜、恶手刹停与赛后全盘分析
- **专业模式开关**：普通模式提供极简大白话局势提示；开启专业模式后解锁引擎厘兵评分、搜索深度及 **态势透视镜**（64 格火力热力场、悬子预警、选子落点安危预判环）。
- **恶手刹停（Blunder Brake）**：走出大漏着时即时温和提示，支持一键「一念重走」与「看正解」。
- **赛后全盘分析**：逐手 Stockfish 评估 + Lichess 胜率准确率模型，自动评定白/黑双方准确率，标注妙手（`!!`）/ 好棋（`★`）/ 欠妥（`?!`）/ 失误（`?`）/ 恶手（`??`），绘制整局胜势曲线并一键跳转最大转折手复盘。

### 3. 公网在线联机（华为账号登录 × 好友 6 位房间码 × 实时匹配）
- **华为账号免验证码一键登录（Account Kit）**：原生集成 `@kit.AccountKit`（`LoginWithHuaweiIDRequest`），个人开发者免费可用、免手机号与短信验证码，已在 **HUAWEI Mate 70 Pro** 真机实测秒级静默授权通过；同时提供「游客试玩」兜底模式。
- **好友约战 + 实时在线匹配**：支持创建 6 位房间码并一键复制微信/QQ 邀请口令（客机粘贴整段口令自动提取 6 位房间码）；支持按棋钟档位（不限时 / 3+2 / 5+0 / 10+0）实时路人快速匹配。
- **国内免代理直连 + 25 秒断线自动重连**：默认内置国内免代理直连公网节点 `https://chess.atelierchess.dpdns.org`（基于 Cloudflare Workers + SQLite Durable Objects + 免费自定义域名，客户端采用 **IPv4 优先双栈探测回退**，实测国内 5G-A 直连开箱即用）；支持局中网络波动 **25 秒宽限期自动指数退避重连 + 漏步/棋钟状态快照同步（`reconnect` / `resync`）**，并内置单帧 8 KB 限制、消息白名单、单连接限流与原身份防抢座校验。
- **零成本自托管后端（[`server/`](./server/README.md)）**：同时支持 **Cloudflare Workers**（免费版每日 100,000 次请求，¥0/月）与零第三方依赖的 **Node.js** 本地/云服务器双模运行，App 内可直接切换地址或一键恢复默认。

### 4. 局域网联机对弈（零服务器 · 同 Wi-Fi / 热点直连）
- **免注册、零云端依赖**：基于 HarmonyOS `@kit.NetworkKit` 原生 `TCPSocketServer` / `TCPSocket` 与 `mDNS` 实现点对点直连对弈。
- **自动发现 + 地址直连双通道**：房主建房后自动广播 mDNS 服务（支持自定义昵称、执白/执黑、费舍尔棋钟与一键复制直连地址）；客机端自动发现附近房间，也支持手动输入 `IP` 或 `IP:端口` 跨网段/热点直连。
- **完整联机对弈体验**：字节级拆粘包 UTF-8 NDJSON 协议、5 秒心跳保活与实时延迟（`ms`）显示、棋钟同步、远程提和与应答、投子认输、互换黑白再战邀约、断线优雅提示，赛后支持本地 Stockfish 全盘分析与双方实名 PGN 导出。

### 5. 同机双人对弈（Tabletop 面对面 180°）
- 专为一台手机两人面对面下棋打磨：默认开启 **面对面 180° 模式**，上方玩家信息栏、棋子、兵升变弹层及提和确认窗均自动旋转 180°（支持翻转棋盘同步自适应）。
- 底部液态玻璃胶囊栏支持一键切换「面对面 180°」与「经典同向」视角。

### 6. 每日一题 × 60+ 精选与 Lichess 在线战术残局
- 内置 **60 道精选战术残局**（杀棋、捉双、牵制、弃子、残局），全部通过 Hypium 战术完备性与无一步杀捷径自动化单测校验。
- 免费免登录接入 **Lichess 官方公开 API**（每日真题 + 扩展精选池），离线环境自动平滑映射本地每日一题。
- 默认开启 **「自由破局」模式**（任意合法变招均由引擎实时接招，不死板），同时支持一键切换「仅最优解」严格模式（支持等效将杀与 Stockfish 等效最优解核验）与独立最优解提示开关。

### 7. 完整 FIDE 规则、开局百科与标准 PGN 导出
- 纯 ArkTS 严格类型规则引擎（`entry/src/main/ets/engine/ChessEngine.ets`）：完整合法走法与绝对牵制校验、长短王车易位、吃过路兵、兵升变、将杀/逼和/五十步/三次重复/子力不足判定、标准 SAN 记谱流、无损悔棋栈与 42 条经典开局 ECO 百科识别。
- 一键生成标准 **PGN 棋谱**，支持复制剪贴板、导出 `.pgn` 文件及调起鸿蒙原生系统分享。

### 8. 双主题液态玻璃 × Apple 风格手写开屏 × GPU 满帧动效
- **极简纯白手写开屏**：冷启动呈现 Apple 风格手写笔迹动画（`Atelier Chess`），柔和定格后无缝揭幕进入主页。
- **三态主题自适应**：支持「跟随系统 / ☼ 素影浅色 / ☾ 影金暗色」无缝切换并联动系统状态栏配色。
- **5 套棋盘皮肤 × 4 套棋子皮肤**：局内实时预览切换并持久化保存。
- **零卡顿 GPU 合成动画**：底层静态盘面与顶层飞行合成层分离，支持主子微抬弧度、易位双子同滑、吃子淡出与跃金星漪涟漪；搭配木质落子音效与机械短振触感反馈。

## 目录结构

```text
Chess/
├── AppScope/                          # 应用级配置（bundleName、版本 0.8.0）
├── entry/
│   ├── src/main/cpp/                  # Stockfish 11 源码与 C++ NAPI 异步桥接层
│   ├── src/main/ets/
│   │   ├── engine/                    # FIDE 规则引擎、开局百科、PGN、Stockfish 桥、全盘分析
│   │   ├── service/                   # 华为账号、公网/LAN 联机协议与服务、Lichess、存档与设置
│   │   ├── components/                # 棋盘渲染、液态玻璃动效、手写开屏、联机与分析弹层
│   │   └── pages/                     # 主舞台 Index.ets
│   ├── src/test/                      # Hypium 单元测试（31 项）
│   └── obfuscation-rules.txt          # Release ArkGuard 混淆保留规则
├── server/                            # 免费公网联机后端（Cloudflare Workers / Node.js 双模 + 9 项集成测试）
├── CHANGELOG.md                       # 版本变更记录
├── PRIVACY.md                         # 隐私政策说明
├── RELEASE_CHECKLIST.md               # 发布签名、真机终检与 AppGallery 上架清单
└── LICENSE                            # GNU GPL v3.0
```

## 编译、测试与发布

```powershell
# 运行 DevEco ArkTS 静态代码检查
devecocli check lint

# 运行 Hypium 单元测试与服务端集成测试（31 项客户端单测 + 9 项服务端端到端集成测试）
$env:DEVECO_SDK_HOME = 'D:\DevTools\DevEcoStudio\sdk'
hvigorw test --no-daemon
node server\test\server.test.mjs

# 编译 Debug / Release HAP（Release 已启用 ArkGuard 混淆）
devecocli build --build-mode debug
devecocli build --build-mode release

# 安装运行至本地鸿蒙模拟器或真机
devecocli run --device 127.0.0.1:5555
```

### v0.8.0 质量验证概览
- **ArkTS 静态检查**：`devecocli check lint` **0 Error**
- **客户端自动化测试**：`hvigorw test --no-daemon` **31 / 31 PASS**
- **服务端集成测试**：`node server/test/server.test.mjs` **9 / 9 PASS**（建房、加房、匹配、断线 25s 重连补步、身份防抢座、8 KB 帧限制与速率限制）
- **真机实测（HUAWEI Mate 70 Pro · HarmonyOS 7.0.0 · 5G-A 零代理 · Release 混淆包）**：公网健康探测、华为账号一键登录（`error_code: 0`）、6 位好友房对局与断线重连、`3+2` 快速匹配、Stockfish 11 人机回归全链路通过

正式发布签名、真机终检与上架步骤请参见 [RELEASE_CHECKLIST.md](./RELEASE_CHECKLIST.md)，版本变更见 [CHANGELOG.md](./CHANGELOG.md)，隐私说明见 [PRIVACY.md](./PRIVACY.md)。

## 开源许可

- 本项目（含内嵌的 Stockfish 11 源码 `entry/src/main/cpp/stockfish/`）遵循 **GNU General Public License v3.0 (GPLv3)** 许可协议，详见根目录 [LICENSE](./LICENSE)。
