import AppKit
import SwiftUI

struct SubScreenView: View {
    @ObservedObject var store: WindowStore
    @ObservedObject var blackout: BlackoutManager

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

    // MARK: - Collapsed Mini Pill

    private var collapsedPillView: some View {
        let hasBlackout = !blackout.blackedOutIDs.isEmpty
        return HStack(spacing: 7) {
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 8, height: 6)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(hasBlackout ? Color.indigo : Color.accentColor)
                    .frame(width: 8, height: 6)
            }

            let extCount = store.externalWindows.count
            Text(hasBlackout ? "已黑屏 \(blackout.blackedOutIDs.count)" : (extCount > 0 ? "副屏 \(extCount)" : "副屏空"))
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(hasBlackout ? Color.indigo : (extCount > 0 ? Color.primary : Color.secondary))

            Spacer(minLength: 4)

            if hasBlackout {
                Button {
                    blackout.restoreAll()
                    store.showToast("已恢复全部屏幕亮屏")
                } label: {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("恢复所有屏幕亮屏 (⌃⌥B)")
            }

            if store.screens.count == 2 {
                Button {
                    store.swapScreens(store.screens[0], store.screens[1])
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("一键互换两屏窗口")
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
        .frame(width: hasBlackout ? 234 : 214, height: 38)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            store.isCollapsed = false
        }
    }

    // MARK: - Expanded View

    private var expandedView: some View {
        VStack(spacing: 0) {
            headerBar
                .layoutPriority(2)
            Divider().opacity(0.25)

            if !store.hasAccessibility {
                permissionBanner
                    .layoutPriority(2)
                Divider().opacity(0.2)
            }

            minimapSection
                .padding(.horizontal, 14)
                .padding(.top, 11)
                .padding(.bottom, 9)
                .layoutPriority(2)

            Divider().opacity(0.2)

            windowListSection
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            footerBar
                .layoutPriority(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 7) {
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.primary.opacity(0.85))
                    .frame(width: 9, height: 7)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor)
                    .frame(width: 9, height: 7)
            }
            .padding(.trailing, 1)

            Text("副屏小窗")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            let extCount = store.externalWindows.count
            Text(extCount > 0 ? "副屏 \(extCount)" : "副屏空")
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(extCount > 0 ? Color.white : Color.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(extCount > 0 ? Color.accentColor : Color.primary.opacity(0.08))
                )

            Spacer()

            // Screen Blackout popover button
            let hasBlackout = !blackout.blackedOutIDs.isEmpty
            Button {
                store.showBlackoutPopover.toggle()
            } label: {
                Image(systemName: hasBlackout ? "moon.fill" : "moon")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hasBlackout ? Color.indigo : Color.secondary)
                    .frame(width: 24, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(hasBlackout ? Color.indigo.opacity(0.16) : Color.clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(hasBlackout ? "屏幕黑屏控制（已有屏幕黑屏，点击管理 / 恢复）" : "选择某块屏幕黑屏省电 (⌃⌥B)")
            .popover(isPresented: $store.showBlackoutPopover, arrowEdge: .bottom) {
                BlackoutPopoverView(store: store, blackout: blackout)
            }

            // Live preview toggle (opt-in)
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

            // Per-screen corner launcher toggle
            Button {
                store.showEdgeLaunchers.toggle()
                store.showToast(store.showEdgeLaunchers ? "已开启每屏右上角启动角标" : "已隐藏每屏右上角启动角标")
            } label: {
                Image(systemName: store.showEdgeLaunchers ? "rectangle.badge.plus" : "rectangle")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(store.showEdgeLaunchers ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(store.showEdgeLaunchers ? "已开启：每块屏幕右上角显示不遮挡启动角标（点击关闭）" : "在每块屏幕右上角显示轻量启动角标")

            // Swap windows button
            swapButton
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private var swapButton: some View {
        if store.screens.count == 2 {
            let a = store.screens[0]
            let b = store.screens[1]
            Button {
                store.swapScreens(a, b)
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .bold))
                    Text("互换")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor)
                )
            }
            .buttonStyle(.plain)
            .help("一键互换「\(a.shortName)」与「\(b.shortName)」上的全部窗口（保留相对位置）")
        } else if store.screens.count > 2 {
            Menu {
                ForEach(0..<store.screens.count, id: \.self) { i in
                    ForEach((i + 1)..<store.screens.count, id: \.self) { j in
                        let a = store.screens[i]
                        let b = store.screens[j]
                        Button("互换 \(a.shortName) ↔ \(b.shortName)") {
                            store.swapScreens(a, b)
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .bold))
                    Text("互换")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("选择两块屏幕互换全部窗口")
        }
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
                Text("直接拖动窗口卡片 → 移入目标屏幕")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if !blackout.blackedOutIDs.isEmpty {
                    Button {
                        blackout.restoreAll()
                        store.showToast("已恢复全部屏幕亮屏")
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 9.5))
                            Text("恢复亮屏")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("\(store.screens.count) 块屏幕")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
            }

            DualScreenMinimap(store: store, blackout: blackout)
                .frame(height: 158)
        }
    }

    // MARK: - Window List with Screen Filter + Move All to Target

    private var windowListSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                // Segmented screen filter pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        filterPill(title: "全部 \(store.windows.count)", isSelected: store.selectedScreenFilter == nil) {
                            store.selectedScreenFilter = nil
                        }
                        ForEach(store.screens) { s in
                            let count = store.windows.filter { $0.screenID == s.id }.count
                            filterPill(title: "\(s.shortName) \(count)", isSelected: store.selectedScreenFilter == s.id) {
                                store.selectedScreenFilter = s.id
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                // Batch move button when filtering a specific screen with other displays available
                if let srcID = store.selectedScreenFilter,
                   let src = store.screen(for: srcID) {
                    let targets = store.otherScreens(excluding: srcID)
                    let srcCount = store.windows.filter { $0.screenID == srcID }.count
                    if srcCount > 0 && targets.count == 1, let target = targets.first {
                        Button {
                            store.moveAll(from: src, to: target)
                        } label: {
                            Text("全移至 \(target.shortName)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    } else if srcCount > 0 && targets.count > 1 {
                        Menu("全移至 ▾") {
                            ForEach(targets) { t in
                                Button(t.name) {
                                    store.moveAll(from: src, to: t)
                                }
                            }
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                } else if store.externalWindows.count > 0, let main = store.primaryScreen {
                    Button {
                        store.pullAllToMain()
                    } label: {
                        Text("副屏全回")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .help("将副屏全部窗口移回 \(main.shortName)")
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)

            let items = store.displayedListWindows
            if items.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "checkmark.rectangle.stack")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("当前筛选下没有窗口")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 80, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(items) { win in
                            WindowRowView(
                                window: win,
                                sourceScreen: store.screen(for: win.screenID),
                                targetScreens: store.otherScreens(excluding: win.screenID),
                                onMoveTo: { target in
                                    store.moveWindow(win, toScreen: target, preserveRelative: true, focus: true, showResultToast: true)
                                },
                                onFocus: { store.focusWindow(win) }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
                .frame(minHeight: 110, maxHeight: .infinity)
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Color.white : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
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
                Text("⌃⌥M 小窗 · ⌃⌥B 黑屏/亮屏")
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

// MARK: - Blackout Popover

private struct BlackoutPopoverView: View {
    @ObservedObject var store: WindowStore
    @ObservedObject var blackout: BlackoutManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.indigo)
                Text("屏幕黑屏控制")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }

            if store.screens.count <= 1 {
                Text("仅检测到 1 块屏幕。为防锁死，接入外接显示器后才能黑屏其中一块。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 6) {
                    ForEach(store.screens) { screen in
                        let isOff = blackout.isBlackedOut(screen.id)
                        let canToggle = blackout.canBlackOut(screen, allScreens: store.screens)
                        let hwDim = blackout.supportsHardwareBrightness(screen.id)

                        HStack(spacing: 8) {
                            Image(systemName: isOff ? "moon.fill" : (screen.isBuiltIn ? "laptopcomputer" : "display"))
                                .font(.system(size: 13))
                                .foregroundStyle(isOff ? Color.indigo : Color.primary.opacity(0.85))
                                .frame(width: 20)

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(screen.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(screen.resolutionLabel)
                                        .font(.system(size: 9.5))
                                        .monospacedDigit()
                                        .foregroundStyle(.tertiary)
                                    Text(hwDim ? "背光归零" : "纯黑遮罩")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundStyle(hwDim ? Color.green : Color.secondary)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 0.5)
                                        .background(
                                            Capsule().fill((hwDim ? Color.green : Color.primary).opacity(0.12))
                                        )
                                }
                            }

                            Spacer()

                            Button {
                                let res = blackout.toggle(screen, allScreens: store.screens)
                                store.showToast(res.message)
                            } label: {
                                Text(isOff ? "恢复亮屏" : "黑屏")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isOff ? Color.white : (canToggle ? Color.indigo : Color.secondary))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isOff ? Color.orange : (canToggle ? Color.indigo.opacity(0.15) : Color.primary.opacity(0.06)))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(!canToggle)
                            .help(canToggle ? "" : "至少需保留 1 块屏幕点亮")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                    }
                }
            }

            Divider().opacity(0.25)

            HStack {
                Text("⌃⌥B 或双击黑屏区域可立即唤醒")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                Spacer()
                if !blackout.blackedOutIDs.isEmpty {
                    Button("全部恢复") {
                        blackout.restoreAll()
                        store.showToast("已恢复全部屏幕亮屏")
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(.orange)
                }
            }
        }
        .padding(12)
        .frame(width: 280)
    }
}

// MARK: - Dual-Screen Interactive Minimap

private struct DualScreenMinimap: View {
    @ObservedObject var store: WindowStore
    @ObservedObject var blackout: BlackoutManager

    var body: some View {
        GeometryReader { geo in
            let layout = computeLayout(canvasSize: geo.size)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                    )

                ForEach(store.screens) { screen in
                    let rect = layout.toMini(screen.cgFrame)
                    let isTargetHover = store.hoveredTargetScreenID == screen.id && store.draggingWindowID != nil
                    let isPrimary = screen.id == store.primaryScreen?.id
                    let isOff = blackout.isBlackedOut(screen.id)

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isOff ? Color.black : (isPrimary ? Color(red: 0.11, green: 0.13, blue: 0.17) : Color(red: 0.06, green: 0.14, blue: 0.25)))

                        if !isOff, store.previewEnabled, store.hasScreenRecording, let shot = store.snapshots[screen.id] {
                            Image(nsImage: shot)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: rect.width, height: rect.height)
                                .clipped()
                                .opacity(0.65)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }

                        // Monitor label pill pinned neatly in bottom-left so it never collides with top window bars
                        VStack {
                            Spacer()
                            HStack {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(isOff ? Color.indigo : (isPrimary ? Color.green.opacity(0.95) : Color.accentColor))
                                        .frame(width: 4.5, height: 4.5)
                                    Text(isOff ? "\(screen.shortName) · 黑屏" : screen.shortName)
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(isOff ? 0.78 : 0.95))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(0.62)))
                                Spacer()
                            }
                        }
                        .padding(4)
                    }
                    .frame(width: max(20, rect.width), height: max(16, rect.height))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isTargetHover
                                    ? Color.green
                                    : (isOff ? Color.indigo.opacity(0.85) : (isPrimary ? Color.white.opacity(0.35) : Color.accentColor.opacity(0.82))),
                                lineWidth: isTargetHover ? 2 : 1
                            )
                    )
                    .position(x: rect.midX, y: rect.midY)
                }

                ForEach(store.windows.reversed()) { win in
                    let isDragging = store.draggingWindowID == win.id
                    let baseRect = layout.toMini(win.cgFrame)
                    let clampedW = max(24, baseRect.width)
                    let clampedH = max(16, baseRect.height)
                    let offset = isDragging ? store.dragTranslation : .zero

                    WindowCard(window: win, isDragging: isDragging, compact: clampedH < 32)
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
                                    let newCenterMini = CGPoint(
                                        x: baseRect.midX + value.translation.width,
                                        y: baseRect.midY + value.translation.height
                                    )
                                    let newCenterCG = layout.toCG(newCenterMini)
                                    let targetScreen = ScreenGeometry.screen(
                                        containing: CGRect(x: newCenterCG.x - 1, y: newCenterCG.y - 1, width: 2, height: 2),
                                        in: store.screens
                                    )
                                    let newOriginMini = CGPoint(
                                        x: baseRect.minX + value.translation.width,
                                        y: baseRect.minY + value.translation.height
                                    )
                                    let newOriginCG = layout.toCG(newOriginMini)

                                    var preferredSize: CGSize? = nil
                                    if let target = targetScreen,
                                       target.id != win.screenID,
                                       let source = store.screen(for: win.screenID) {
                                        let scaleW = target.cgVisibleFrame.width / max(1, source.cgVisibleFrame.width)
                                        let scaleH = target.cgVisibleFrame.height / max(1, source.cgVisibleFrame.height)
                                        preferredSize = CGSize(
                                            width: min(max(240, win.cgFrame.width * scaleW), target.cgVisibleFrame.width),
                                            height: min(max(180, win.cgFrame.height * scaleH), target.cgVisibleFrame.height)
                                        )
                                    }

                                    let res = store.moveWindow(
                                        win,
                                        toTopLeft: newOriginCG,
                                        clampToScreen: targetScreen,
                                        preferredSize: preferredSize,
                                        focus: true,
                                        showErrorToast: true
                                    )
                                    if case .moved = res, let target = targetScreen, target.id != win.screenID {
                                        store.showToast("已将「\(win.appName)」移到 \(target.shortName)")
                                    }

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
    let compact: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(
                    isDragging
                        ? Color.accentColor.opacity(0.55)
                        : (window.isOnExternal ? Color.accentColor.opacity(0.34) : Color.white.opacity(0.22))
                )
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(
                    isDragging
                        ? Color.white
                        : (window.isOnExternal ? Color.accentColor.opacity(0.95) : Color.white.opacity(0.62)),
                    lineWidth: isDragging ? 1.5 : 0.85
                )

            HStack(spacing: 2.5) {
                if let icon = window.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 10, height: 10)
                }
                if !compact {
                    Text(window.appName)
                        .font(.system(size: 7.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 3.5)
            .padding(.vertical, 1.5)
            .background(
                Capsule().fill(Color.black.opacity(0.52))
            )
            .padding(3)
        }
        .clipped()
        .shadow(color: isDragging ? Color.black.opacity(0.38) : .clear, radius: 6, y: 3)
        .help("\(window.appName)\n\(window.title)\n拖动移到其他屏幕，单击聚焦")
    }
}

// MARK: - List Row with Explicit Target Screen Selection

private struct WindowRowView: View {
    let window: WindowInfo
    let sourceScreen: ScreenInfo?
    let targetScreens: [ScreenInfo]
    let onMoveTo: (ScreenInfo) -> Void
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
                HStack(spacing: 5) {
                    Text(window.appName)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                    if let s = sourceScreen {
                        Text(s.shortName)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(s.isBuiltIn ? Color.secondary : Color.accentColor)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 0.5)
                            .background(
                                Capsule().fill((s.isBuiltIn ? Color.primary : Color.accentColor).opacity(0.1))
                            )
                    }
                }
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

            if targetScreens.count == 1, let target = targetScreens.first {
                Button {
                    onMoveTo(target)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .bold))
                        Text(target.shortName)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.accentColor.opacity(0.85))
                    )
                }
                .buttonStyle(.plain)
                .help("移动到「\(target.name)」")
            } else if targetScreens.count > 1 {
                Menu {
                    ForEach(targetScreens) { target in
                        Button("移到 \(target.name)") {
                            onMoveTo(target)
                        }
                    }
                } label: {
                    Text("移至 ▾")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                        )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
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
