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
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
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
                        hasBlackout
                            ? Color.orange.opacity(isHovered ? 0.9 : 0.55)
                            : Color.primary.opacity(isHovered ? 0.35 : 0.16),
                        lineWidth: 0.75
                    )
            )
            .opacity(isHovered ? 0.98 : (hasBlackout ? 0.85 : 0.42))
        }
        .buttonStyle(.plain)
        .help(hasBlackout ? "点击呼出 SubScreen（有屏幕黑屏中）" : "在此屏幕呼出 SubScreen 副屏小窗")
    }
}

private final class LauncherHostView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    private var tracking: NSTrackingArea?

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
}

@MainActor
final class EdgeLauncherManager {
    private var panels: [CGDirectDisplayID: LauncherPanel] = [:]
    private var hostingViews: [CGDirectDisplayID: NSHostingView<EdgeLauncherChipView>] = [:]
    private var hoverStates: [CGDirectDisplayID: Bool] = [:]
    var isEnabled: Bool = true
    var onTapScreen: ((ScreenInfo) -> Void)?
    var onHoverRefresh: (() -> Void)?

    func sync(screens: [ScreenInfo], windows: [WindowInfo], blackedOutIDs: Set<CGDirectDisplayID>) {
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
        }

        let hasBlackout = !blackedOutIDs.isEmpty

        for screen in validLitScreens {
            let otherCount = windows.filter { $0.screenID != screen.id }.count
            let isHovered = hoverStates[screen.id] ?? false
            let width: CGFloat = (hasBlackout || otherCount > 0) ? 48 : 34
            let height: CGFloat = 24

            let appKitVis = ScreenGeometry.cgToAppKit(screen.cgVisibleFrame)
            let frame = NSRect(
                x: appKitVis.maxX - width - 10,
                y: appKitVis.maxY - height - 8,
                width: width,
                height: height
            )

            let targetScreen = screen
            let root = EdgeLauncherChipView(
                otherWindowCount: otherCount,
                hasBlackout: hasBlackout,
                isHovered: isHovered,
                onTap: { [weak self] in
                    self?.onTapScreen?(targetScreen)
                }
            )

            let panel: LauncherPanel
            if let existing = panels[screen.id], let hv = hostingViews[screen.id] {
                panel = existing
                hv.rootView = root
                if panel.frame != frame {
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
                host.onHoverChanged = { [weak self] hovering in
                    self?.hoverStates[sid] = hovering
                    self?.onHoverRefresh?()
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
    }
}
