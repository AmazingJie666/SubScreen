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
| **一键拉回 / 全部拉回** | 副屏任务列表支持单个「拉回主屏」与顶部「全部拉回」，自动错位铺开、适配主屏尺寸并前置聚焦 |
| **最小化 & 迷你胶囊** | 支持原生黄色按钮最小化到程序坞，也支持点击折叠按钮收缩为 `196×38` 半透明迷你胶囊（可拖动到屏幕角落不遮挡视野，双击/点展开恢复） |
| **可选实时画面预览** | 基于 `ScreenCaptureKit`，开启「屏幕录制」权限后每 1.5 秒轻量刷新缩略图；折叠或隐藏后自动停采，节省资源 |
| **全局快捷键** | `⌃⌥M`（Control + Option + M）随时呼出 / 隐藏，隐藏时停止轮询（CPU 接近 0） |
| **超轻量零依赖** | 纯 Swift + AppKit / SwiftUI / Carbon / ScreenCaptureKit，无 Electron、无账号、无遥测、无联网 |

---

## 快速开始

### 方式一：下载安装包（推荐）

1. 前往 [**Releases**](https://github.com/AmazingJie666/SubScreen/releases/latest) 下载 `SubScreen-1.0.0-arm64.dmg`；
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
./build.sh            # 生成 build/SubScreen.app
./build.sh --dmg      # 同时打包 dist/SubScreen-1.0.0-arm64.dmg 与 SHA256
cp -R build/SubScreen.app /Applications/
open /Applications/SubScreen.app
```

---

## 首次使用权限说明

macOS 的 TCC 安全机制要求由用户手动授权：

| 权限 | 是否必选 | 用途 |
| --- | :---: | --- |
| **辅助功能 (Accessibility)** | **必选** | 读取窗口精确句柄，将副屏窗口移动 / 拉回主屏并前置聚焦 |
| **屏幕录制 (Screen Recording)** | 可选 | 仅用于在小地图背景叠加副屏实时画面缩略图；不开启也能正常按图标 + 标题拖拽窗口 |

> **如何开启**：启动后点击浮窗顶部橙色提示条的「去授权」，在 **系统设置 → 隐私与安全性 → 辅助功能** 中打开「副屏小窗」开关即可。若列表里未出现，可直接将 `/Applications/SubScreen.app` 拖入列表。  
> **提示**：每次重新编译覆盖安装新版本后，macOS 可能会重置辅助功能授权，只需关闭再重新打开一次开关。

---

## 快捷键与操作一览

| 操作 | 作用 |
| --- | --- |
| `⌃⌥M`（Control + Option + M） | 全局呼出 / 隐藏副屏小窗 |
| 点击菜单栏双屏图标 | 显示 / 隐藏浮窗（右键打开快捷菜单） |
| 拖动小地图中的窗口卡片 | 跨屏移动真实窗口并自动适配目标屏幕尺寸 |
| 单击小地图卡片 / 列表标题 | 聚焦并置前该窗口 |
| 点「拉回主屏」 / 「全部拉回」 | 将副屏窗口居中 / 错位拉回 MacBook 主屏 |
| 点黄色最小化按钮 | 最小化到程序坞 |
| 点右上角折叠图标 | 折叠为 `196×38` 迷你胶囊（支持一键全部拉回 / 双击展开） |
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
│   ├── App.swift            # 菜单栏入口、浮窗/胶囊切换、全局快捷键 (⌃⌥M)
│   ├── Models.swift         # 屏幕/窗口模型与 AppKit ↔ CG/AX 坐标换算
│   ├── WindowService.swift  # 窗口枚举、AX 跨屏移动、ScreenCaptureKit 缩略图
│   └── MinimapView.swift    # SwiftUI 双屏小地图、拖拽交互、胶囊视图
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
