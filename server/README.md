# Atelier Chess 公网联机后端（免费 Cloudflare Workers / Node.js 双模）

本目录提供 **Atelier Chess · 格弈** 的轻量化公网联机后端，支持：
- **6 位好友房间码**（创建房间 / 输码加入 / 一键复制口令）
- **实时路人在线匹配**（按棋钟档位 `不限时 / 3+2 / 5+0 / 10+0` 自动配对）
- **低延迟 WebSocket 中转**（走法同步、棋钟校准、提和/认输/超时、互换黑白再战与心跳测延迟）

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

打开鸿蒙 App →「在线联机」→ 展开「联机服务器设置」→ 粘贴上述地址并点击「保存并测速」，立即全球跨网联机（无需重新编译 App）。

## 方案二：本机调试或国内轻量云服务器自建（零第三方依赖）

```powershell
cd server
node src/local-server.mjs --port 8787
```

运行自动化集成测试（测试建房、加房、匹配、走子、提和、满房/空房拦截）：

```powershell
cd server
node test/server.test.mjs
```
