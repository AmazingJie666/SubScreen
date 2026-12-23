import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: NSPanel!
    private let store = WindowStore()
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var savedExpandedFrame: NSRect?
    private let collapsedSize = NSSize(width: 196, height: 38)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusBar()
        setupPanel()
        registerGlobalHotKey()

        store.onPinChanged = { [weak self] pinned in
            self?.panel?.level = pinned ? .floating : .normal
        }
        store.onCollapseChanged = { [weak self] collapsed in
            self?.applyCollapseState(collapsed)
        }

        // Show immediately on first launch so user sees it right away on the MacBook main screen
        showPanel()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stopMonitoring()
        if let hk = hotKeyRef { UnregisterEventHotKey(hk) }
        if let eh = eventHandlerRef { RemoveEventHandler(eh) }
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
        let rootView = SubScreenView(store: store)
        let hosting = NSHostingController(rootView: rootView)

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 390),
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
        p.minSize = NSSize(width: 380, height: 330)
        p.contentViewController = hosting
        p.isReleasedWhenClosed = false
        p.delegate = self

        // Place neatly in bottom-right area of MacBook built-in screen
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
            p.minSize = collapsedSize
            p.styleMask = [.borderless, .nonactivatingPanel]
            p.isMovableByWindowBackground = true
            p.hasShadow = true
            p.level = store.isPinned ? .floating : .normal
            p.backgroundColor = .clear
            p.isOpaque = false
            let newFrame = NSRect(
                x: anchorTopRight.x - collapsedSize.width,
                y: anchorTopRight.y - collapsedSize.height,
                width: collapsedSize.width,
                height: collapsedSize.height
            )
            p.setFrame(newFrame, display: true, animate: true)
            p.contentView?.wantsLayer = true
            p.contentView?.layer?.cornerRadius = 19
            p.contentView?.layer?.masksToBounds = true
            p.contentView?.layer?.borderWidth = 0.75
            p.contentView?.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        } else {
            let anchorTopRight = NSPoint(x: p.frame.maxX, y: p.frame.maxY)
            let restoreSize = savedExpandedFrame?.size ?? NSSize(width: 420, height: 390)
            p.contentView?.layer?.cornerRadius = 0
            p.contentView?.layer?.borderWidth = 0
            p.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            p.title = "副屏小窗"
            p.titleVisibility = .visible
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = false
            p.minSize = NSSize(width: 380, height: 330)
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
        let menu = NSMenu()
        menu.addItem(withTitle: panel.isVisible ? "隐藏副屏小窗 (⌃⌥M)" : "显示副屏小窗 (⌃⌥M)", action: #selector(togglePanel), keyEquivalent: "")
        menu.addItem(withTitle: store.isCollapsed ? "展开面板" : "折叠为迷你胶囊", action: #selector(toggleCollapseAction), keyEquivalent: "")
        menu.addItem(withTitle: "全部拉回主屏", action: #selector(pullAllAction), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "退出", action: #selector(quitAction), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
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

    private func showPanel() {
        store.startMonitoring()
        panel.level = store.isPinned ? .floating : .normal
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func pullAllAction() {
        store.refresh()
        store.pullAllToMain()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Global Hotkey (⌃⌥M)

    private func registerGlobalHotKey() {
        let hotKeyID = EventHotKeyID(signature: OSType(0x53425343), id: 1) // 'SBSC'
        let modifiers = UInt32(controlKey | optionKey)
        let keyCode = UInt32(kVK_ANSI_M)

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let ptr = userData else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(ptr).takeUnretainedValue()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    delegate.togglePanel()
                }
            }
            return noErr
        }, 1, &spec, selfPtr, &eventHandlerRef)

        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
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
