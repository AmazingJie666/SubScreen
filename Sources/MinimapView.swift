import AppKit
import SwiftUI

struct SubScreenView: View {
    @ObservedObject var store: WindowStore

    var body: some View {
        Group {
            if store.isCollapsed {
                collapsedPillView
            } else {
                expandedView
            }
        }
        .background(VisualEffectBackground(material: .popover, blendingMode: .behindWindow))
    }

    private var collapsedPillView: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 8, height: 6)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(width: 8, height: 6)
            }

            let extCount = store.externalWindows.count
            Text(extCount > 0 ? "副屏 \(extCount)" : "副屏空")
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(extCount > 0 ? Color.primary : Color.secondary)

            Spacer(minLength: 4)

            if extCount > 0 {
                Button {
                    store.pullAllToMain()
                } label: {
                    Image(systemName: "arrow.down.left.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("一键将副屏全部窗口拉回主屏")
            }

            Button {
                store.isCollapsed = false
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("展开副屏小窗")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(width: 196, height: 38)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            store.isCollapsed = false
        }
    }

    private var expandedView: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.25)

            if !store.hasAccessibility {
                permissionBanner
                Divider().opacity(0.2)
            }

            minimapSection
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            Divider().opacity(0.2)

            windowListSection

            footerBar
        }
        .frame(minWidth: 380, minHeight: 330)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            // Minimal Bauhaus dual-screen emblem
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 9, height: 7)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(width: 9, height: 7)
            }
            .padding(.trailing, 2)

            Text("副屏小窗")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            let extCount = store.externalWindows.count
            Text(extCount > 0 ? "副屏 \(extCount)" : "副屏空")
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(extCount > 0 ? Color.white : Color.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(extCount > 0 ? Color.accentColor : Color.primary.opacity(0.08))
                )

            Spacer()

            // Live preview toggle (opt-in so users never see an unexpected Screen Recording prompt)
            Button {
                if !store.previewEnabled {
                    if !store.hasScreenRecording {
                        store.showToast("实时缩略图仅作画面预览，不录音频、不联网")
                        store.requestScreenRecording()
                    }
                    store.previewEnabled = true
                    store.captureSnapshotsIfNeeded()
                } else {
                    store.previewEnabled = false
                }
            } label: {
                Image(systemName: (store.previewEnabled && store.hasScreenRecording) ? "eye.fill" : "eye.slash")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle((store.previewEnabled && store.hasScreenRecording) ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(store.hasScreenRecording ? "开关副屏实时画面缩略图" : "可选：开启实时画面缩略图（仅截图预览，不录音频）")

            // Collapse to unobtrusive mini pill toggle
            Button {
                store.isCollapsed = true
            } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("折叠为迷你胶囊，不遮挡视野")

            // Pin toggle
            Button {
                store.isPinned.toggle()
            } label: {
                Image(systemName: store.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.isPinned ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(store.isPinned ? "已置顶浮窗" : "置顶浮窗")

            // Pull all button
            Button {
                store.pullAllToMain()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down.left.circle.fill")
                        .font(.system(size: 11))
                    Text("全部拉回")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(extCount > 0 ? Color.white : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(extCount > 0 ? Color.accentColor : Color.primary.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
            .disabled(extCount == 0)
            .help("把副屏上的所有窗口一键拉回 MacBook 主屏")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Calm Permission Onboarding Card

    private var permissionBanner: some View {
        Group {
            if store.dismissedPermissionCard {
                HStack(spacing: 6) {
                    Image(systemName: "lock.open")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Text("尚未授权 · 当前为只读浏览模式")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("去授权") {
                        store.requestAccessibility()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.04))
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.accentColor)
                        Text("仅需 1 项系统权限即可跨屏拖动窗口")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("纯本地 · 无录音 · 开源")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }

                    Text(store.isMacOS27OrLater
                         ? "macOS 27 提示「覆盖系统与 App 防护」属系统对该权限的统一免责声明。SubScreen 不读消息/照片/文件、不录音频、不联网，授权一次长期有效。"
                         : "请在「隐私与安全性 → 辅助功能」中打开 SubScreen 开关。仅用于移动窗口，不读隐私数据、不录音频、不联网，授权一次长期有效。")
                        .font(.system(size: 10.2))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(1.5)

                    HStack(spacing: 8) {
                        Button {
                            store.requestAccessibility()
                        } label: {
                            Text("立即授权")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3.5)
                                .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Color.accentColor))
                        }
                        .buttonStyle(.plain)

                        Button("稍后再说") {
                            store.dismissedPermissionCard = true
                        }
                        .font(.system(size: 10.5))
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)

                        Spacer()
                    }
                    .padding(.top, 1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.accentColor.opacity(0.08))
            }
        }
    }

    // MARK: - Spatial Minimap

    private var minimapSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("直接拖动窗口卡片 → 移入主屏")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(store.screens.count) 块屏幕")
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }

            DualScreenMinimap(store: store)
                .frame(minHeight: 138, idealHeight: 168, maxHeight: 280)
        }
    }

    // MARK: - Window List

    private var windowListSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.showAllWindows ? "全部窗口" : "副屏任务")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(store.showAllWindows ? "只看副屏" : "显示全部") {
                    store.showAllWindows.toggle()
                }
                .font(.system(size: 10.5, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)

            let items = store.displayedListWindows
            if items.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "checkmark.rectangle.stack")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(store.showAllWindows ? "没有检测到窗口" : "副屏目前没有打开的窗口")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(items) { win in
                            WindowRowView(
                                window: win,
                                onPull: { store.pullToMain(win) },
                                onFocus: { store.focusWindow(win) }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
                .frame(minHeight: 80, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            if let msg = store.lastActionMessage {
                Text(msg)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
            } else {
                Text("快捷键 ⌃⌥M 呼出/隐藏")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("刷新") {
                store.refresh()
                store.captureSnapshotsIfNeeded()
            }
            .font(.system(size: 10))
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.03))
    }
}

