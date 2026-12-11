# Atelier Chess · 格弈

原生纯血鸿蒙（HarmonyOS NEXT / API 26）国际象棋应用，采用 **Cinematic（电影暗场极简留白）× HarmonyOS Liquid Glass（高通透沉静光感液态玻璃）** 视觉语言，打造清爽、通透、低干扰的沉浸式对弈体验。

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

### 4. Cinematic × 高通透液态玻璃设计
- **电影暗场配色**：Film Black `#05060A` / Card Dark `#141821` / Warm White `#F3EFE8` / Warm Gold `#E4C063` / Silver `#9AA6B8`。
- **大气光影底层**：Canvas 渲染柔和暖金/银蓝光学焦散光带与远景透视细线，为上层液态玻璃提供真实可折射的光影背景。
- **高通透液态玻璃**：底部悬浮胶囊栏、次级按钮与设定/升变/结算弹层融合 HarmonyOS API 26 `uiMaterial.ImmersiveMaterial`、`backgroundEffect` 高饱和折射模糊、顶部弧面高光弯月与 1.2vp 镜面亮边，辅以 `110ms` 轻压与 `420ms` 弹簧回弹。
- **雕塑感矢量棋子**：Canvas 原生路径绘制暖象牙白棋与带微光轮廓的黑曜石黑棋。

## 编译与运行

```powershell
# 编译 HAP
devecocli build

# 安装运行至本地鸿蒙模拟器
devecocli run --device 127.0.0.1:5555
```

## 开源许可

- Stockfish 11 源码位于 `entry/src/main/cpp/stockfish/`，遵循其原始 **GNU General Public License v3.0 (GPLv3)** 协议。
