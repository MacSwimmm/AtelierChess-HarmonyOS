# Atelier Chess · 格弈

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，采用 **SwissPoster（瑞士海报风）为主、Risograph（孔版印刷风）为辅、HarmonyOS Liquid Glass（原生沉静光感液态玻璃）点缀** 的三风格融合设计语言，配色采用清爽克制的矿物蓝绿三墨版体系。

## 核心特性

### 1. 人机对弈（原生 Stockfish 11 C++ 引擎）
- 通过 HarmonyOS NDK / NAPI（`entry/src/main/cpp/stockfish_napi.cpp`）将官方 **Stockfish 11** 引擎直接编译为 `libstockfish_napi.so`，同时支持真机 `arm64-v8a` 与模拟器 `x86_64`。
- 采用 `napi_create_async_work` 异步工作线程执行搜索，完全不阻塞 ArkUI 主渲染线程。
- 提供 5 档梯度棋力（入门 LV.01 ～ 宗师 LV.05）、执白/执黑选边、实时胜势评估条、搜索深度读数与 Stockfish 走法提示箭头。

### 2. 同机双人对弈（Tabletop Pass & Play）
- 专为「一台手机两人面对面下棋」打磨：默认开启 **面对面 180° 模式**，上方黑方棋手信息栏、黑方矢量棋子以及黑方兵升变选择器均自动旋转 180°，对面棋手可直接顺向阅览与落子。
- 底部液态玻璃胶囊栏支持一键切换「面对面 180°」与「经典同向」视角。

### 3. 完整 FIDE 国际象棋规则
- 纯 ArkTS 严格类型规则引擎（`entry/src/main/ets/engine/ChessEngine.ets`）：合法走法与将军校验、王车易位（长/短易位）、吃过路兵、兵升变、将杀/逼和/五十步/三次重复/子力不足判定、标准代数记谱（SAN）与完整悔棋栈。

### 4. 视觉与交互工艺
- **SwissPoster 主骨架**：紧贴零间距（`gap: 0`）网格、2px 深海墨硬分割线、非对称超大海报级排版、纯色块层级。
- **Risograph 印刷质感**：Canvas 绘制的 15° 倾角网点底（Halftone Bed）、钴蓝/翠绿套印对位十字标（Registration Mark）、双向零模糊套印错位硬阴影与 `100ms linear` 机械压感按钮。
- **HarmonyOS 原生沉静光感液态玻璃**：底部悬浮胶囊控制栏与着墨弹层优先接入 HarmonyOS API 26 `uiMaterial.ImmersiveMaterial`（含 `interactive` 形变与 `lightEffect` 沉静光感），并在低算力/模拟器上优雅降级为 `backgroundEffect` 磨砂材质与 `1vp` 顶部受光高光，配合 `110ms` 轻压与 `420ms` 弹簧回弹。
- **高工艺矢量棋子**：Canvas 原生路径绘制建筑几何 Staunton 棋子与微偏移印刷影，拒绝系统 Emoji。

## 环境与编译运行

- **IDE / SDK**：DevEco Studio 26.0.1 / HarmonyOS SDK API 26（含 OpenHarmony Native NDK）
- **编译 HAP**：
  ```powershell
  devecocli build
  ```
- **在模拟器运行**：
  ```powershell
  devecocli run --device 127.0.0.1:5555
  ```

## 开源许可

- Stockfish 11 源码位于 `entry/src/main/cpp/stockfish/`，遵循其原始 **GNU General Public License v3.0 (GPLv3)** 协议（见 `entry/src/main/cpp/stockfish/LICENSE.txt`）。
