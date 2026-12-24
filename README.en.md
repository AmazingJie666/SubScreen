<div align="center">

<img src="assets/icon.png" width="112" height="112" alt="SubScreen App Icon" />

# SubScreen

**A tiny, native macOS cross-screen window workspace for dual-machine & multi-monitor setups.**

Built in pure Swift (`~1.6 MB` app bundle with Retina icon, `~1.0 MB` DMG) with zero paywalls, zero networking, and zero background daemons.  
When you switch an external monitor input to Windows or a console, SubScreen gives you a clean floating minimap on your MacBook to **see, drag, and swap stray windows**, **black out your built-in display to zero backlight**, keep a **single-finger draggable launcher chip** tucked anywhere on each screen, and **authorize once without losing permissions on updates**.

[中文文档](README.md) · [Latest Release](https://github.com/AmazingJie666/SubScreen/releases/latest) · [Quick Start](#-quick-start) · [Co-Creation](#-co-creation--credits)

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

## Why SubScreen?

When a monitor is shared between a **Mac and a Windows PC (or game console)**, switching inputs rarely drops the HDMI/DP handshake. macOS keeps the external desktop alive—trapping browsers, IDEs, and Electron apps out of sight. Existing tools are often heavy tiling managers, view-only PiP windows, or ad-hoc binaries that lose Accessibility permissions on every rebuild.

**SubScreen solves one problem cleanly, reliably, and for free.**

<p align="center">
  <img src="assets/workflow.png" width="100%" alt="SubScreen 3-Step Workflow" />
</p>

## Interface Overview

<p align="center">
  <img src="assets/ui-showcase.png" width="100%" alt="SubScreen v1.3.0 UI Showcase" />
</p>

## Features

- **Proportional Dual-Screen Minimap**: Mirrors exact macOS display layout, negative coordinates, and resolution ratios.
- **Rock-Solid Electron & Fullscreen Migration**: Temporarily toggles `AXEnhancedUserInterface` (with `AXManualAccessibility` fallback) so `Antigravity`, `Chrome`, `VS Code`, and `Cursor` move reliably across mixed-DPI displays. Exits fullscreen automatically, uses shrink → move → resize → re-position → safe-center bounce retry, and verifies actual coordinates (no silent fake-success toasts).
- **One-Click Swap & Targeted Move**: Swap all windows between two displays while preserving relative layouts (`互换`), filter by display, or move single/all windows to a specific target screen.
- **Draggable Per-Screen Launcher Chip**: A tiny translucent pill on every lit display. **Click** to toggle the panel on that screen; **press and drag (1:1 pointer-locked)** to move it out of the way—position persists per screen and the main panel smartly flips around it. Right-click to reset or hide.
- **Hardware Backlight-Zero Blackout (`⌃⌥B`)**: Dims the built-in MacBook backlight to `0.0` via `DisplayServices` with a pitch-black overlay. Guards against blacking out the last lit display and restores automatically on unplug, double-click, quit, or `SIGTERM`/`SIGINT`.
- **Authorize Once, Keep Permissions Across Updates**: Ships with `install.sh` and `build.sh --setup-local-cert`, creating a persistent local code-signing cert with a designated requirement bound to `Bundle ID + leaf cert hash` (not `cdhash`), so macOS keeps Accessibility permissions across upgrades.
- **Optional Live Thumbnails (Off by Default)**: Uses `ScreenCaptureKit` only after clicking the eye icon—excludes SubScreen's own windows (no recursion), captures no audio, pauses when hidden or collapsed.
- **Zero Bloat**: Pure Swift/AppKit/SwiftUI. No Electron, no accounts, no telemetry, no daemon.

## Quick Start

### Option 1: One-Line Install / Upgrade (Recommended — Authorize Once)
Automatically downloads the latest DMG, sets up a trusted local cert (`SubScreen Local Dev`), re-signs, installs to `/Applications`, and preserves Accessibility permissions across future upgrades:
```bash
curl -fsSL https://raw.githubusercontent.com/AmazingJie666/SubScreen/main/install.sh | bash
```

### Option 2: Download DMG Manually
1. Download `SubScreen-1.3.0-arm64.dmg` from [Releases](https://github.com/AmazingJie666/SubScreen/releases/latest).
2. Drag `SubScreen.app` into `/Applications`.
3. Remove quarantine if macOS warns on first launch:
   ```bash
   xattr -dr com.apple.quarantine /Applications/SubScreen.app
   ```

### Option 3: Build from Source (No Xcode Required)
```bash
git clone https://github.com/AmazingJie666/SubScreen.git
cd SubScreen
./build.sh --setup-local-cert   # Once: create & trust persistent local cert
./build.sh --install            # Compile, sign, install & launch
./build.sh --dmg                # Package dist/SubScreen-1.3.0-arm64.dmg + SHA256
```

## Changelog

- **v1.3.0**: Fixed Electron/Chromium (`Antigravity`, `Chrome`, etc.) & fullscreen cross-display migration with real coordinate verification and diagnostic logging (`~/.local/state/subscreen.log`); added `install.sh` and persistent cert designated requirements so upgrades keep permissions; added 1:1 single-finger draggable per-screen launcher chips with per-screen persistence; added `SIGTERM`/`SIGINT` blackout recovery, self-exclusion for ScreenCaptureKit previews, and stale filter cleanup.
- **v1.2.0**: Fixed restore crash & titlebar overlap; added per-screen edge launcher chips.
- **v1.1.0**: Added screen blackout (hardware backlight zero, `⌃⌥B`) and one-click screen swap.
- **v1.0.1**: Calm macOS 27 onboarding, opt-in preview, and local cert helper.
- **v1.0.0**: Initial release with proportional minimap, drag-and-drop move, and mini-pill collapse.

## Permissions (Including macOS 27)

- **Accessibility / System & App Protection Override (Required)**: Moves, resizes, and focuses windows across displays. On macOS 27+, Apple shows a generic disclaimer listing Messages/Mail/Photos for all window managers; SubScreen is local-only, records **no audio**, makes **no network requests**, and is fully open source.
- **Screen Recording (Optional, Off by Default)**: Only requested if you click the eye icon for live minimap thumbnails. No audio is captured.

## Co-Creation & Credits

Co-created by **Ajie ([AmazingJie666](https://github.com/AmazingJie666))** (product direction, real-world testing, UX polish) and **Antigravity (Google DeepMind)** (AI engineering collaborator: core architecture, Electron/AX migration debugging, persistent signing workflow, and release assets).

## License

[MIT](LICENSE)
