# Atelier Chess · 格弈

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，采用 **冰川蓝白通透极简留白 × HarmonyOS Liquid Glass（晶透沉静光感液态玻璃）** 视觉语言，配合原生 GPU 合成层零卡顿棋子缓动与弹簧交互控件，打造清爽、通透、低干扰的沉浸式对弈体验。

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

### 4. 冰川蓝白 × 晶透液态玻璃与丝滑动效
- **冰川蓝白配色**：冰雾白底 `#EEF5FC` / 瓷白 `#FFFFFF` / 北欧深蓝墨 `#0F243D` / 蔚蓝 `#1E6EEB` / 冰川雾蓝棋盘格 `#BED5EC`。
- **清透光影底层**：Canvas 渲染柔和流动的蔚蓝/冰青光学弧带与远景透视细线，为上层液态玻璃提供真实可折射的光影细节。
- **浅色晶透液态玻璃与弹簧交互**：底部悬浮胶囊、设定/升变/结算弹层融合 HarmonyOS API 26 `uiMaterial.ImmersiveMaterial` 与高饱和折射模糊，配合滑动分段器（`LiquidSlidingSegment`）、五档滑动棋力光环（`LiquidSlidingChipBar`）及弹簧压感按钮。
- **原生 GPU 合成层零卡顿落盘**：底层静态盘面与顶层轻量 GPU 飞行合成层分离，支持主子微抬弧度、易位双子同滑、被吃子淡出与落盘蔚蓝微光涟漪。

## 编译与运行

```powershell
# 编译 HAP
devecocli build

# 安装运行至本地鸿蒙模拟器
devecocli run --device 127.0.0.1:5555
```

## 开源许可

- Stockfish 11 源码位于 `entry/src/main/cpp/stockfish/`，遵循其原始 **GNU General Public License v3.0 (GPLv3)** 协议。
