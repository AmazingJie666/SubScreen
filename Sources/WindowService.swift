import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ScreenCaptureKit

// Private macOS API for exact CGWindowID <-> AXUIElement matching (widely used by Rectangle, AltTab, yabai).
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

enum WindowMoveResult {
    case moved
    case exitingFullscreen
    case failed(String)

    var isSuccess: Bool {
        switch self {
        case .moved, .exitingFullscreen: return true
        case .failed: return false
        }
    }
}

@MainActor
final class WindowStore: ObservableObject {
    @Published var screens: [ScreenInfo] = []
    @Published var windows: [WindowInfo] = []
    @Published var snapshots: [CGDirectDisplayID: NSImage] = [:]
    @Published var hasAccessibility: Bool = false
    @Published var hasScreenRecording: Bool = false
    @Published var previewEnabled: Bool = false
    @Published var dismissedPermissionCard: Bool = false
    @Published var selectedScreenFilter: CGDirectDisplayID? = nil
    @Published var showBlackoutPopover: Bool = false
    @Published var showSwapMenu: Bool = false
    @Published var showEdgeLaunchers: Bool = true {
        didSet { onEdgeLaunchersChanged?(showEdgeLaunchers) }
    }

    var isMacOS27OrLater: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
    }
    @Published var isPinned: Bool = true {
        didSet { onPinChanged?(isPinned) }
    }
    @Published var isCollapsed: Bool = false {
        didSet { onCollapseChanged?(isCollapsed) }
    }
    @Published var lastActionMessage: String?

    // Drag interaction state (kept on ObservableObject to avoid SwiftUIMacros dependency in CLT)
    @Published var draggingWindowID: CGWindowID?
    @Published var dragTranslation: CGSize = .zero
    @Published var hoveredTargetScreenID: CGDirectDisplayID?

    var onPinChanged: ((Bool) -> Void)?
    var onCollapseChanged: ((Bool) -> Void)?
    var onEdgeLaunchersChanged: ((Bool) -> Void)?
    var onStateUpdated: (() -> Void)?

    private var refreshTimer: Timer?
    private var snapshotTimer: Timer?
    private var isCapturing = false
    private var iconCache: [pid_t: NSImage] = [:]
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private let logPath = NSString(string: "~/.local/state/subscreen.log").expandingTildeInPath

    private static let ignoredOwnerNames: Set<String> = [
        "Window Server",
        "Dock",
        "Control Center",
        "Notification Center",
        "Wallpaper",
        "Spotlight",
        "WindowManager",
        "ScreenSaverEngine",
        "SystemUIServer",
        "UniversalControl"
    ]

    var primaryScreen: ScreenInfo? {
        screens.first(where: { $0.isBuiltIn }) ??
        screens.first(where: { $0.isPrimary }) ??
        screens.first
    }

    var externalScreens: [ScreenInfo] {
        guard let primary = primaryScreen else { return [] }
        return screens.filter { $0.id != primary.id }
    }

    var externalWindows: [WindowInfo] {
        windows.filter { $0.isOnExternal }
    }

    var displayedListWindows: [WindowInfo] {
        if let filterID = selectedScreenFilter {
            return windows.filter { $0.screenID == filterID }
        }
        return windows
    }

    func screen(for id: CGDirectDisplayID?) -> ScreenInfo? {
        guard let id else { return nil }
        return screens.first { $0.id == id }
    }

    func otherScreens(excluding id: CGDirectDisplayID?) -> [ScreenInfo] {
        screens.filter { $0.id != id }
    }

    func startMonitoring() {
        refreshPermissions()
        refresh()
        captureSnapshotsIfNeeded()

        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }

        snapshotTimer?.invalidate()
        snapshotTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.captureSnapshotsIfNeeded()
            }
        }
    }

    func stopMonitoring() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        snapshotTimer?.invalidate()
        snapshotTimer = nil
    }

    func refreshPermissions() {
        hasAccessibility = AXIsProcessTrusted()
        hasScreenRecording = CGPreflightScreenCaptureAccess()
    }

    func requestAccessibility() {
        dismissedPermissionCard = false
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshPermissions()
        }
    }

    func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshPermissions()
        }
    }

    func refresh() {
        hasAccessibility = AXIsProcessTrusted()
        hasScreenRecording = CGPreflightScreenCaptureAccess()

        let currentScreens = loadScreens()
        self.screens = currentScreens

        // Reset stale filter if an external monitor was disconnected
        if let filterID = selectedScreenFilter, !currentScreens.contains(where: { $0.id == filterID }) {
            selectedScreenFilter = nil
        }

        let primaryID = currentScreens.first(where: { $0.isBuiltIn })?.id
            ?? currentScreens.first(where: { $0.isPrimary })?.id

        let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        var seenPIDs = Set<pid_t>()
        var parsed: [WindowInfo] = []
        var z = 0

        for entry in rawList {
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pidNum = entry[kCGWindowOwnerPID as String] as? NSNumber else { continue }
            let pid = pid_t(pidNum.int32Value)
            if pid == ownPID { continue }

            if let onScreen = entry[kCGWindowIsOnscreen as String] as? Bool, !onScreen { continue }

            guard let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if bounds.width < 100 || bounds.height < 64 { continue }

            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            if alpha <= 0.05 { continue }

            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if Self.ignoredOwnerNames.contains(ownerName) { continue }

            let windowID = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            let title = (entry[kCGWindowName as String] as? String) ?? ""

            seenPIDs.insert(pid)
            let icon: NSImage?
            if let cached = iconCache[pid] {
                icon = cached
            } else if let app = NSRunningApplication(processIdentifier: pid), let img = app.icon {
                iconCache[pid] = img
                icon = img
            } else {
                icon = nil
            }

            let screen = ScreenGeometry.screen(containing: bounds, in: currentScreens)
            let isExternal = (screen != nil && primaryID != nil && screen!.id != primaryID!)

            parsed.append(WindowInfo(
                id: windowID,
                pid: pid,
                appName: ownerName,
                title: title,
                cgFrame: bounds,
                screenID: screen?.id,
                isOnExternal: isExternal,
                icon: icon,
                zIndex: z
            ))
            z += 1
        }

        // Prune dead PIDs
        for key in iconCache.keys where !seenPIDs.contains(key) {
            iconCache.removeValue(forKey: key)
        }

        if draggingWindowID == nil {
            self.windows = parsed
        }
        onStateUpdated?()
    }

    private func loadScreens() -> [ScreenInfo] {
        let mainID = CGMainDisplayID()
        return NSScreen.screens.compactMap { screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let displayID = CGDirectDisplayID(num.uint32Value)
            let builtIn = CGDisplayIsBuiltin(displayID) != 0
            let rawName = screen.localizedName
            let displayName: String
            let shortName: String
            if builtIn || rawName.localizedCaseInsensitiveContains("Built-in") {
                displayName = "MacBook 主屏"
                shortName = "MacBook"
            } else {
                let clean = rawName.isEmpty ? "外接显示器" : rawName
                displayName = clean
                shortName = clean.count > 10 ? String(clean.prefix(10)) : clean
            }
            return ScreenInfo(
                id: displayID,
                name: displayName,
                shortName: shortName,
                isBuiltIn: builtIn,
                isPrimary: displayID == mainID,
                cgFrame: ScreenGeometry.appKitToCG(screen.frame),
                cgVisibleFrame: ScreenGeometry.appKitToCG(screen.visibleFrame)
            )
        }
    }

    // MARK: - Window Actions (Accessibility)

    @discardableResult
    func moveWindow(
        _ window: WindowInfo,
        toScreen target: ScreenInfo,
        preserveRelative: Bool = true,
        cascadeIndex: Int = 0,
        focus: Bool = true,
        showResultToast: Bool = false
    ) -> WindowMoveResult {
        let vis = target.cgVisibleFrame
        let targetOrigin: CGPoint
        var preferredSize: CGSize?

        if preserveRelative, let source = screen(for: window.screenID) {
            let sVis = source.cgVisibleFrame
            let relX = (window.cgFrame.minX - sVis.minX) / max(1, sVis.width)
            let relY = (window.cgFrame.minY - sVis.minY) / max(1, sVis.height)
            let clampedRelX = min(max(relX, 0), 0.90)
            let clampedRelY = min(max(relY, 0), 0.90)

            let scaleW = vis.width / max(1, sVis.width)
            let scaleH = vis.height / max(1, sVis.height)
            let newW = min(max(240, window.cgFrame.width * scaleW), vis.width)
            let newH = min(max(180, window.cgFrame.height * scaleH), vis.height)
            preferredSize = CGSize(width: newW, height: newH)

            let rawX = vis.minX + clampedRelX * vis.width
            let rawY = vis.minY + clampedRelY * vis.height
            targetOrigin = CGPoint(
                x: min(max(rawX, vis.minX), max(vis.minX, vis.maxX - newW)),
                y: min(max(rawY, vis.minY), max(vis.minY, vis.maxY - newH))
            )
        } else {
            let targetW = min(window.cgFrame.width, vis.width)
            let targetH = min(window.cgFrame.height, vis.height)
            preferredSize = CGSize(width: targetW, height: targetH)
            let offset = CGFloat((cascadeIndex % 6) * 28)
            targetOrigin = CGPoint(
                x: vis.minX + max(0, (vis.width - targetW) / 2) + offset - 20,
                y: vis.minY + max(0, (vis.height - targetH) / 2) + offset - 20
            )
        }

        let res = moveWindow(
            window,
            toTopLeft: targetOrigin,
            clampToScreen: target,
            preferredSize: preferredSize,
            focus: focus,
            showErrorToast: showResultToast
        )

        if showResultToast {
            switch res {
            case .moved:
                showToast("已将「\(window.appName)」移到 \(target.shortName)")
            case .exitingFullscreen:
                showToast("正在退出「\(window.appName)」全屏并移到 \(target.shortName)…")
            case .failed(let reason):
                showToast(reason)
            }
        }
        return res
    }

    @discardableResult
    func moveWindow(
        _ window: WindowInfo,
        toTopLeft targetOrigin: CGPoint,
        clampToScreen targetScreen: ScreenInfo? = nil,
        preferredSize: CGSize? = nil,
        focus: Bool = false,
        showErrorToast: Bool = true
    ) -> WindowMoveResult {
        guard AXIsProcessTrusted() else {
            let msg = "需要先授予系统权限才能移动窗口"
            if showErrorToast { showToast(msg) }
            requestAccessibility()
            return .failed(msg)
        }

        let appElem = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElem, 1.0)

        let lookup = findAXWindow(for: window, appElem: appElem)
        guard let axWin = lookup.element else {
            let detail = lookup.errorCode.map { "AX=\($0)" } ?? "未找到匹配窗口"
            log("moveWindow FAILED lookup app=\(window.appName) pid=\(window.pid) wid=\(window.id) detail=\(detail)")
            let msg: String
            if lookup.errorCode == AXError.apiDisabled.rawValue || lookup.errorCode == AXError.cannotComplete.rawValue {
                msg = isMacOS27OrLater
                    ? "无法控制「\(window.appName)」(\(detail))，请检查隐私授权是否覆盖所有 App"
                    : "无法控制「\(window.appName)」(\(detail))，请确认辅助功能已启用"
            } else {
                msg = "无法定位「\(window.appName)」的窗口（\(detail)）"
            }
            if showErrorToast { showToast(msg) }
            return .failed(msg)
        }

        AXUIElementSetMessagingTimeout(axWin, 1.0)

        // Check native fullscreen: exit first, then retry move after transition completes
        if readBoolAttr(axWin, "AXFullScreen") == true {
            log("moveWindow exiting AXFullScreen for app=\(window.appName) wid=\(window.id)")
            AXUIElementSetAttributeValue(axWin, "AXFullScreen" as CFString, kCFBooleanFalse)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                guard let self else { return }
                let retryRes = self.applyFrameToAXWindow(
                    axWin: axWin,
                    appElem: appElem,
                    window: window,
                    targetOrigin: targetOrigin,
                    targetScreen: targetScreen,
                    preferredSize: preferredSize,
                    focus: focus
                )
                if case .failed(let reason) = retryRes, showErrorToast {
                    self.showToast(reason)
                }
                self.refresh()
            }
            return .exitingFullscreen
        }

        // Unminimize if needed
        if readBoolAttr(axWin, kAXMinimizedAttribute) == true {
            AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }

        let result = applyFrameToAXWindow(
            axWin: axWin,
            appElem: appElem,
            window: window,
            targetOrigin: targetOrigin,
            targetScreen: targetScreen,
            preferredSize: preferredSize,
            focus: focus
        )

        if case .failed(let reason) = result, showErrorToast {
            showToast(reason)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.refresh()
        }
        return result
    }

    private func applyFrameToAXWindow(
        axWin: AXUIElement,
        appElem: AXUIElement,
        window: WindowInfo,
        targetOrigin: CGPoint,
        targetScreen: ScreenInfo?,
        preferredSize: CGSize?,
        focus: Bool
    ) -> WindowMoveResult {
        // Critical fix for Electron / Chromium apps (Antigravity, Chrome, VS Code, Cursor, Slack, etc.):
        // Temporarily disable AXEnhancedUserInterface while repositioning/resizing so Chromium does not
        // intercept, animate back, or reject AXPosition/AXSize updates across displays.
        let enhancedAttr = "AXEnhancedUserInterface" as CFString
        let wasEnhanced = (readBoolAttr(appElem, "AXEnhancedUserInterface") == true)
        if wasEnhanced {
            AXUIElementSetAttributeValue(appElem, enhancedAttr, kCFBooleanFalse)
        }
        defer {
            if wasEnhanced {
                AXUIElementSetAttributeValue(appElem, enhancedAttr, kCFBooleanTrue)
            }
        }

        let currentFrame = readAXFrame(axWin) ?? window.cgFrame
        var finalSize = preferredSize ?? currentFrame.size
        var origin = targetOrigin

        if let s = targetScreen {
            let vis = s.cgVisibleFrame
            finalSize = CGSize(
                width: min(max(240, finalSize.width), max(240, vis.width)),
                height: min(max(180, finalSize.height), max(180, vis.height))
            )
            origin.x = min(max(origin.x, vis.minX), max(vis.minX, vis.maxX - finalSize.width))
            origin.y = min(max(origin.y, vis.minY), max(vis.minY, vis.maxY - finalSize.height))
        }

        // Step 1: ONLY shrink first if current window is larger than target screen's visible area.
        // Never grow while still on a smaller source display (macOS clamps growth & breaks cross-screen moves).
        if let s = targetScreen {
            let vis = s.cgVisibleFrame
            if currentFrame.width > vis.width || currentFrame.height > vis.height {
                var preShrink = CGSize(
                    width: min(currentFrame.width, vis.width),
                    height: min(currentFrame.height, vis.height)
                )
                if let val = AXValueCreate(.cgSize, &preShrink) {
                    _ = AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, val)
                }
            }
        }

        // Step 2: Set position to target display
        var pos = origin
        var posErr: AXError = .failure
        if let posVal = AXValueCreate(.cgPoint, &pos) {
            posErr = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, posVal)
        }

        // Step 3: Set final size on target display
        var sz = finalSize
        var sizeErr: AXError = .success
        if let sizeVal = AXValueCreate(.cgSize, &sz) {
            sizeErr = AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sizeVal)
        }

        // Step 4: Set position a SECOND time after resize (cross-DPI / negative-X displays often clamp the 1st pass)
        var pos2 = origin
        if let posVal2 = AXValueCreate(.cgPoint, &pos2) {
            let err2 = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, posVal2)
            if posErr != .success { posErr = err2 }
        }

        // Step 5: Verify if window actually landed on target screen; if stuck, perform 2-step safe-center bounce
        if let s = targetScreen {
            let afterFrame = readAXFrame(axWin)
            let landedOnTarget = afterFrame.map { frame in
                let center = CGPoint(x: frame.midX, y: frame.midY)
                return s.cgFrame.contains(center)
            } ?? false

            if !landedOnTarget {
                log("moveWindow 1st pass stuck app=\(window.appName) wid=\(window.id) posErr=\(posErr.rawValue) sizeErr=\(sizeErr.rawValue) target=\(origin) after=\(String(describing: afterFrame)) -> retrying safe-center bounce")

                // Safe-center bounce: shrink comfortably inside target display, place at center, then expand
                let vis = s.cgVisibleFrame
                var safeSize = CGSize(
                    width: min(finalSize.width, max(320, vis.width * 0.80)),
                    height: min(finalSize.height, max(240, vis.height * 0.80))
                )
                var centerOrigin = CGPoint(
                    x: vis.minX + max(0, (vis.width - safeSize.width) / 2),
                    y: vis.minY + max(0, (vis.height - safeSize.height) / 2)
                )

                if let sv = AXValueCreate(.cgSize, &safeSize) {
                    _ = AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sv)
                }
                if let pv = AXValueCreate(.cgPoint, &centerOrigin) {
                    posErr = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, pv)
                }

                // Re-apply final position & size after a brief settle for Electron/WindowServer
                let retryFinalOrigin = origin
                let retryFinalSize = finalSize
                let appName = window.appName
                let wid = window.id
                let targetFrame = s.cgFrame
                let targetShort = s.shortName
                let shouldRestoreEnhanced = wasEnhanced

                // Keep enhanced UI off briefly until async retry settles if needed
                if shouldRestoreEnhanced {
                    AXUIElementSetAttributeValue(appElem, enhancedAttr, kCFBooleanFalse)
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    defer {
                        if shouldRestoreEnhanced {
                            AXUIElementSetAttributeValue(appElem, enhancedAttr, kCFBooleanTrue)
                        }
                    }
                    var p = retryFinalOrigin
                    if let pv = AXValueCreate(.cgPoint, &p) {
                        _ = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, pv)
                    }
                    var fz = retryFinalSize
                    if let sv = AXValueCreate(.cgSize, &fz) {
                        _ = AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sv)
                    }
                    var p2 = retryFinalOrigin
                    if let pv2 = AXValueCreate(.cgPoint, &p2) {
                        _ = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, pv2)
                    }

                    if let self {
                        let verified = self.readAXFrame(axWin)
                        let ok = verified.map { targetFrame.contains(CGPoint(x: $0.midX, y: $0.midY)) } ?? false
                        if !ok {
                            self.log("moveWindow STILL stuck after bounce app=\(appName) wid=\(wid) posErr=\(posErr.rawValue) verified=\(String(describing: verified)) targetFrame=\(targetFrame)")
                            let hint = posErr != .success ? "AX=\(posErr.rawValue)" : "被系统或应用限制"
                            self.showToast("「\(appName)」未能移到 \(targetShort)（\(hint)）")
                        } else {
                            self.log("moveWindow bounce succeeded app=\(appName) wid=\(wid) verified=\(String(describing: verified))")
                        }
                        self.refresh()
                    }
                }
            } else {
                log("moveWindow OK app=\(window.appName) wid=\(window.id) -> \(s.shortName) frame=\(String(describing: afterFrame))")
            }
        }

        if posErr != .success && posErr != .attributeUnsupported {
            let finalCheck = readAXFrame(axWin)
            let actuallyMoved: Bool
            if let s = targetScreen, let f = finalCheck {
                actuallyMoved = s.cgFrame.contains(CGPoint(x: f.midX, y: f.midY))
            } else {
                actuallyMoved = false
            }
            if !actuallyMoved {
                log("moveWindow ERROR app=\(window.appName) wid=\(window.id) posErr=\(posErr.rawValue)")
                return .failed("无法移动「\(window.appName)」（AX=\(posErr.rawValue)）")
            }
        }

        if focus {
            AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
            NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
        }

        return .moved
    }

    func pullToMain(_ window: WindowInfo, cascadeIndex: Int = 0, focus: Bool = true) {
        guard let main = primaryScreen else { return }
        _ = moveWindow(window, toScreen: main, preserveRelative: false, cascadeIndex: cascadeIndex, focus: focus, showResultToast: true)
    }

    func moveAll(from source: ScreenInfo, to target: ScreenInfo) {
        let targets = windows.filter { $0.screenID == source.id }
        guard !targets.isEmpty else {
            showToast("「\(source.shortName)」当前没有窗口")
            return
        }
        var okCount = 0
        var failedApps: [String] = []
        for (idx, win) in targets.enumerated() {
            let res = moveWindow(win, toScreen: target, preserveRelative: true, cascadeIndex: idx, focus: idx == 0, showResultToast: false)
            if res.isSuccess {
                okCount += 1
            } else {
                failedApps.append(win.appName)
            }
        }
        if failedApps.isEmpty {
            showToast("已将 \(okCount) 个窗口从 \(source.shortName) 移到 \(target.shortName)")
        } else {
            showToast("已移动 \(okCount)/\(targets.count) 个窗口；失败：\(failedApps.joined(separator: "、"))")
        }
    }

    func pullAllToMain() {
        guard let main = primaryScreen else { return }
        let targets = externalWindows
        guard !targets.isEmpty else {
            showToast("副屏当前没有窗口")
            return
        }
        var okCount = 0
        var failedApps: [String] = []
        for (idx, win) in targets.enumerated() {
            let res = moveWindow(win, toScreen: main, preserveRelative: false, cascadeIndex: idx, focus: idx == 0, showResultToast: false)
            if res.isSuccess {
                okCount += 1
            } else {
                failedApps.append(win.appName)
            }
        }
        if failedApps.isEmpty {
            showToast("已将 \(okCount) 个窗口拉回 \(main.shortName)")
        } else {
            showToast("已拉回 \(okCount)/\(targets.count) 个窗口；失败：\(failedApps.joined(separator: "、"))")
        }
    }

    func swapScreens(_ screenA: ScreenInfo, _ screenB: ScreenInfo) {
        guard AXIsProcessTrusted() else {
            showToast("需要先授予系统权限才能互换窗口")
            requestAccessibility()
            return
        }
        // Snapshot both lists first so moved windows aren't swapped twice
        let winsOnA = windows.filter { $0.screenID == screenA.id }
        let winsOnB = windows.filter { $0.screenID == screenB.id }

        guard !winsOnA.isEmpty || !winsOnB.isEmpty else {
            showToast("两块屏幕当前都没有可互换的窗口")
            return
        }

        var movedA = 0
        var movedB = 0
        var failedApps: [String] = []

        for win in winsOnA {
            if moveWindow(win, toScreen: screenB, preserveRelative: true, focus: false, showResultToast: false).isSuccess {
                movedA += 1
            } else {
                failedApps.append(win.appName)
            }
        }
        for win in winsOnB {
            if moveWindow(win, toScreen: screenA, preserveRelative: true, focus: false, showResultToast: false).isSuccess {
                movedB += 1
            } else {
                failedApps.append(win.appName)
            }
        }

        if failedApps.isEmpty {
            showToast("已互换 \(screenA.shortName) ↔ \(screenB.shortName)（\(movedA) ↔ \(movedB)）")
        } else {
            showToast("互换完成（\(movedA) ↔ \(movedB)），未移动：\(failedApps.joined(separator: "、"))")
        }
    }

    func focusWindow(_ window: WindowInfo) {
        guard AXIsProcessTrusted() else {
            NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
            return
        }
        let appElem = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(appElem, 1.0)
        if let axWin = findAXWindow(for: window, appElem: appElem).element {
            AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }
        NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
    }

    // MARK: - AX Lookup Helpers

    private func findAXWindow(for window: WindowInfo, appElem: AXUIElement) -> (element: AXUIElement?, errorCode: Int32?) {
        var candidates: [AXUIElement] = []
        var value: CFTypeRef?
        var err = AXUIElementCopyAttributeValue(appElem, kAXWindowsAttribute as CFString, &value)

        if err == .success, let list = value as? [AXUIElement] {
            candidates.append(contentsOf: list)
        }

        // Electron / Chromium apps sometimes do not populate AXWindows until AXManualAccessibility is enabled
        if candidates.isEmpty {
            _ = AXUIElementSetAttributeValue(appElem, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            var retryVal: CFTypeRef?
            let retryErr = AXUIElementCopyAttributeValue(appElem, kAXWindowsAttribute as CFString, &retryVal)
            if retryErr == .success, let list = retryVal as? [AXUIElement] {
                candidates.append(contentsOf: list)
                err = .success
            } else if err != .success {
                err = retryErr
            }
        }

        // Also include focusedWindow & mainWindow in case kAXWindowsAttribute omitted them
        for extraAttr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var extraRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElem, extraAttr as CFString, &extraRef) == .success,
               let ref = extraRef,
               CFGetTypeID(ref) == AXUIElementGetTypeID() {
                let elem = ref as! AXUIElement
                candidates.append(elem)
            }
        }

        guard !candidates.isEmpty else {
            return (nil, err == .success ? nil : err.rawValue)
        }

        // 1. Exact CGWindowID match via _AXUIElementGetWindow
        for candidate in candidates {
            var wid: CGWindowID = 0
            if _AXUIElementGetWindow(candidate, &wid) == .success && wid == window.id {
                return (candidate, nil)
            }
        }

        // 2. Fallback: exact title + closest frame (with sanity bound so we never grab an unrelated window)
        var best: AXUIElement?
        var bestScore = CGFloat.greatestFiniteMagnitude
        var bestHasTitleMatch = false

        for candidate in candidates {
            let frame = readAXFrame(candidate) ?? .zero
            let dist = hypot(frame.minX - window.cgFrame.minX, frame.minY - window.cgFrame.minY)
                + hypot(frame.width - window.cgFrame.width, frame.height - window.cgFrame.height)

            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(candidate, kAXTitleAttribute as CFString, &titleRef)
            let axTitle = (titleRef as? String) ?? ""
            let titleMatches = !window.title.isEmpty && axTitle == window.title
            let score = dist + (titleMatches ? -120 : 0)
            if score < bestScore {
                bestScore = score
                best = candidate
                bestHasTitleMatch = titleMatches
            }
        }

        if let chosen = best, (bestHasTitleMatch || bestScore < 600 || candidates.count == 1) {
            return (chosen, nil)
        }

        return (nil, err == .success ? nil : err.rawValue)
    }

    private func readAXFrame(_ axWin: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        let pErr = AXUIElementCopyAttributeValue(axWin, kAXPositionAttribute as CFString, &posRef)
        let sErr = AXUIElementCopyAttributeValue(axWin, kAXSizeAttribute as CFString, &sizeRef)
        guard pErr == .success, sErr == .success,
              let p = posRef, CFGetTypeID(p) == AXValueGetTypeID(),
              let s = sizeRef, CFGetTypeID(s) == AXValueGetTypeID() else {
            return nil
        }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pos)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    private func readBoolAttr(_ element: AXUIElement, _ attr: String) -> Bool? {
        var ref: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attr as CFString, &ref)
        guard err == .success, let ref else { return nil }
        if let b = ref as? Bool { return b }
        if let n = ref as? NSNumber { return n.boolValue }
        return nil
    }

    private func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "\(formatter.string(from: Date())) \(message)\n"
        let url = URL(fileURLWithPath: logPath)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logPath) {
                if let attrs = try? FileManager.default.attributesOfItem(atPath: logPath),
                   let size = attrs[.size] as? Int, size > 64_000 {
                    try? data.write(to: url)
                    return
                }
                if let handle = try? FileHandle(forWritingTo: url) {
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                    try? handle.close()
                }
            } else {
                try? data.write(to: url)
            }
        }
    }

    // MARK: - Live Screen Thumbnails (ScreenCaptureKit)

    func captureSnapshotsIfNeeded() {
        guard previewEnabled, hasScreenRecording, !isCapturing, !isCollapsed else { return }
        guard !screens.isEmpty else { return }
        isCapturing = true

        let pidToExclude = ownPID

        Task {
            defer {
                Task { @MainActor in self.isCapturing = false }
            }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                let ownSCWindows = content.windows.filter { $0.owningApplication?.processID == pidToExclude }
                var newShots: [CGDirectDisplayID: NSImage] = [:]
                for scDisplay in content.displays {
                    let filter = SCContentFilter(display: scDisplay, excludingWindows: ownSCWindows)
                    let config = SCStreamConfiguration()
                    let scale: CGFloat = 0.25
                    config.width = max(160, Int(CGFloat(scDisplay.width) * scale))
                    config.height = max(90, Int(CGFloat(scDisplay.height) * scale))
                    config.showsCursor = true
                    config.scalesToFit = true
                    if let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                        newShots[scDisplay.displayID] = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                    }
                }
                await MainActor.run {
                    if !newShots.isEmpty {
                        self.snapshots = newShots
                    }
                }
            } catch {
                // Fail silently and keep geometric view
            }
        }
    }

    func showToast(_ text: String) {
        lastActionMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            if self?.lastActionMessage == text {
                self?.lastActionMessage = nil
            }
        }
    }
}
