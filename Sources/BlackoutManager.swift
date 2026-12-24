import AppKit
import CoreGraphics
import Foundation

private typealias DSGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
private typealias DSSetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

private final class BlackoutOverlayWindow: NSWindow {
    var onWakeRequested: (() -> Void)?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            // Dispatch asynchronously so we never mutate/hide this NSWindow inside its own mouseDown event
            let callback = onWakeRequested
            DispatchQueue.main.async {
                callback?()
            }
        }
    }
}

@MainActor
final class BlackoutManager: ObservableObject {
    @Published private(set) var blackedOutIDs: Set<CGDirectDisplayID> = []

    private var savedBrightness: [CGDirectDisplayID: Float] = [:]
    private var overlays: [CGDirectDisplayID: BlackoutOverlayWindow] = [:]
    private let dsHandle: UnsafeMutableRawPointer?
    private let getBrightnessFn: DSGetBrightnessFn?
    private let setBrightnessFn: DSSetBrightnessFn?

    var onBeforeBlackout: ((ScreenInfo, ScreenInfo?) -> Void)?
    var onStateChanged: (() -> Void)?

    init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        self.dsHandle = handle
        if let g = handle.flatMap({ dlsym($0, "DisplayServicesGetBrightness") }) {
            self.getBrightnessFn = unsafeBitCast(g, to: DSGetBrightnessFn.self)
        } else {
            self.getBrightnessFn = nil
        }
        if let s = handle.flatMap({ dlsym($0, "DisplayServicesSetBrightness") }) {
            self.setBrightnessFn = unsafeBitCast(s, to: DSSetBrightnessFn.self)
        } else {
            self.setBrightnessFn = nil
        }
    }

    func supportsHardwareBrightness(_ displayID: CGDirectDisplayID) -> Bool {
        guard let getFn = getBrightnessFn, setBrightnessFn != nil else { return false }
        var level: Float = 0
        return getFn(displayID, &level) == 0
    }

    func isBlackedOut(_ displayID: CGDirectDisplayID) -> Bool {
        blackedOutIDs.contains(displayID)
    }

    func canBlackOut(_ screen: ScreenInfo, allScreens: [ScreenInfo]) -> Bool {
        if blackedOutIDs.contains(screen.id) { return true }
        let litCount = allScreens.filter { !blackedOutIDs.contains($0.id) }.count
        return litCount > 1
    }

    @discardableResult
    func toggle(_ screen: ScreenInfo, allScreens: [ScreenInfo]) -> (ok: Bool, message: String) {
        if isBlackedOut(screen.id) {
            restore(screen.id)
            return (true, "已恢复「\(screen.shortName)」亮屏")
        } else {
            return blackout(screen, allScreens: allScreens)
        }
    }

    @discardableResult
    func blackout(_ screen: ScreenInfo, allScreens: [ScreenInfo]) -> (ok: Bool, message: String) {
        guard canBlackOut(screen, allScreens: allScreens) else {
            return (false, "至少需要保留 1 块屏幕点亮")
        }
        guard !blackedOutIDs.contains(screen.id) else {
            return (true, "「\(screen.shortName)」已是黑屏")
        }

        let fallbackLit = allScreens.first { $0.id != screen.id && !blackedOutIDs.contains($0.id) }
        onBeforeBlackout?(screen, fallbackLit)

        // 1. Save & dim hardware backlight to 0 if supported (built-in MacBook Liquid Retina XDR / Mini-LED)
        var didDimHardware = false
        if let getFn = getBrightnessFn, let setFn = setBrightnessFn {
            var current: Float = 0
            if getFn(screen.id, &current) == 0 {
                savedBrightness[screen.id] = max(0.05, current)
                if setFn(screen.id, 0.0) == 0 {
                    didDimHardware = true
                }
            }
        }

        // 2. Place a pitch-black overlay window (CRITICAL: isReleasedWhenClosed = false to prevent double-free!)
        if let nsScreen = NSScreen.screens.first(where: { s in
            guard let num = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            return CGDirectDisplayID(num.uint32Value) == screen.id
        }) {
            let win = BlackoutOverlayWindow(
                contentRect: nsScreen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.isReleasedWhenClosed = false
            win.backgroundColor = .black
            win.isOpaque = true
            win.hasShadow = false
            win.level = .screenSaver
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            win.ignoresMouseEvents = false
            let targetID = screen.id
            win.onWakeRequested = { [weak self] in
                self?.restore(targetID)
            }
            win.setFrame(nsScreen.frame, display: true)
            win.orderFrontRegardless()
            overlays[screen.id] = win
        }

        blackedOutIDs.insert(screen.id)
        onStateChanged?()

        if didDimHardware {
            return (true, "已黑屏「\(screen.shortName)」（背光已归零）")
        } else {
            return (true, "已黑屏「\(screen.shortName)」（纯黑遮罩）")
        }
    }

    func restore(_ displayID: CGDirectDisplayID) {
        if let win = overlays.removeValue(forKey: displayID) {
            win.onWakeRequested = nil
            win.orderOut(nil)
            // Keep alive until next runloop turn after autorelease pool drains (zero EXC_BAD_ACCESS risk)
            DispatchQueue.main.async {
                _ = win
            }
        }
        if let prev = savedBrightness.removeValue(forKey: displayID), let setFn = setBrightnessFn {
            _ = setFn(displayID, prev)
        }
        blackedOutIDs.remove(displayID)
        onStateChanged?()
    }

    func restoreAll() {
        let ids = Array(blackedOutIDs.union(overlays.keys).union(savedBrightness.keys))
        for id in ids {
            restore(id)
        }
    }

    func reconcileScreens(_ currentScreens: [ScreenInfo]) {
        let validIDs = Set(currentScreens.map { $0.id })
        for id in Array(blackedOutIDs.union(overlays.keys).union(savedBrightness.keys)) where !validIDs.contains(id) {
            restore(id)
        }
        for s in currentScreens {
            if let win = overlays[s.id],
               let nsScreen = NSScreen.screens.first(where: {
                   ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == s.id
               }) {
                win.setFrame(nsScreen.frame, display: true)
            }
        }
        let litCount = currentScreens.filter { !blackedOutIDs.contains($0.id) }.count
        if currentScreens.count <= 1 || litCount == 0 {
            restoreAll()
        }
    }
}
