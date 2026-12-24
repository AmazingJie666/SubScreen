<div align="center">

<img src="assets/icon.png" width="112" height="112" alt="SubScreen App Icon" />

# SubScreen · 副屏小窗

**把藏在副屏里的窗口，拖回你的 MacBook 主屏。**

一个极简、超轻量（原生 Swift，~1.1 MB 含高清图标）、零付费墙的 macOS 菜单栏工具。  
当你的外接显示器切走信号给 Windows / 主机时，直接在主屏浮窗里看到并管理副屏窗口——**拖拽即回，一键拉回，随时折叠成迷你胶囊不遮挡视野。**

[English](README.en.md) · [下载最新版 Release](https://github.com/AmazingJie666/SubScreen/releases/latest) · [快速上手](#-快速开始) · [反馈问题](https://github.com/AmazingJie666/SubScreen/issues)

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B-111318?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple_Silicon-arm64-0A84FF?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-Native-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift Native" />
  <img src="https://img.shields.io/badge/Size-~1.1_MB-30D158?style=flat-square" alt="Size ~1.1 MB" />
  <img src="https://img.shields.io/badge/License-MIT-6E7681?style=flat-square" alt="MIT License" />
</p>

</div>

---

<p align="center">
  <img src="assets/hero.jpg" width="100%" alt="SubScreen Hero Banner" />
</p>

## 为什么做这个工具？

一台外接显示器同时连着 **Mac + Windows（或游戏主机）** 时，切走信号源后，绝大多数显示器**不会断开 HDMI / DP 的握手信号**。macOS 会以为外接屏仍在线，于是：
- 新打开的浏览器、文档、IDE 窗口默认落在看不见的副屏上；
- 你只能盲拖鼠标去「捞」窗口，或者频繁进系统设置开/关镜像；
- 现有工具要么偏重（整套窗口管理器），要么画中画**只能看不能拖**，要么核心功能收费。

**SubScreen 只解决这一件小事，并把它做到干净、顺手、永久免费。**

<p align="center">
  <img src="assets/workflow.png" width="100%" alt="SubScreen 3-Step Workflow" />
</p>

---

## 界面预览

<p align="center">
  <img src="assets/ui-showcase.png" width="100%" alt="SubScreen UI Showcase" />
</p>

> *注：上图为界面结构与交互标注示意图。启用「屏幕录制」权限后，小地图内可直接叠加副屏实时画面缩略图。*

---

## 核心特性

| 特性 | 说明 |
| --- | --- |
| **真实比例双屏小地图** | 自动读取 macOS 显示器排列与分辨率，按真实位置比例呈现主屏与副屏 |
| **所见即所得跨屏拖拽** | 直接在小地图里按住窗口卡片从副屏拖进 MacBook 区域，松手即通过 AX API 移动真实窗口 |
| **窗口一键互换** | 顶部「互换」按钮一键交换两块屏幕上的全部窗口（3 屏+ 弹出选择），并按相对比例适配目标屏幕位置与尺寸 |
| **指定目标屏幕移动** | 支持按屏幕筛选（`全部` / `MacBook` / `HDMI`），每行可直接移往指定屏幕，也可整屏「全移至 XX」 |
| **屏幕黑屏省电控制** | 点击月亮图标点选任意接入的屏幕黑屏——**内置 MacBook 屏幕通过 `DisplayServices` 将背光真正归零**（显著省电）并叠加纯黑遮罩；外接屏覆盖纯黑遮罩。支持 `⌃⌥B` / 双击黑屏 / 拔线自动恢复 / 退出自动恢复，且禁止黑掉最后一块亮屏 |
| **最小化 & 迷你胶囊** | 支持原生黄色按钮最小化到程序坞，也支持点击折叠按钮收缩为 `214×38` 半透明迷你胶囊（含快捷互换与黑屏恢复按钮） |
| **每屏右上角启动角标** | 主屏与副屏右上角各常驻一颗极小半透明角标（悬停显现，不抢焦点、不遮挡内容），点击直接在该屏弹出主面板 |
| **可选实时画面预览** | 基于 `ScreenCaptureKit`，**默认关闭、按需点击眼睛图标才请求权限**；不录音频、不联网，折叠或隐藏后自动停采 |
| **全局快捷键** | `⌃⌥M`（Control + Option + M）随时呼出 / 隐藏，隐藏时停止轮询（CPU 接近 0） |
| **超轻量零依赖** | 纯 Swift + AppKit / SwiftUI / Carbon / ScreenCaptureKit，无 Electron、无账号、无遥测、无联网 |

---

## 快速开始

### 方式一：下载安装包（推荐）

1. 前往 [**Releases**](https://github.com/AmazingJie666/SubScreen/releases/latest) 下载 `SubScreen-1.2.0-arm64.dmg`；
2. 打开 DMG，将 `SubScreen.app` 拖入 `/Applications`（应用程序）文件夹；
3. 首次启动由于为本地开源自签名包，若系统提示「无法验证开发者」，请执行以下任一操作：
   - **系统设置 → 隐私与安全性 → 底部点「仍要打开」**；或在终端运行：
     ```bash
     xattr -dr com.apple.quarantine /Applications/SubScreen.app
     ```
4. 启动后可在屏幕右上角菜单栏看到双屏图标，也可按 **`⌃⌥M`** 呼出浮窗。

### 方式二：从源码一键编译（无需 Xcode）

只需要 macOS Command Line Tools（`swiftc`）：

```bash
git clone https://github.com/AmazingJie666/SubScreen.git
cd SubScreen
./build.sh --setup-local-cert   # 可选（推荐）：一次性创建本地固定签名证书，后续重编不掉权限
./build.sh                      # 生成 build/SubScreen.app（自动复用固定证书）
./build.sh --dmg                # 同时打包 dist/SubScreen-1.2.0-arm64.dmg 与 SHA256
cp -R build/SubScreen.app /Applications/
open /Applications/SubScreen.app
```

> **提示**：执行 `--setup-local-cert` 后，打开「钥匙串访问」→ 双击 `SubScreen Local Dev` → 展开「信任」→ 将「代码签名」设为 **始终信任**。此后每次改代码重编覆盖安装，macOS 都能识别为同一个 App，无需反复重新授权。

---

## 首次使用权限说明（含 macOS 27 说明）

macOS 的 TCC 安全机制要求由用户手动授权（**授权一次后长期有效**）：

| 权限 | 是否必选 | 用途 |
| --- | :---: | --- |
| **辅助功能 / 覆盖系统与 App 防护** | **必选** | 跨屏移动、适配尺寸与前置聚焦副屏窗口 |
| **屏幕录制（默认关闭）** | 可选 | **仅在你主动点击眼睛图标后**才会申请，用于叠加副屏画面缩略图；**不会录制音频** |

### 关于 macOS 27 的红色安全警告
在 **macOS 27+** 中，Apple 将传统「辅助功能」拆分为两项，所有窗口管理工具（Rectangle、AltTab、BetterDisplay、SubScreen 等）都会触发 **「允许覆盖系统与 App 防护（System & App Protection Override）」** 的红色警告：
- 警告中提到的“消息、邮件、照片、浏览记录”是 macOS 对该权限**理论最大能力**的统一免责声明，**不代表 SubScreen 读取了这些数据**；
- SubScreen **纯本地运行、无联网、无遥测、无录音/麦克风权限**，全部源码仅 ~600 行 Swift 公开可查；
- 如果你只想让它移动某几个固定软件，也可以在授权页面中选择 **「选择 App」** 来缩小授权范围。

> **为什么以前重编会掉权限？**：默认的临时签名（`codesign --sign -`）每次编译哈希都不同。使用上方的 `./build.sh --setup-local-cert` 固定本地签名证书（或使用 Apple Developer ID 签名）后，升级覆盖就不会再丢权限。

---

## 快捷键与操作一览

| 操作 | 作用 |
| --- | --- |
| `⌃⌥M`（Control + Option + M） | 全局呼出 / 隐藏副屏小窗 |
| `⌃⌥B`（Control + Option + B） | 一键黑屏内置 MacBook 主屏 / 恢复所有已黑屏的屏幕 |
| 点击右上角月亮图标 | 选择任意接入的屏幕进行黑屏 / 恢复亮屏 |
| 点击顶部「互换」按钮 | 一键互换两块屏幕上的全部窗口（保留相对位置比例） |
| 点击菜单栏双屏图标 | 显示 / 隐藏浮窗（右键可快捷互换、黑屏/恢复屏幕） |
| 拖动小地图中的窗口卡片 | 跨屏移动真实窗口并自动适配目标屏幕尺寸 |
| 单击小地图卡片 / 列表标题 | 聚焦并置前该窗口 |
| 点列表行「→ 目标屏」/「全移至 XX」 | 精准将单个或整屏窗口送到指定屏幕 |
| 双击黑屏遮罩区域 | 立即唤醒恢复该屏幕亮屏与原亮度 |
| 点黄色最小化按钮 | 最小化到程序坞 |
| 点右上角折叠图标 | 折叠为迷你胶囊（支持一键互换、唤醒黑屏 / 双击展开） |
| 点图钉图标 | 切换是否置顶悬浮 |
| 点眼睛图标 | 开启 / 关闭实时画面预览 |

---

## 系统要求与常见问题

- **系统要求**：macOS 14.0 Sonoma 或更高版本，Apple Silicon（M1/M2/M3/M4 系列）。
- **Intel Mac 能用吗？**：源码无任何 arm64 专属指令，将 `build.sh` 中 `-target arm64-apple-macosx14.0` 改为 `x86_64-apple-macosx14.0` 即可自行编译。
- **窗口在全屏 Space 里拉不回来怎么办？**：程序会先尝试关闭 `AXFullScreen` 属性并重试移动；若目标窗口属于受保护的系统弹窗，macOS 可能禁止跨屏移动。
- **如何完全卸载？**：退出应用后直接删除 `/Applications/SubScreen.app` 即可，不会向系统写入后台守护进程或配置文件。

---

## 项目结构

```text
SubScreen/
├── Sources/
│   ├── App.swift            # 菜单栏入口、浮窗/胶囊切换、全局快捷键 (⌃⌥M / ⌃⌥B)
│   ├── BlackoutManager.swift # 屏幕黑屏控制（背光归零 + 纯黑遮罩 + 拔线/退出安全恢复）
│   ├── EdgeLauncherManager.swift # 每屏右上角不遮挡启动角标（悬停显影、点击即在该屏弹出）
│   ├── Models.swift         # 屏幕/窗口模型与 AppKit ↔ CG/AX 坐标换算
│   ├── WindowService.swift  # 窗口枚举、AX 跨屏移动、两屏互换、ScreenCaptureKit 缩略图
│   └── MinimapView.swift    # SwiftUI 双屏小地图、黑屏面板、筛选列表、胶囊视图
├── Resources/
│   └── AppIcon.icns         # macOS 多分辨率高清应用图标
├── assets/                  # 产品页视觉资产
├── Info.plist
├── build.sh                 # 一键编译、签名与 DMG 打包脚本
└── LICENSE                  # MIT License
```

---

## 开源协议

基于 [MIT License](LICENSE) 开源，欢迎 Fork、Issue 和 PR。
