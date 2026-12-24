import AppKit
import CoreGraphics
import Foundation

struct ScreenInfo: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let shortName: String
    let isBuiltIn: Bool
    let isPrimary: Bool
    /// Frame in global CG/AX coordinates (origin at top-left of primary display, Y increases downward).
    let cgFrame: CGRect
    /// Visible frame (excluding menu bar and Dock) in CG/AX coordinates.
    let cgVisibleFrame: CGRect

    var resolutionLabel: String {
        "\(Int(cgFrame.width))×\(Int(cgFrame.height))"
    }
}

struct WindowInfo: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    /// Bounds in global CG/AX coordinates.
    let cgFrame: CGRect
    let screenID: CGDirectDisplayID?
    let isOnExternal: Bool
    let icon: NSImage?
    let zIndex: Int

    static func == (lhs: WindowInfo, rhs: WindowInfo) -> Bool {
        lhs.id == rhs.id &&
        lhs.pid == rhs.pid &&
        lhs.title == rhs.title &&
        lhs.cgFrame == rhs.cgFrame &&
        lhs.screenID == rhs.screenID &&
        lhs.isOnExternal == rhs.isOnExternal &&
        lhs.zIndex == rhs.zIndex
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appName : trimmed
    }
}

enum ScreenGeometry {
    /// Height of the primary display (the one whose AppKit frame origin is (0, 0)).
    static var primaryDisplayHeight: CGFloat {
        if let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
            return primary.frame.height
        }
        return CGDisplayBounds(CGMainDisplayID()).height
    }

    /// Converts an AppKit screen rect (bottom-left origin) to CG/AX coordinates (top-left origin).
    static func appKitToCG(_ rect: CGRect) -> CGRect {
        let h = primaryDisplayHeight
        return CGRect(
            x: rect.origin.x,
            y: h - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Converts a CG/AX rect (top-left origin) to AppKit coordinates (bottom-left origin).
    static func cgToAppKit(_ rect: CGRect) -> CGRect {
        let h = primaryDisplayHeight
        return CGRect(
            x: rect.origin.x,
            y: h - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Returns the display whose bounds contain the largest overlap (or center) of `rect`.
    static func screen(containing rect: CGRect, in screens: [ScreenInfo]) -> ScreenInfo? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let exact = screens.first(where: { $0.cgFrame.contains(center) }) {
            return exact
        }
        var best: ScreenInfo?
        var bestArea: CGFloat = 0
        for s in screens {
            let inter = s.cgFrame.intersection(rect)
            if !inter.isNull {
                let area = inter.width * inter.height
                if area > bestArea {
                    bestArea = area
                    best = s
                }
            }
        }
        return best ?? screens.first(where: { $0.isBuiltIn || $0.isPrimary }) ?? screens.first
    }
}
