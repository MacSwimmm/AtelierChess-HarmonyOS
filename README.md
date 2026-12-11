# Atelier Chess · 格弈

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，内置 **「晴澜浅色（蔚蓝丝绸海浪）」与「影金暗色（电影暗场暖金）」一键双主题切换**，搭配 **GPU 硬件合成流动海浪丝绸光影**、**HarmonyOS 晶透沉静光感液态玻璃** 与 **零卡顿 GPU 棋子落盘动效**。

## 核心特性

### 1. 人机对弈（原生 Stockfish 11 C++ 引擎）
- 通过 HarmonyOS NDK / NAPI（`entry/src/main/cpp/stockfish_napi.cpp`）将官方 **Stockfish 11** 引擎直接编译为 `libstockfish_napi.so`，同时支持真机 `arm64-v8a` 与模拟器 `x86_64`。
- 采用 `napi_create_async_work` 后台异步线程搜索，零阻塞 ArkUI 主线程。
- 提供 5 档梯度棋力（入门 ～ 宗师）、执白/执黑选边、2vp 极细暖金胜势条、实时评分与 Stockfish 暖金走法提示箭头。

### 2. 同机双人对弈（Tabletop 面对面模式）
- 专为一台手机两人面对面下棋打磨：默认开启 **面对面 180° 模式**，上方黑方信息栏、16 枚黑方矢量棋子以及黑方兵升变弹层均自动倒置 180°。
- 底部液态玻璃胶囊栏支持一键切换「面对面 180°」与「经典同向」视角。

### 3. 完整 FIDE 国际象棋规则
- 纯 ArkTS 严格类型规则引擎（`entry/src/main/ets/engine/ChessEngine.ets`）：合法走法与将军校验、长短王车易位、吃过路兵、兵升变、将杀/逼和/五十步/三次重复/子力不足判定、标准 SAN 记谱流与完整悔棋栈。

### 4. 深浅双主题一键切换 × GPU 流动海浪与晶透液态玻璃
- **双主题实时切换**：首页右上角与局内设定弹层均支持一键在「☀ 晴澜浅色（蔚蓝/冰青/柔紫丝绸海浪）」与「☾ 影金暗色（电影暗场暖金极光）」间无缝切换，并自动联动系统状态栏文字颜色。
- **0% JS 占用的 GPU 流动海浪背景**：三层交错周期（9.2s / 6.8s / 5.4s）的丝绸波浪与首页失重漂浮骑士雕塑全部由 HarmonyOS RenderService GPU 合成器原生驱动，满帧 60/120fps 柔缓起伏，在底部液态玻璃胶囊后方持续产生流动折射光影。
- **原生 GPU 合成层零卡顿落盘与弹簧交互**：底层静态盘面与顶层轻量 GPU 飞行合成层分离，支持主子微抬弧度、易位双子同滑、被吃子淡出与落盘微光涟漪；搭配滑动分段器（`LiquidSlidingSegment`）、五档滑动棋力光环（`LiquidSlidingChipBar`）及弹簧压感按钮。

## 编译与运行

```powershell
# 编译 HAP
devecocli build

# 安装运行至本地鸿蒙模拟器
devecocli run --device 127.0.0.1:5555
```

## 开源许可

- Stockfish 11 源码位于 `entry/src/main/cpp/stockfish/`，遵循其原始 **GNU General Public License v3.0 (GPLv3)** 协议。
