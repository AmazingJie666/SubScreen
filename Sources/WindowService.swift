import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ScreenCaptureKit

// Private macOS API for exact CGWindowID <-> AXUIElement matching (widely used by Rectangle, AltTab, yabai).
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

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

        let primaryID = currentScreens.first(where: { $0.isBuiltIn })?.id
            ?? currentScreens.first(where: { $0.isPrimary })?.id

        let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        // Clean stale PIDs from icon cache occasionally
        var seenPIDs = Set<pid_t>()
        var parsed: [WindowInfo] = []
        var z = 0

        for entry in rawList {
            guard let layer = entry[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pidNum = entry[kCGWindowOwnerPID as String] as? NSNumber else { continue }
            let pid = pid_t(pidNum.int32Value)
            if pid == ownPID { continue }

            guard let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if bounds.width < 100 || bounds.height < 64 { continue }

            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            if alpha <= 0.05 { continue }

            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if ownerName == "Window Server" || ownerName == "Dock" || ownerName == "Control Center" || ownerName == "Notification Center" {
                continue
            }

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

    func moveWindow(_ window: WindowInfo, toScreen target: ScreenInfo, preserveRelative: Bool = true, cascadeIndex: Int = 0, focus: Bool = true) {
        let vis = target.cgVisibleFrame
        let targetOrigin: CGPoint
        var preferredSize: CGSize?

        if preserveRelative, let source = screen(for: window.screenID) {
            let sVis = source.cgVisibleFrame
            let relX = (window.cgFrame.minX - sVis.minX) / max(1, sVis.width)
            let relY = (window.cgFrame.minY - sVis.minY) / max(1, sVis.height)
            let clampedRelX = min(max(relX, 0), 0.92)
            let clampedRelY = min(max(relY, 0), 0.92)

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
            let offset = CGFloat((cascadeIndex % 6) * 28)
            targetOrigin = CGPoint(
                x: vis.minX + max(0, (vis.width - targetW) / 2) + offset - 20,
                y: vis.minY + max(0, (vis.height - targetH) / 2) + offset - 20
            )
        }

        moveWindow(window, toTopLeft: targetOrigin, clampToScreen: target, preferredSize: preferredSize, focus: focus)
    }

    func moveWindow(_ window: WindowInfo, toTopLeft targetOrigin: CGPoint, clampToScreen targetScreen: ScreenInfo? = nil, preferredSize: CGSize? = nil, focus: Bool = false) {
        guard AXIsProcessTrusted() else {
            showToast("需要先授予系统权限才能移动窗口")
            requestAccessibility()
            return
        }

        guard let axWin = findAXWindow(for: window) else {
            showToast("无法定位「\(window.appName)」的窗口（可能是全屏空间或系统弹窗）")
            return
        }

        var origin = targetOrigin
        var size = preferredSize ?? window.cgFrame.size

        if let s = targetScreen {
            let vis = s.cgVisibleFrame
            let maxW = max(240, vis.width)
            let maxH = max(180, vis.height)
            let clampedW = min(size.width, maxW)
            let clampedH = min(size.height, maxH)
            if clampedW != size.width || clampedH != size.height || preferredSize != nil {
                size = CGSize(width: clampedW, height: clampedH)
                if let sizeVal = AXValueCreate(.cgSize, &size) {
                    AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sizeVal)
                }
            }
            origin.x = min(max(origin.x, vis.minX), max(vis.minX, vis.maxX - size.width))
            origin.y = min(max(origin.y, vis.minY), max(vis.minY, vis.maxY - size.height))
        }

        if let posVal = AXValueCreate(.cgPoint, &origin) {
            let err = AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, posVal)
            if err != .success {
                let fullAttr = "AXFullScreen" as CFString
                AXUIElementSetAttributeValue(axWin, fullAttr, kCFBooleanFalse)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    var retryOrigin = origin
                    if let retryPos = AXValueCreate(.cgPoint, &retryOrigin) {
                        AXUIElementSetAttributeValue(axWin, kAXPositionAttribute as CFString, retryPos)
                    }
                }
            }
        }

        if let s = targetScreen {
            let vis = s.cgVisibleFrame
            var finalSize = CGSize(width: min(size.width, vis.width), height: min(size.height, vis.height))
            if let sizeVal = AXValueCreate(.cgSize, &finalSize) {
                AXUIElementSetAttributeValue(axWin, kAXSizeAttribute as CFString, sizeVal)
            }
        }

        if focus {
            AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
            NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.refresh()
        }
    }

    func pullToMain(_ window: WindowInfo, cascadeIndex: Int = 0, focus: Bool = true) {
        guard let main = primaryScreen else { return }
        moveWindow(window, toScreen: main, preserveRelative: false, cascadeIndex: cascadeIndex, focus: focus)
        showToast("已将「\(window.appName)」移到 \(main.shortName)")
    }

    func moveAll(from source: ScreenInfo, to target: ScreenInfo) {
        let targets = windows.filter { $0.screenID == source.id }
        guard !targets.isEmpty else {
            showToast("「\(source.shortName)」当前没有窗口")
            return
        }
        for (idx, win) in targets.enumerated() {
            moveWindow(win, toScreen: target, preserveRelative: true, cascadeIndex: idx, focus: idx == 0)
        }
        showToast("已将 \(targets.count) 个窗口从 \(source.shortName) 移到 \(target.shortName)")
    }

    func pullAllToMain() {
        guard let main = primaryScreen else { return }
        let targets = externalWindows
        guard !targets.isEmpty else {
            showToast("副屏当前没有窗口")
            return
        }
        for (idx, win) in targets.enumerated() {
            moveWindow(win, toScreen: main, preserveRelative: false, cascadeIndex: idx, focus: idx == 0)
        }
        showToast("已将 \(targets.count) 个窗口拉回 \(main.shortName)")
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

        for win in winsOnA {
            moveWindow(win, toScreen: screenB, preserveRelative: true, focus: false)
        }
        for win in winsOnB {
            moveWindow(win, toScreen: screenA, preserveRelative: true, focus: false)
        }

        showToast("已互换 \(screenA.shortName) ↔ \(screenB.shortName)（\(winsOnA.count) ↔ \(winsOnB.count)）")
    }

    func focusWindow(_ window: WindowInfo) {
        guard AXIsProcessTrusted() else {
            NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
            return
        }
        if let axWin = findAXWindow(for: window) {
            AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }
        NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
    }

    private func findAXWindow(for window: WindowInfo) -> AXUIElement? {
        let appElem = AXUIElementCreateApplication(window.pid)
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(appElem, kAXWindowsAttribute as CFString, &value)
        guard err == .success, let axWindows = value as? [AXUIElement] else {
            return nil
        }

        // 1. Exact CGWindowID match via _AXUIElementGetWindow
        for candidate in axWindows {
            var wid: CGWindowID = 0
            if _AXUIElementGetWindow(candidate, &wid) == .success && wid == window.id {
                return candidate
            }
        }

        // 2. Fallback: exact title + closest frame
        var best: AXUIElement?
        var bestScore = CGFloat.greatestFiniteMagnitude
        for candidate in axWindows {
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            AXUIElementCopyAttributeValue(candidate, kAXPositionAttribute as CFString, &posRef)
            AXUIElementCopyAttributeValue(candidate, kAXSizeAttribute as CFString, &sizeRef)
            var pos = CGPoint.zero
            var size = CGSize.zero
            if let p = posRef, CFGetTypeID(p) == AXValueGetTypeID() {
                AXValueGetValue(p as! AXValue, .cgPoint, &pos)
            }
            if let s = sizeRef, CFGetTypeID(s) == AXValueGetTypeID() {
                AXValueGetValue(s as! AXValue, .cgSize, &size)
            }
            let dist = hypot(pos.x - window.cgFrame.minX, pos.y - window.cgFrame.minY)
                + hypot(size.width - window.cgFrame.width, size.height - window.cgFrame.height)

            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(candidate, kAXTitleAttribute as CFString, &titleRef)
            let axTitle = (titleRef as? String) ?? ""
            let bonus: CGFloat = (!window.title.isEmpty && axTitle == window.title) ? -100 : 0
            if dist + bonus < bestScore {
                bestScore = dist + bonus
                best = candidate
            }
        }
        return best
    }

    // MARK: - Live Screen Thumbnails (ScreenCaptureKit)

    func captureSnapshotsIfNeeded() {
        guard previewEnabled, hasScreenRecording, !isCapturing, !isCollapsed else { return }
        guard !screens.isEmpty else { return }
        isCapturing = true

        Task {
            defer {
                Task { @MainActor in self.isCapturing = false }
            }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                var newShots: [CGDirectDisplayID: NSImage] = [:]
                for scDisplay in content.displays {
                    let filter = SCContentFilter(display: scDisplay, excludingWindows: [])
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.lastActionMessage == text {
                self?.lastActionMessage = nil
            }
        }
    }
}
