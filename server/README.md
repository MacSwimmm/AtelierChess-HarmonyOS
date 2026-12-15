# Atelier Chess 公网联机后端（免费 Cloudflare Workers / Node.js 双模）

本目录提供 **Atelier Chess · 格弈** 的轻量化公网联机后端（`v0.8.0`），支持：
- **6 位好友房间码**（创建房间 / 输码加入 / 一键复制口令）
- **实时路人在线匹配**（按棋钟档位 `不限时 / 3+2 / 5+0 / 10+0` 自动配对）
- **低延迟 WebSocket 中转**（走法同步、棋钟校准、提和/认输/超时、互换黑白再战与心跳测延迟）
- **25 秒断线宽限期自动重连 & 状态同步**：非主动离场进入 25 秒保留窗口，原账号凭 `seat + userId` 校验重连后下发完整 `resync`（含 `uciHistory` 与双方棋钟余时），并拦截冒充抢座
- **服务端安全加固**：单帧 8 KB 上限（`1009`）、中继消息白名单、单连接 60 条 / 5 秒限流（`1008`）与防幽灵匹配清理

## 方案一：免费部署到 Cloudflare Workers（推荐，¥0/月）

Cloudflare Workers 免费版原生支持 SQLite Durable Objects 与 WebSocket Hibernation（每天 **100,000 次免费请求**，足够中小规模象棋联机使用）：

```powershell
cd server

# 1. 登录你的免费 Cloudflare 账号（会打开浏览器一键授权）
npx wrangler login

# 2. 一键部署至全球边缘节点
npx wrangler deploy
```

部署完成后终端会打印你的免费公网地址，例如：
`https://atelier-chess-online.<你的子域>.workers.dev`

> **中国大陆免代理直连提示**：由于 `*.workers.dev` 在国内部分网络环境下无法直连，建议在 `server/wrangler.toml` 中为 Worker 绑定一个免费自定义域名（例如本项目现网默认节点 `https://chess.atelierchess.dpdns.org`，通过 `routes = [{ pattern = "chess.atelierchess.dpdns.org", custom_domain = true }]` 接入 Cloudflare 自动免费 SSL），即可在国内 5G / Wi-Fi 下零代理直连。

打开鸿蒙 App →「在线联机」→ 展开「配置」→ 粘贴上述地址并点击「保存并测速」（或点击「恢复默认」回到内置直连节点），无需重新编译 App。

## 方案二：本机调试或国内轻量云服务器自建（零第三方依赖）

```powershell
cd server
node src/local-server.mjs --port 8787
```

运行 9 项自动化集成测试（覆盖建房、加房、匹配、走子、提和、满房/空房拦截、断线 25 秒重连补步、冒充重连拒绝、超大帧与限流防护）：

```powershell
cd server
node test/server.test.mjs
```
