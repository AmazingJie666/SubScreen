<div align="center">

<img src="assets/icon.png" width="112" height="112" alt="SubScreen App Icon" />

# SubScreen

**Drag stray windows from your external display straight back to your MacBook.**

A tiny (~1.1 MB with Retina icon), native Swift macOS menu bar utility with zero paywalls.  
When you switch your external monitor input to Windows or a console, SubScreen gives you a clean floating minimap on your MacBook to see, drag, or pull windows back—and collapses into a tiny mini-pill so it never blocks your view.

[中文文档](README.md) · [Latest Release](https://github.com/AmazingJie666/SubScreen/releases/latest) · [Quick Start](#-quick-start)

<p>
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

## Features

- **Proportional Dual-Screen Minimap**: Mirrors your exact macOS display layout and resolution ratios.
- **Direct Drag & Drop**: Drag any window card from your external display directly into your MacBook screen via macOS Accessibility API (`AXUIElement`).
- **One-Click Screen Swap & Target Picker**: Swap all windows between two displays while preserving relative layouts (`互换`), filter the list per screen, and move individual or entire-screen windows to any specific target display.
- **Screen Blackout & Power Saving (`⌃⌥B`)**: Pick any connected display to black out—dims built-in MacBook backlight to `0.0` via `DisplayServices` (real power saving on Mini-LED/XDR) plus a pitch-black overlay. Safety guardrails prevent blacking out the last lit screen and auto-restore on unplug, quit, double-click, or `⌃⌥B`.
- **Minimize & Mini-Pill Collapse**: Native yellow minimize button plus a one-click collapse toggle into a draggable mini-pill (`⌃⌥M` to toggle anytime).
- **Per-Screen Edge Launchers**: A tiny, translucent, non-activating pill stays tucked neatly in the top-right corner of every lit display (MacBook and external monitors)—hover to brighten, click to open the panel right on that screen.
- **Optional Live Thumbnails (Off by Default)**: Uses `ScreenCaptureKit` only after you click the eye icon—zero surprise Screen Recording prompts, no audio capture, pauses when hidden or collapsed.
- **Zero Bloat**: Pure Swift/AppKit/SwiftUI. No Electron, no accounts, no telemetry, no background daemon.

<p align="center">
  <img src="assets/ui-showcase.png" width="100%" alt="SubScreen UI Showcase" />
</p>

## Quick Start

### Option 1: Download DMG
1. Download `SubScreen-1.2.0-arm64.dmg` from [Releases](https://github.com/AmazingJie666/SubScreen/releases/latest).
2. Drag `SubScreen.app` into `/Applications`.
3. Because the app is ad-hoc signed, remove quarantine if macOS warns on first launch:
   ```bash
   xattr -dr com.apple.quarantine /Applications/SubScreen.app
   ```

### Option 2: Build from Source (No Xcode Required)
Requires macOS Command Line Tools (`swiftc`):
```bash
git clone https://github.com/AmazingJie666/SubScreen.git
cd SubScreen
./build.sh --setup-local-cert   # Optional (free): keep permissions across rebuilds
./build.sh --dmg
cp -R build/SubScreen.app /Applications/
open /Applications/SubScreen.app
```

## Permissions (Including macOS 27)

- **Accessibility / System & App Protection Override (Required)**: Moves, resizes, and focuses windows across displays. On **macOS 27+**, Apple shows a broad red disclaimer listing Messages/Mail/Photos for any app requesting window control; SubScreen is local-only, records **no audio**, makes **no network requests**, and is fully open source.
- **Screen Recording (Optional, Off by Default)**: Only requested if you click the eye icon for live minimap thumbnails. No audio is captured.
- **Keeping permissions across rebuilds (free)**: Run `./build.sh --setup-local-cert` once and mark `SubScreen Local Dev` as **Always Trust** for Code Signing in Keychain Access. Subsequent rebuilds keep the same signing identity so macOS doesn't reset permissions.

## License

[MIT](LICENSE)
