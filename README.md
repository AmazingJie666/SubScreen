<div align="center">

<img src="assets/icon.png" width="112" height="112" alt="SubScreen App Icon" />

# SubScreen · 副屏小窗

**专为双机党与多屏用户打造的超轻量跨屏窗口工作台。**

原生 Swift 构建（App 约 `1.6 MB` 含高清图标，DMG 约 `1.0 MB`），零付费墙、零联网、零后台常驻负担。  
当外接显示器切走信号给 Windows / 主机时，直接在主屏小地图里**看见、拖回、互换**隐藏在副屏的窗口；还能**一键黑屏内置屏幕省电**、把**可单指 1:1 拖动的启动角标**停在屏幕任意角落，并支持**一次授权、后续升级免重授**。

[English](README.en.md) · [下载最新版 Release](https://github.com/AmazingJie666/SubScreen/releases/latest) · [快速开始](#-快速开始) · [共创与致谢](#-共创与致谢) · [反馈问题](https://github.com/AmazingJie666/SubScreen/issues)

<p>
  <img src="https://img.shields.io/badge/version-v1.3.0-0A84FF?style=flat-square" alt="Version v1.3.0" />
  <img src="https://img.shields.io/badge/macOS-14%2B-111318?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple_Silicon-arm64-0A84FF?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-Native-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift Native" />
  <img src="https://img.shields.io/badge/License-MIT-6E7681?style=flat-square" alt="MIT License" />
</p>

</div>

---

<p align="center">
  <img src="assets/hero.jpg" width="100%" alt="SubScreen Hero Banner" />
</p>

## 为什么做 SubScreen？

一台外接显示器同时连着 **Mac + Windows（或游戏主机）** 时，切走信号源后绝大多数显示器**不会断开 HDMI / DP 握手**。macOS 仍认为副屏在线，于是：
- 新打开的浏览器、文档、IDE 窗口默认落在看不见的副屏盲区；
- 只能盲拖鼠标去「捞」窗口，或反复进系统设置开关镜像；
- 很多 Electron / Chromium 应用（Antigravity、Chrome、VS Code 等）在跨缩放比/负坐标屏幕间移动时容易被弹回；
- 现有工具要么偏重（整套平铺窗口管理器），要么画中画**只能看不能拖**，要么每次更新开源版都要**重新授权**。

**SubScreen 只专注于把“多屏窗口调度 + 副屏盲操救窗 + 单屏黑屏省电”这一件事做到极简、顺手、稳定、永久免费。**

<p align="center">
  <img src="assets/workflow.png" width="100%" alt="SubScreen 3-Step Workflow" />
</p>

---

## 界面与能力一览

<p align="center">
  <img src="assets/ui-showcase.png" width="100%" alt="SubScreen v1.3.0 UI Showcase" />
</p>

> *注：上图为 SubScreen v1.3.0 结构与交互标注图。点击顶部眼睛图标启用可选的「屏幕录制」权限后，小地图内可直接叠加副屏实时画面缩略图（自动排除 SubScreen 自身窗口，不套娃）。*

---

## 核心特性

| 特性 | 说明 |
| --- | --- |
| **真实比例双屏小地图** | 自动读取 macOS 显示器排列、负坐标与分辨率比例，实时映射主屏与副屏窗口分布 |
| **Electron / 全屏稳妥迁移** | 针对 `Antigravity`、`Chrome`、`VS Code`、`Cursor` 等自动临时关闭 `AXEnhancedUserInterface` 并支持 `AXManualAccessibility` 兜底；遇到全屏窗口自动退出后重试；执行「缩容 → 移位 → 缩放 → 二次校准 → 安全居中弹射重试」并真实回读校验坐标，杜绝“假成功” |
| **所见即所得跨屏拖拽** | 直接在小地图里把窗口卡片拖到目标屏幕，松手即按目标屏比例适配位置与尺寸 |
| **一键互换 & 定向搬运** | 顶部「互换」按钮一键交换两屏全部窗口（3 屏+ 弹出选择）；支持按屏幕筛选、`→ 目标屏` 单窗口迁移与「全移至 XX」整屏搬运 |
| **可拖动悬浮启动角标** | 每块亮屏常驻一颗极小半透明角标，**单指按住即可 1:1 跟手拖动挪位**（不遮挡按钮与操作区），按屏幕自动记忆位置；主面板会围绕角标位置智能翻转弹出，右键可一键重置或隐藏 |
| **硬件背光归零黑屏** | 点击月亮图标或按 **`⌃⌥B`** 选择屏幕黑屏省电——**内置 MacBook 屏幕通过 `DisplayServices` 将背光真正归零**并叠加纯黑遮罩；外接屏覆盖纯黑遮罩。支持双击黑屏、拔线、正常退出及 `SIGTERM`/`SIGINT` 异常退出自动恢复，且禁止黑掉最后一块亮屏 |
| **一次授权 · 升级免重授** | 提供 [install.sh](install.sh) 与 `build.sh --setup-local-cert`，在本机创建并信任持久化签名证书，绑定 `Bundle ID + 证书指纹`（不含易变的二进制 `cdhash`），更新升级后 macOS 不会重置辅助功能权限 |
| **最小化 & 迷你胶囊** | 支持原生黄色最小化按钮，也可折叠为 `214×38` 半透明迷你胶囊（黑屏时自动展开快捷唤醒按钮） |
| **可选实时画面预览** | 基于 `ScreenCaptureKit`，**默认关闭、按需点击眼睛图标才请求权限**；不录音频、不联网、排除自身窗口、隐藏/折叠后自动停采 |
| **超轻量零依赖** | 纯 Swift + AppKit / SwiftUI / Carbon / ScreenCaptureKit，无 Electron、无账号、无遥测、无后台守护进程 |

---

## 快速开始

### 方式一：一键安装 / 升级（推荐，授权一次长期有效）

无需 \$99/年 Apple Developer ID，脚本会自动从 GitHub Latest Release 下载 DMG、在你本机生成并信任持久化证书 `SubScreen Local Dev` 并完成签名安装。**首次使用只需授权一次，以后升级再运行同一条命令即可免重新授权：**

```bash
curl -fsSL https://raw.githubusercontent.com/AmazingJie666/SubScreen/main/install.sh | bash
```

> *提示：也可以先下载仓库里的 `install.sh` 审阅后再运行 `bash install.sh`，或传入本地 `.dmg` / `.app` 路径：`bash install.sh ./SubScreen-1.3.0-arm64.dmg`。*

### 方式二：手动下载 DMG 安装

1. 前往 [**Releases**](https://github.com/AmazingJie666/SubScreen/releases/latest) 下载 `SubScreen-1.3.0-arm64.dmg`；
2. 打开 DMG，将 `SubScreen.app` 拖入 `/Applications`（应用程序）文件夹；
3. 若首次启动提示「无法验证开发者」，在终端执行：
   ```bash
   xattr -dr com.apple.quarantine /Applications/SubScreen.app
   ```
   或在 **系统设置 → 隐私与安全性** 底部点「仍要打开」。
4. 启动后可在右上角菜单栏看到双屏图标，也可按 **`⌃⌥M`** 或点击每屏悬浮角标呼出浮窗。

### 方式三：从源码一键编译（无需 Xcode）

只需要 macOS Command Line Tools（`swiftc`）：

```bash
git clone https://github.com/AmazingJie666/SubScreen.git
cd SubScreen
./build.sh --setup-local-cert   # 一次性创建并信任本地固定签名证书（推荐）
./build.sh --install            # 编译、签名、安装到 /Applications 并自动启动
./build.sh --dmg                # 打包 dist/SubScreen-1.3.0-arm64.dmg 与 SHA256
```

---

## 首次使用权限说明（含 macOS 27）

| 权限 | 是否必选 | 用途 |
| --- | :---: | --- |
| **辅助功能 / 覆盖系统与 App 防护** | **必选** | 跨屏移动、适配尺寸与前置聚焦窗口 |
| **屏幕录制（默认关闭）** | 可选 | **仅在你主动点击眼睛图标后**才申请，用于小地图画面缩略图；**不会录制音频** |

### 关于 macOS 27 的红色安全警告
在 **macOS 27+** 中，所有跨屏窗口管理工具（Rectangle、AltTab、BetterDisplay、SubScreen 等）都会触发 **「允许覆盖系统与 App 防护」** 的系统统一免责声明：
- 文案中的“消息、邮件、照片、浏览记录”是系统对该权限**理论最大能力**的描述，不代表 SubScreen 读取了这些数据；
- SubScreen **纯本地运行、无联网、无遥测、无录音权限**，全部源码公开可查；
- 如果你只授予部分 App 控制权导致某些软件（如 Antigravity）无法移动，请在授权设置中确认已覆盖「所有 App」。

---

## 快捷键与操作一览

| 操作 | 作用 |
| --- | --- |
| `⌃⌥M`（Control + Option + M） | 全局呼出 / 隐藏副屏小窗 |
| `⌃⌥B`（Control + Option + B） | 一键黑屏内置 MacBook 主屏 / 恢复所有已黑屏的屏幕 |
| 轻点屏幕悬浮角标 | 在当前屏幕呼出 / 收起副屏小窗 |
| 单指按住拖动悬浮角标 | 1:1 跟手挪动角标位置并每屏自动记忆（右键可一键重置 / 隐藏） |
| 点击右上角月亮图标 | 选择任意接入的屏幕黑屏 / 恢复亮屏 |
| 点击顶部「互换」按钮 | 一键互换两块屏幕上的全部窗口（保留相对位置比例） |
| 拖动小地图中的窗口卡片 | 跨屏移动真实窗口并自动适配目标屏幕尺寸 |
| 单击小地图卡片 / 列表标题 | 聚焦并置前该窗口 |
| 点列表行「→ 目标屏」/「全移至 XX」 | 精准将单个或整屏窗口送到指定屏幕 |
| 双击黑屏遮罩区域 | 立即唤醒恢复该屏幕亮屏与原亮度 |
| 点击折叠图标 | 折叠为迷你胶囊（支持一键互换、唤醒黑屏 / 双击展开） |
| 点击图钉 / 眼睛图标 | 切换置顶悬浮 / 开关实时画面预览 |

---

## 版本演进

| 版本 | 重点更新 |
| --- | --- |
| **v1.3.0** | 根治 Antigravity / Chrome 等 Electron 与全屏窗口跨屏迁移失败；新增真实坐标校验与诊断日志；新增 `install.sh` 与持久化证书签名（一次授权免重授）；悬浮启动角标支持**单指 1:1 拖动挪位**与每屏记忆；新增 `SIGTERM`/`SIGINT` 黑屏恢复兜底；修复拔屏空筛选、截屏套娃与深色按钮对比度 |
| **v1.2.0** | 修复恢复亮屏闪退与标题栏重叠；新增每屏右上角启动角标 |
| **v1.1.0** | 新增屏幕黑屏省电控制（内置屏硬件背光归零，`⌃⌥B`）与一键窗口互换 |
| **v1.0.1** | 新增 macOS 27 温和权限引导、可选实时预览与本地签名脚本 |
| **v1.0.0** | 首次发布：双屏比例小地图、拖拽救窗与迷你胶囊折叠 |

---

## 项目结构

```text
SubScreen/
├── Sources/
│   ├── App.swift                 # 菜单栏入口、浮窗/胶囊切换、信号安全兜底、全局快捷键
│   ├── BlackoutManager.swift     # 屏幕黑屏控制（背光归零 + 纯黑遮罩 + 拔线/退出恢复）
│   ├── EdgeLauncherManager.swift # 可单指 1:1 拖动的每屏悬浮启动角标（自动记忆位置）
│   ├── Models.swift              # 屏幕/窗口模型与 AppKit ↔ CG/AX 坐标换算
│   ├── WindowService.swift       # AX 跨屏迁移（含 Electron/全屏兼容与校验）、互换、截屏预览
│   └── MinimapView.swift         # SwiftUI 双屏小地图、黑屏面板、筛选列表、胶囊视图
├── Resources/
│   └── AppIcon.icns              # macOS 多分辨率应用图标
├── assets/                       # 产品页视觉资产
├── Info.plist
├── build.sh                      # 一键编译、持久化签名、安装与 DMG 打包
├── install.sh                    # 面向用户的一键安装 / 升级脚本（免重复授权）
└── LICENSE                       # MIT License
```

---

## 常见问题

- **系统要求**：macOS 14.0 Sonoma 或更高版本，Apple Silicon（M1/M2/M3/M4 系列）。
- **Intel Mac 能用吗？**：源码无 arm64 专属指令，将 `build.sh` 中 `-target arm64-apple-macosx14.0` 改为 `x86_64-apple-macosx14.0` 即可自行编译。
- **个别窗口仍移不过去怎么办？**：请查看底部提示，或查看诊断日志 `~/.local/state/subscreen.log` 并附带日志提交 [Issue](https://github.com/AmazingJie666/SubScreen/issues)。
- **如何完全卸载？**：退出应用后删除 `/Applications/SubScreen.app` 即可，不会向系统写入任何后台守护进程。

---

## 共创与致谢

本项目由 **阿杰（[AmazingJie666](https://github.com/AmazingJie666)）** 发起并主导产品定义、真机验证与体验打磨，与 **Antigravity（Google DeepMind）** 协作共创完成核心架构实现、疑难 Bug 排查、持久化签名方案设计与项目资产更新。

---

## 开源协议

基于 [MIT License](LICENSE) 开源，欢迎 Fork、Issue 和 PR。