// MARK: - Dual-Screen Interactive Minimap

private struct DualScreenMinimap: View {
    @ObservedObject var store: WindowStore

    var body: some View {
        GeometryReader { geo in
            let layout = computeLayout(canvasSize: geo.size)
            ZStack(alignment: .topLeading) {
                // Background canvas plate
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                    )

                // Monitor rects
                ForEach(store.screens) { screen in
                    let rect = layout.toMini(screen.cgFrame)
                    let isTargetHover = store.hoveredTargetScreenID == screen.id && store.draggingWindowID != nil
                    let isPrimary = screen.id == store.primaryScreen?.id

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.black.opacity(0.55))

                        if store.previewEnabled, store.hasScreenRecording, let shot = store.snapshots[screen.id] {
                            Image(nsImage: shot)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: rect.width, height: rect.height)
                                .clipped()
                                .opacity(0.65)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        } else {
                            // Subtle architectural grid tint
                            Rectangle()
                                .fill(isPrimary ? Color.primary.opacity(0.05) : Color.accentColor.opacity(0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }

                        // Monitor label pill
                        HStack(spacing: 3) {
                            Circle()
                                .fill(isPrimary ? Color.green.opacity(0.9) : Color.accentColor)
                                .frame(width: 4.5, height: 4.5)
                            Text(isPrimary ? "MacBook" : screen.name)
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .padding(4)
                    }
                    .frame(width: max(20, rect.width), height: max(16, rect.height))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(
                                isTargetHover
                                    ? Color.green
                                    : (isPrimary ? Color.white.opacity(0.32) : Color.accentColor.opacity(0.7)),
                                lineWidth: isTargetHover ? 2 : 1
                            )
                    )
                    .position(x: rect.midX, y: rect.midY)
                }

                // Window cards (render back-to-front so frontmost stays on top)
                ForEach(store.windows.reversed()) { win in
                    let isDragging = store.draggingWindowID == win.id
                    let baseRect = layout.toMini(win.cgFrame)
                    let clampedW = max(24, baseRect.width)
                    let clampedH = max(16, baseRect.height)
                    let offset = isDragging ? store.dragTranslation : .zero

                    WindowCard(window: win, isDragging: isDragging)
                        .frame(width: clampedW, height: clampedH)
                        .position(x: baseRect.midX + offset.width, y: baseRect.midY + offset.height)
                        .zIndex(isDragging ? 1000 : Double(1000 - win.zIndex))
                        .onTapGesture {
                            store.focusWindow(win)
                        }
                        .gesture(
                            DragGesture(minimumDistance: 3)
                                .onChanged { value in
                                    store.draggingWindowID = win.id
                                    store.dragTranslation = value.translation
                                    let newCenterMini = CGPoint(
                                        x: baseRect.midX + value.translation.width,
                                        y: baseRect.midY + value.translation.height
                                    )
                                    let newCenterCG = layout.toCG(newCenterMini)
                                    store.hoveredTargetScreenID = ScreenGeometry.screen(
                                        containing: CGRect(x: newCenterCG.x - 1, y: newCenterCG.y - 1, width: 2, height: 2),
                                        in: store.screens
                                    )?.id
                                }
                                .onEnded { value in
                                    let newOriginMini = CGPoint(
                                        x: baseRect.minX + value.translation.width,
                                        y: baseRect.minY + value.translation.height
                                    )
                                    let newOriginCG = layout.toCG(newOriginMini)
                                    let dropRect = CGRect(origin: newOriginCG, size: win.cgFrame.size)
                                    let targetScreen = ScreenGeometry.screen(containing: dropRect, in: store.screens)
                                    store.moveWindow(win, toTopLeft: newOriginCG, clampToScreen: targetScreen, focus: true)

                                    store.draggingWindowID = nil
                                    store.dragTranslation = .zero
                                    store.hoveredTargetScreenID = nil
                                }
                        )
                }
            }
        }
    }

    private func computeLayout(canvasSize: CGSize) -> MinimapLayout {
        let padding: CGFloat = 12
        guard let first = store.screens.first else {
            return MinimapLayout(union: CGRect(x: 0, y: 0, width: 1, height: 1), scale: 1, offset: .zero)
        }
        let union = store.screens.dropFirst().reduce(first.cgFrame) { $0.union($1.cgFrame) }
        let availW = max(40, canvasSize.width - padding * 2)
        let availH = max(40, canvasSize.height - padding * 2)
        let scale = min(availW / max(1, union.width), availH / max(1, union.height))
        let drawnW = union.width * scale
        let drawnH = union.height * scale
        let offset = CGPoint(
            x: (canvasSize.width - drawnW) / 2,
            y: (canvasSize.height - drawnH) / 2
        )
        return MinimapLayout(union: union, scale: scale, offset: offset)
    }
}

