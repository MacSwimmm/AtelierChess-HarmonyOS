# Atelier Chess · 格弈

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，内置 **原生 Stockfish 11 C++ NAPI 引擎**、**「跟随系统 / 素影浅色 / 影金暗色」三态主题切换**、**GPU 硬件合成流动海浪丝绸光影**、**晶透液态玻璃交互**、**态势透视镜与赛后全盘分析**，以及 **60+ 经典与 Lichess 在线战术残局题库**。

## 核心特性

### 1. 人机对弈 × 原生 Stockfish 11 C++ 引擎
- 通过 HarmonyOS NDK / NAPI（`entry/src/main/cpp/stockfish_napi.cpp`）将官方 **Stockfish 11** 直接编译为 `libstockfish_napi.so`，同时支持真机 `arm64-v8a` 与模拟器 `x86_64`。
- 采用**单队列串行异步工作泵**与代次取消机制，冷启动预热、新局重置与深度搜索全在后台执行，零阻塞 ArkUI 主线程。
- 提供 **5 档梯度棋力**（入门 ELO ~900 ～ 宗师 ELO 3000+）、执白/执黑选边、**4 档费舍尔棋钟**（不限时 / 3+2 / 5+0 / 10+0）、智能提和/认输、未完棋局无损断点续弈（含后台同步落盘）。

### 2. 态势透视镜、恶手刹停与赛后全盘分析
- **专业模式开关**：普通模式提供极简大白话局势提示；开启专业模式后解锁引擎厘兵评分、搜索深度及 **态势透视镜**（64 格火力热力场、悬子预警、选子落点安危预判环）。
- **恶手刹停（Blunder Brake）**：走出大漏着时即时温和提示，支持一键「一念重走」与「看正解」。
- **赛后全盘分析**：逐手 Stockfish 评估 + Lichess 胜率准确率模型，自动评定白/黑双方准确率，标注妙手（`!!`）/ 好棋（`★`）/ 欠妥（`?!`）/ 失误（`?`）/ 恶手（`??`），绘制整局胜势曲线并一键跳转最大转折手复盘。

### 3. 同机双人对弈（Tabletop 面对面 180°）
- 专为一台手机两人面对面下棋打磨：默认开启 **面对面 180° 模式**，上方玩家信息栏、棋子、兵升变弹层及提和确认窗均自动旋转 180°（支持翻转棋盘同步自适应）。
- 底部液态玻璃胶囊栏支持一键切换「面对面 180°」与「经典同向」视角。

### 4. 每日一题 × 60+ 精选与 Lichess 在线战术残局
- 内置 **60 道精选战术残局**（杀棋、捉双、牵制、弃子、残局），全部通过 Hypium 战术完备性与无一步杀捷径自动化单测校验。
- 免费免登录接入 **Lichess 官方公开 API**（每日真题 + 扩展精选池），离线环境自动平滑映射本地每日一题。
- 默认开启 **「自由破局」模式**（任意合法变招均由引擎实时接招，不死板），同时支持一键切换「仅最优解」严格模式与独立最优解提示开关。

### 5. 完整 FIDE 规则、开局百科与标准 PGN 导出
- 纯 ArkTS 严格类型规则引擎（`entry/src/main/ets/engine/ChessEngine.ets`）：完整合法走法与绝对牵制校验、长短王车易位、吃过路兵、兵升变、将杀/逼和/五十步/三次重复/子力不足判定、标准 SAN 记谱流、无损悔棋栈与 42 条经典开局 ECO 百科识别。
- 一键生成标准 **PGN 棋谱**，支持复制剪贴板、导出 `.pgn` 文件及调起鸿蒙原生系统分享。

### 6. 双主题液态玻璃 × 多皮肤定制 × GPU 满帧动效
- **三态主题自适应**：支持「跟随系统 / ☼ 素影浅色 / ☾ 影金暗色」无缝切换并联动系统状态栏配色。
- **5 套棋盘皮肤 × 4 套棋子皮肤**：局内实时预览切换并持久化保存。
- **零卡顿 GPU 合成动画**：底层静态盘面与顶层飞行合成层分离，支持主子微抬弧度、易位双子同滑、吃子淡出与跃金星漪涟漪；搭配木质落子音效与机械短振触感反馈。

## 编译、测试与发布

```powershell
# 运行 DevEco ArkTS 静态代码检查
devecocli check lint

# 运行 Hypium 单元测试（16 项，覆盖 FIDE 规则、60 道题库、PGN、Lichess 与分析引擎）
$env:DEVECO_SDK_HOME = 'D:\DevTools\DevEcoStudio\sdk'
hvigorw test --no-daemon

# 编译 Debug / Release HAP（Release 已启用 ArkGuard 混淆）
devecocli build --build-mode debug
devecocli build --build-mode release

# 安装运行至本地鸿蒙模拟器
devecocli run --device 127.0.0.1:5555
```

正式发布签名、真机终检与上架步骤请参见 [RELEASE_CHECKLIST.md](./RELEASE_CHECKLIST.md)，版本变更见 [CHANGELOG.md](./CHANGELOG.md)，隐私说明见 [PRIVACY.md](./PRIVACY.md)。

## 开源许可

- 本项目（含内嵌的 Stockfish 11 源码 `entry/src/main/cpp/stockfish/`）遵循 **GNU General Public License v3.0 (GPLv3)** 许可协议，详见根目录 [LICENSE](./LICENSE)。
