# Atelier Chess · 格弈 Release 发布操作清单（v1.0.0）

> 本文档为正式发布前已就绪的核对与执行手册。所有代码修复、混淆规则、单测与 Release 构建均已验证通过；实际打 Tag、发布 GitHub Release 及华为应用市场（AppGallery Connect）签名上架请由您确认后执行。

## 一、发布前已自动完成的核查项

- [x] **应用元数据**：`AppScope/app.json5`（`bundleName: com.macswimmm.atelierchess`、`vendor: macswimmm`、`versionCode: 1000000`、`versionName: 1.0.0`）；`oh-package.json5` 与 `entry/oh-package.json5` 描述/作者/协议完善
- [x] **开源合规**：仓库根目录已补齐 `LICENSE`（GNU GPL v3.0，符合内嵌 Stockfish 11 GPLv3 源码许可要求）与 `PRIVACY.md`
- [x] **签名密钥安全**：`.gitignore` 已屏蔽 `.sign/`、`*.p12`、`*.cer`、`*.p7b`、`*.csr`、`*.jks`、`*.keystore`
- [x] **代码静态检查**：`devecocli check lint` **0 Error**
- [x] **自动化单测**：`hvigorw test --no-daemon` **16 / 16 全部通过**（含 FIDE 全规则、60 道内置题库战术完备性与无一步杀捷径校验、PGN 转义、Lichess 解析、赛后分析与战术透视引擎）
- [x] **Release 混淆配置**：`entry/build-profile.json5` 已在 `release` 模式启用 ArkGuard 混淆，`entry/obfuscation-rules.txt` 已保护全部 NAPI、Lichess API 及本地存档 JSON 字段
- [x] **Debug & Release 构建**：`devecocli build --build-mode debug` 与 `devecocli build --build-mode release` 均已验证编译打包成功（`entry-default-unsigned.hap` 约 4.8 MB）

---

## 二、正式发布前需您亲自确认与执行的步骤

### 1. 准备华为正式发布签名（AppGallery Connect）
1. 登录 [华为开发者联盟 / AppGallery Connect](https://developer.huawei.com/consumer/cn/service/josp/agc/index.html)，创建或确认应用 `com.macswimmm.atelierchess`。
2. 申请 **发布证书（`.cer`）** 与 **发布 Profile（`.p7b`）**，并搭配您的正式 `.p12` 密钥库。
3. 在 DevEco Studio（`File → Project Structure → Signing Configs`）中为 `release` 配置正式签名（**切勿提交私钥或密码到 Git 仓库**）。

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
- [ ] 冷启动首页无卡顿，海洋丝绸背景 + 双棋子交互顺畅，主题「跟随系统 / 素影 / 影金」切换与状态栏文字颜色一致
- [ ] **人机对弈（执白 & 执黑）**：Stockfish 正常应着、胜势条执黑镜像正确、提和/认输/悔棋/恶手刹停/提示箭头正常
- [ ] **升变 + 棋钟 + 切后台**：升变弹窗弹出时棋钟暂停；切后台再返回前台棋钟不误扣时间；杀后台重开能自动无损恢复棋局
- [ ] **复盘 & 赛后全盘分析**：对局中点击记谱进入复盘再退出不死锁；终局运行全盘分析并查看两张胜势曲线图（终局卡 + 报告卡）
- [ ] **同机双人面对面 180°**：翻转棋盘后，上方棋子、顶部信息条、兵升变弹窗与提和确认窗旋转方向全部一致
- [ ] **每日一题 & Lichess 同步（重点验证混淆后 JSON 解析）**：联网同步今日 Lichess 真题成功；自由破局与仅最优解切换无死锁
- [ ] **PGN 导出与分享**：复制剪贴板、保存 `.pgn` 文件、调用鸿蒙系统分享正常

### 5. 发布 GitHub Release（等您确认后执行）
```powershell
# 打正式版本标签并推送
git tag -a v1.0.0 -m "Atelier Chess v1.0.0 — HarmonyOS NEXT 首个正式版"
git push origin v1.0.0

# （如已安装 GitHub CLI）创建 Release 并附上 CHANGELOG 内容与签名 HAP
gh release create v1.0.0 `
  entry\build\default\outputs\default\entry-default-signed.hap `
  --title "Atelier Chess · 格弈 v1.0.0" `
  --notes-file CHANGELOG.md
```

### 6. AppGallery Connect 上架材料清单
- 应用名称：`格弈 Chess`（副标题可填 `原生鸿蒙国际象棋 · Stockfish 引擎`）
- 隐私政策链接：可将本仓库 `PRIVACY.md` 托管链接填入 AGC 隐私政策 URL
- 软著 / 备案：按中国大陆应用市场要求准备 APP 备案号与实名开发者资质
- 宣传截图：建议分别截取「素影浅色首页」「影金暗色人机对弈」「态势透视镜 + 专业模式」「同机双人面对面 180°」「每日一题 & 赛后分析报告」5 张真机截图
