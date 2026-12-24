import AppKit
import CoreGraphics
import SwiftUI

private final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct EdgeLauncherChipView: View {
    let otherWindowCount: Int
    let hasBlackout: Bool
    let isHovered: Bool
    let isMoving: Bool

    var body: some View {
        HStack(spacing: 4) {
            HStack(spacing: 1.5) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 7, height: 5.5)
                RoundedRectangle(cornerRadius: 1)
                    .fill(hasBlackout ? Color.orange : Color.accentColor)
                    .frame(width: 7, height: 5.5)
            }

            if hasBlackout {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.orange)
            } else if otherWindowCount > 0 {
                Text("\(otherWindowCount)")
                    .font(.system(size: 9.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.88))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    isMoving
                        ? Color.accentColor.opacity(0.95)
                        : (hasBlackout
                            ? Color.orange.opacity(isHovered ? 0.9 : 0.55)
                            : Color.primary.opacity(isHovered ? 0.35 : 0.16)),
                    lineWidth: isMoving ? 1.15 : 0.75
                )
        )
        .opacity((isHovered || isMoving) ? 0.98 : (hasBlackout ? 0.85 : 0.45))
    }
}

private final class LauncherHostView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    var onTap: (() -> Void)?
    var onMoveToOrigin: ((NSPoint) -> Void)?
    var onMoveStateChanged: ((Bool) -> Void)?
    var onResetPosition: (() -> Void)?
    var onHideAll: (() -> Void)?

    private var tracking: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }

    // Direct 1:1 pointer-locked tracking loop:
    // Short click (< 3pt) opens/toggles SubScreen; dragging moves the chip synchronously with the pointer.
    override func mouseDown(with event: NSEvent) {
        guard let window = self.window else { return }
        let startMouse = NSEvent.mouseLocation
        let startOrigin = window.frame.origin
        var didDrag = false

        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp {
                break
            }
            let cur = NSEvent.mouseLocation
            let dx = cur.x - startMouse.x
            let dy = cur.y - startMouse.y
            if !didDrag && hypot(dx, dy) >= 3.0 {
                didDrag = true
                NSCursor.closedHand.push()
                onMoveStateChanged?(true)
            }
            if didDrag {
                onMoveToOrigin?(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
            }
        }

        if didDrag {
            NSCursor.pop()
            onMoveStateChanged?(false)
        } else {
            onTap?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let resetItem = NSMenuItem(title: "重置角标到右上角", action: #selector(handleReset), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let hideItem = NSMenuItem(title: "隐藏每屏启动角标", action: #selector(handleHide), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func handleReset() {
        onResetPosition?()
    }

    @objc private func handleHide() {
        onHideAll?()
    }
}

@MainActor
final class EdgeLauncherManager {
    private struct NormalizedPos: Codable {
        var relX: CGFloat
        var relY: CGFloat
    }

    private let positionsDefaultsKey = "edgeLauncherPositions.v1"
    private var savedPositions: [String: NormalizedPos] = [:]
    private var panels: [CGDirectDisplayID: LauncherPanel] = [:]
    private var hostingViews: [CGDirectDisplayID: NSHostingView<EdgeLauncherChipView>] = [:]
    private var hoverStates: [CGDirectDisplayID: Bool] = [:]
    private var movingStates: [CGDirectDisplayID: Bool] = [:]
    private var latestScreens: [CGDirectDisplayID: ScreenInfo] = [:]
    private var lastWindows: [WindowInfo] = []
    private var lastBlackedOutIDs: Set<CGDirectDisplayID> = []

    var isEnabled: Bool = true
    var onTapScreen: ((ScreenInfo) -> Void)?
    var onHoverRefresh: (() -> Void)?
    var onHideRequested: (() -> Void)?

    init() {
        loadPositions()
    }

    func launcherFrame(for displayID: CGDirectDisplayID) -> NSRect? {
        panels[displayID]?.frame
    }

    func resetPositions() {
        savedPositions.removeAll()
        persistPositions()
        sync(screens: Array(latestScreens.values), windows: lastWindows, blackedOutIDs: lastBlackedOutIDs)
    }

    func sync(screens: [ScreenInfo], windows: [WindowInfo], blackedOutIDs: Set<CGDirectDisplayID>) {
        lastWindows = windows
        lastBlackedOutIDs = blackedOutIDs
        latestScreens = Dictionary(uniqueKeysWithValues: screens.map { ($0.id, $0) })

        guard isEnabled else {
            removeAll()
            return
        }

        let validLitScreens = screens.filter { !blackedOutIDs.contains($0.id) }
        let validIDs = Set(validLitScreens.map { $0.id })

        for id in Array(panels.keys) where !validIDs.contains(id) {
            if let p = panels.removeValue(forKey: id) {
                p.orderOut(nil)
                DispatchQueue.main.async { _ = p }
            }
            hostingViews.removeValue(forKey: id)
            hoverStates.removeValue(forKey: id)
            movingStates.removeValue(forKey: id)
        }

        let hasBlackout = !blackedOutIDs.isEmpty

        for screen in validLitScreens {
            let otherCount = windows.filter { $0.screenID != screen.id }.count
            let isHovered = hoverStates[screen.id] ?? false
            let isMoving = movingStates[screen.id] ?? false
            let width: CGFloat = (hasBlackout || otherCount > 0) ? 48 : 34
            let height: CGFloat = 24

            let frame = computeFrame(for: screen, size: NSSize(width: width, height: height))
            let root = EdgeLauncherChipView(
                otherWindowCount: otherCount,
                hasBlackout: hasBlackout,
                isHovered: isHovered,
                isMoving: isMoving
            )

            let panel: LauncherPanel
            if let existing = panels[screen.id], let hv = hostingViews[screen.id] {
                panel = existing
                hv.rootView = root
                if !isMoving && (abs(panel.frame.origin.x - frame.origin.x) > 0.5 ||
                                 abs(panel.frame.origin.y - frame.origin.y) > 0.5 ||
                                 abs(panel.frame.width - frame.width) > 0.5 ||
                                 abs(panel.frame.height - frame.height) > 0.5) {
                    panel.setFrame(frame, display: true)
                }
            } else {
                let p = LauncherPanel(
                    contentRect: frame,
                    styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered,
                    defer: false
                )
                p.isReleasedWhenClosed = false
                p.backgroundColor = .clear
                p.isOpaque = false
                p.hasShadow = false
                p.level = .floating
                p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                p.hidesOnDeactivate = false

                let host = LauncherHostView(frame: NSRect(origin: .zero, size: frame.size))
                let sid = screen.id
                let skey = screenKey(for: screen)

                host.toolTip = hasBlackout
                    ? "点击呼出 SubScreen（有屏幕黑屏中）· 按住拖动可挪动位置 · 右键重置"
                    : "点击呼出副屏小窗 · 按住拖动可挪动位置 · 右键重置"

                host.onHoverChanged = { [weak self] hovering in
                    self?.hoverStates[sid] = hovering
                    self?.onHoverRefresh?()
                }
                host.onTap = { [weak self] in
                    guard let self, let liveScreen = self.latestScreens[sid] else { return }
                    self.onTapScreen?(liveScreen)
                }
                host.onMoveToOrigin = { [weak self] origin in
                    self?.movePanel(displayID: sid, to: origin)
                }
                host.onMoveStateChanged = { [weak self] moving in
                    guard let self else { return }
                    let changed = (self.movingStates[sid] ?? false) != moving
                    self.movingStates[sid] = moving
                    if !moving {
                        self.persistPositions()
                    }
                    if changed {
                        self.onHoverRefresh?()
                    }
                }
                host.onResetPosition = { [weak self] in
                    guard let self else { return }
                    self.savedPositions.removeValue(forKey: skey)
                    self.persistPositions()
                    self.onHoverRefresh?()
                }
                host.onHideAll = { [weak self] in
                    self?.onHideRequested?()
                }

                let hv = NSHostingView(rootView: root)
                hv.frame = NSRect(origin: .zero, size: frame.size)
                hv.autoresizingMask = [.width, .height]
                host.addSubview(hv)

                p.contentView = host
                panels[screen.id] = p
                hostingViews[screen.id] = hv
                panel = p
                panel.setFrame(frame, display: true)
            }

            if let host = panel.contentView as? LauncherHostView {
                host.toolTip = hasBlackout
                    ? "点击呼出 SubScreen（有屏幕黑屏中）· 按住拖动可挪动位置 · 右键重置"
                    : "点击呼出副屏小窗 · 按住拖动可挪动位置 · 右键重置"
            }

            panel.orderFrontRegardless()
        }
    }

    func removeAll() {
        for id in Array(panels.keys) {
            if let p = panels.removeValue(forKey: id) {
                p.orderOut(nil)
                DispatchQueue.main.async { _ = p }
            }
        }
        hostingViews.removeAll()
        hoverStates.removeAll()
        movingStates.removeAll()
    }

    // MARK: - Position Computation & Persistence

    private func movePanel(displayID: CGDirectDisplayID, to rawOrigin: NSPoint) {
        guard let panel = panels[displayID], let screen = latestScreens[displayID] else { return }
        let vis = ScreenGeometry.cgToAppKit(screen.cgVisibleFrame)
        let pad: CGFloat = 6
        let minX = vis.minX + pad
        let maxX = max(minX, vis.maxX - panel.frame.width - pad)
        let minY = vis.minY + pad
        let maxY = max(minY, vis.maxY - panel.frame.height - pad)

        let newX = min(max(rawOrigin.x, minX), maxX)
        let newY = min(max(rawOrigin.y, minY), maxY)
        panel.setFrameOrigin(NSPoint(x: newX, y: newY))

        let spanX = max(1, maxX - minX)
        let spanY = max(1, maxY - minY)
        let relX = (newX - minX) / spanX
        let relY = (newY - minY) / spanY
        savedPositions[screenKey(for: screen)] = NormalizedPos(relX: relX, relY: relY)
    }

    private func computeFrame(for screen: ScreenInfo, size: NSSize) -> NSRect {
        let vis = ScreenGeometry.cgToAppKit(screen.cgVisibleFrame)
        let pad: CGFloat = 6
        let minX = vis.minX + pad
        let maxX = max(minX, vis.maxX - size.width - pad)
        let minY = vis.minY + pad
        let maxY = max(minY, vis.maxY - size.height - pad)

        if let saved = savedPositions[screenKey(for: screen)] {
            let rx = min(max(saved.relX, 0), 1)
            let ry = min(max(saved.relY, 0), 1)
            let x = minX + rx * (maxX - minX)
            let y = minY + ry * (maxY - minY)
            return NSRect(x: x, y: y, width: size.width, height: size.height)
        }

        // Default position: top-right corner
        return NSRect(
            x: vis.maxX - size.width - 10,
            y: vis.maxY - size.height - 8,
            width: size.width,
            height: size.height
        )
    }

    private func screenKey(for screen: ScreenInfo) -> String {
        if screen.isBuiltIn { return "builtin" }
        return "ext:\(screen.shortName):\(Int(screen.cgFrame.width))x\(Int(screen.cgFrame.height))"
    }

    private func loadPositions() {
        guard let data = UserDefaults.standard.data(forKey: positionsDefaultsKey),
              let decoded = try? JSONDecoder().decode([String: NormalizedPos].self, from: data) else {
            return
        }
        savedPositions = decoded
    }

    private func persistPositions() {
        guard let data = try? JSONEncoder().encode(savedPositions) else { return }
        UserDefaults.standard.set(data, forKey: positionsDefaultsKey)
    }
}
