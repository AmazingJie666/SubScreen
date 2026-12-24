import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: NSPanel!
    private let store = WindowStore()
    private let blackout = BlackoutManager()
    private var hotKeyToggleRef: EventHotKeyRef?
    private var hotKeyBlackoutRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var savedExpandedFrame: NSRect?
    private let collapsedSize = NSSize(width: 214, height: 38)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupBlackoutSafety()
        setupStatusBar()
        setupPanel()
        registerGlobalHotKeys()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        store.onPinChanged = { [weak self] pinned in
            self?.panel?.level = pinned ? .floating : .normal
        }
        store.onCollapseChanged = { [weak self] collapsed in
            self?.applyCollapseState(collapsed)
        }

        showPanel()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Always restore any blacked-out display & brightness on quit
        blackout.restoreAll()
        store.stopMonitoring()
        NotificationCenter.default.removeObserver(self)
        if let hk = hotKeyToggleRef { UnregisterEventHotKey(hk) }
        if let hk = hotKeyBlackoutRef { UnregisterEventHotKey(hk) }
        if let eh = eventHandlerRef { RemoveEventHandler(eh) }
    }

    private func setupBlackoutSafety() {
        blackout.onBeforeBlackout = { [weak self] targetScreen, fallbackLit in
            guard let self, let panel = self.panel, let fallback = fallbackLit else { return }
            let panelCenterCG = ScreenGeometry.appKitToCG(panel.frame)
            if targetScreen.cgFrame.contains(CGPoint(x: panelCenterCG.midX, y: panelCenterCG.midY)) {
                // Move SubScreen's control panel onto a remaining lit display before covering
                let targetAppKit = ScreenGeometry.cgToAppKit(fallback.cgVisibleFrame)
                let newX = targetAppKit.maxX - panel.frame.width - 24
                let newY = targetAppKit.maxY - panel.frame.height - 28
                panel.setFrameOrigin(NSPoint(x: newX, y: newY))
            }
        }
    }

    @objc private func screensDidChange() {
        store.refresh()
        blackout.reconcileScreens(store.screens)
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "副屏小窗")
            button.image?.isTemplate = true
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.target = self
        }
    }

    private func setupPanel() {
        let rootView = SubScreenView(store: store, blackout: blackout)
        let hosting = NSHostingController(rootView: rootView)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 420),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        p.title = "副屏小窗"
        p.titleVisibility = .visible
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = false
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.minSize = NSSize(width: 420, height: 350)
        p.contentViewController = hosting
        p.isReleasedWhenClosed = false
        p.delegate = self

        let builtIn = NSScreen.screens.first(where: { screen in
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                return CGDisplayIsBuiltin(CGDirectDisplayID(num.uint32Value)) != 0
            }
            return false
        }) ?? NSScreen.main ?? NSScreen.screens.first

        if let s = builtIn {
            let vis = s.visibleFrame
            let x = vis.maxX - p.frame.width - 24
            let y = vis.maxY - p.frame.height - 28
            p.setFrameOrigin(NSPoint(x: x, y: y))
        }

        self.panel = p
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePanel()
        }
    }

    private func applyCollapseState(_ collapsed: Bool) {
        guard let p = panel else { return }
        if collapsed {
            savedExpandedFrame = p.frame
            let anchorTopRight = NSPoint(x: p.frame.maxX, y: p.frame.maxY)
            let pillWidth: CGFloat = blackout.blackedOutIDs.isEmpty ? 214 : 234
            let size = NSSize(width: pillWidth, height: collapsedSize.height)
            p.minSize = size
            p.styleMask = [.borderless, .nonactivatingPanel]
            p.isMovableByWindowBackground = true
            p.hasShadow = true
            p.level = store.isPinned ? .floating : .normal
            p.backgroundColor = .clear
            p.isOpaque = false
            let newFrame = NSRect(
                x: anchorTopRight.x - size.width,
                y: anchorTopRight.y - size.height,
                width: size.width,
                height: size.height
            )
            p.setFrame(newFrame, display: true, animate: true)
            p.contentView?.wantsLayer = true
            p.contentView?.layer?.cornerRadius = 19
            p.contentView?.layer?.masksToBounds = true
            p.contentView?.layer?.borderWidth = 0.75
            p.contentView?.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        } else {
            let anchorTopRight = NSPoint(x: p.frame.maxX, y: p.frame.maxY)
            let restoreSize = savedExpandedFrame?.size ?? NSSize(width: 440, height: 420)
            p.contentView?.layer?.cornerRadius = 0
            p.contentView?.layer?.borderWidth = 0
            p.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            p.title = "副屏小窗"
            p.titleVisibility = .visible
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = false
            p.minSize = NSSize(width: 420, height: 350)
            p.level = store.isPinned ? .floating : .normal
            p.isOpaque = true
            var newFrame = NSRect(
                x: anchorTopRight.x - restoreSize.width,
                y: anchorTopRight.y - restoreSize.height,
                width: restoreSize.width,
                height: restoreSize.height
            )
            if let vis = p.screen?.visibleFrame {
                newFrame.origin.x = min(max(newFrame.origin.x, vis.minX), max(vis.minX, vis.maxX - newFrame.width))
                newFrame.origin.y = min(max(newFrame.origin.y, vis.minY), max(vis.minY, vis.maxY - newFrame.height))
            }
            p.setFrame(newFrame, display: true, animate: true)
            store.captureSnapshotsIfNeeded()
        }
    }

    private func showContextMenu() {
        store.refresh()
        let menu = NSMenu()
        menu.addItem(withTitle: panel.isVisible ? "隐藏副屏小窗 (⌃⌥M)" : "显示副屏小窗 (⌃⌥M)", action: #selector(togglePanel), keyEquivalent: "")
        menu.addItem(withTitle: store.isCollapsed ? "展开面板" : "折叠为迷你胶囊", action: #selector(toggleCollapseAction), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())

        if store.screens.count == 2 {
            let item = NSMenuItem(
                title: "互换 \(store.screens[0].shortName) ↔ \(store.screens[1].shortName) 窗口",
                action: #selector(swapFirstTwoAction),
                keyEquivalent: ""
            )
            item.target = self
            menu.addItem(item)
        }

        // Screen blackout submenu
        let blackoutMenu = NSMenu()
        for screen in store.screens {
            let isOff = blackout.isBlackedOut(screen.id)
            let item = NSMenuItem(
                title: isOff ? "恢复「\(screen.name)」亮屏" : "黑屏「\(screen.name)」",
                action: #selector(toggleScreenBlackoutMenuItem(_:)),
                keyEquivalent: ""
            )
            item.tag = Int(screen.id)
            item.target = self
            item.isEnabled = blackout.canBlackOut(screen, allScreens: store.screens)
            blackoutMenu.addItem(item)
        }
        if !blackout.blackedOutIDs.isEmpty {
            blackoutMenu.addItem(NSMenuItem.separator())
            let restoreItem = NSMenuItem(title: "全部恢复亮屏 (⌃⌥B)", action: #selector(restoreAllScreensAction), keyEquivalent: "")
            restoreItem.target = self
            blackoutMenu.addItem(restoreItem)
        }
        let blackoutParent = NSMenuItem(title: "屏幕黑屏控制", action: nil, keyEquivalent: "")
        blackoutParent.submenu = blackoutMenu
        menu.addItem(blackoutParent)

        menu.addItem(withTitle: "全部副屏窗口拉回主屏", action: #selector(pullAllAction), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "退出", action: #selector(quitAction), keyEquivalent: "q")
        menu.items.forEach { if $0.action != nil && $0.target == nil { $0.target = self } }
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleCollapseAction() {
        if !panel.isVisible {
            showPanel()
        }
        store.isCollapsed.toggle()
    }

    @objc func togglePanel() {
        if panel.isVisible && !panel.isMiniaturized {
            panel.orderOut(nil)
            store.stopMonitoring()
        } else {
            if panel.isMiniaturized {
                panel.deminiaturize(nil)
            }
            showPanel()
        }
    }

    @objc func toggleBlackoutHotKey() {
        store.refresh()
        if !blackout.blackedOutIDs.isEmpty {
            blackout.restoreAll()
            store.showToast("已恢复全部屏幕亮屏")
        } else if store.screens.count > 1,
                  let builtIn = store.screens.first(where: { $0.isBuiltIn }) ?? store.screens.first {
            let res = blackout.blackout(builtIn, allScreens: store.screens)
            store.showToast(res.message)
        } else {
            store.showToast("需接入外接显示器才能黑屏主屏")
        }
    }

    private func showPanel() {
        store.startMonitoring()
        panel.level = store.isPinned ? .floating : .normal
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func swapFirstTwoAction() {
        store.refresh()
        guard store.screens.count >= 2 else { return }
        store.swapScreens(store.screens[0], store.screens[1])
    }

    @objc private func toggleScreenBlackoutMenuItem(_ sender: NSMenuItem) {
        store.refresh()
        let id = CGDirectDisplayID(sender.tag)
        if let screen = store.screen(for: id) {
            let res = blackout.toggle(screen, allScreens: store.screens)
            store.showToast(res.message)
        }
    }

    @objc private func restoreAllScreensAction() {
        blackout.restoreAll()
        store.showToast("已恢复全部屏幕亮屏")
    }

    @objc private func pullAllAction() {
        store.refresh()
        store.pullAllToMain()
    }

    @objc private func quitAction() {
        blackout.restoreAll()
        NSApp.terminate(nil)
    }

    // MARK: - Global Hotkeys (⌃⌥M toggle panel, ⌃⌥B toggle blackout / wake all)

    private func registerGlobalHotKeys() {
        let modifiers = UInt32(controlKey | optionKey)
        let toggleID = EventHotKeyID(signature: OSType(0x53425343), id: 1)   // 'SBSC' 1 -> ⌃⌥M
        let blackoutID = EventHotKeyID(signature: OSType(0x53425343), id: 2) // 'SBSC' 2 -> ⌃⌥B

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let ptr = userData, let event else { return noErr }
            var hkID = EventHotKeyID()
            GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            let delegate = Unmanaged<AppDelegate>.fromOpaque(ptr).takeUnretainedValue()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if hkID.id == 2 {
                        delegate.toggleBlackoutHotKey()
                    } else {
                        delegate.togglePanel()
                    }
                }
            }
            return noErr
        }, 1, &spec, selfPtr, &eventHandlerRef)

        RegisterEventHotKey(UInt32(kVK_ANSI_M), modifiers, toggleID, GetApplicationEventTarget(), 0, &hotKeyToggleRef)
        RegisterEventHotKey(UInt32(kVK_ANSI_B), modifiers, blackoutID, GetApplicationEventTarget(), 0, &hotKeyBlackoutRef)
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        store.stopMonitoring()
    }
}

@main
struct SubScreenMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