private struct MinimapLayout {
    let union: CGRect
    let scale: CGFloat
    let offset: CGPoint

    func toMini(_ cgRect: CGRect) -> CGRect {
        CGRect(
            x: offset.x + (cgRect.minX - union.minX) * scale,
            y: offset.y + (cgRect.minY - union.minY) * scale,
            width: cgRect.width * scale,
            height: cgRect.height * scale
        )
    }

    func toCG(_ miniPoint: CGPoint) -> CGPoint {
        CGPoint(
            x: union.minX + (miniPoint.x - offset.x) / scale,
            y: union.minY + (miniPoint.y - offset.y) / scale
        )
    }
}

private struct WindowCard: View {
    let window: WindowInfo
    let isDragging: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(
                    isDragging
                        ? Color.accentColor.opacity(0.45)
                        : (window.isOnExternal ? Color.accentColor.opacity(0.28) : Color.white.opacity(0.18))
                )
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(
                    isDragging
                        ? Color.white
                        : (window.isOnExternal ? Color.accentColor.opacity(0.95) : Color.white.opacity(0.55)),
                    lineWidth: isDragging ? 1.5 : 0.85
                )

            HStack(spacing: 2) {
                if let icon = window.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 11, height: 11)
                }
                Text(window.appName)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            }
            .padding(.horizontal, 3)
        }
        .shadow(color: isDragging ? Color.black.opacity(0.35) : .clear, radius: 6, y: 3)
        .help("\(window.appName)\n\(window.title)\n拖动移到其他屏幕，单击聚焦")
    }
}

// MARK: - List Row

private struct WindowRowView: View {
    let window: WindowInfo
    let onPull: () -> Void
    let onFocus: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let icon = window.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 18, height: 18)
            } else {
                Image(systemName: "macwindow")
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(window.appName)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                if !window.title.isEmpty && window.title != window.appName {
                    Text(window.title)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onFocus)

            Spacer()

            if window.isOnExternal {
                Button(action: onPull) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.left")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("拉回主屏")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                    )
                }
                .buttonStyle(.plain)
            } else {
                Text("主屏")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }
}

// MARK: - Vibrancy Helper

private struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
