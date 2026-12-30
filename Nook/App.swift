import AppKit
import SwiftUI

final class RoomPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main
@MainActor
final class NookApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let controls = Controls()
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private(set) lazy var room = RoomView()
    private lazy var panel = RoomPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: true)
    private var outsideMonitor: Any?
    private var systemAsleep = false
    private var screensAsleep = false

    static func main() {
        let app = NSApplication.shared
        let delegate = NookApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        let icon = NSImage(systemSymbolName: "house", accessibilityDescription: "Nook")
        icon?.isTemplate = true
        button.image = icon
        button.toolTip = "Nook"
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            center.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        if CommandLine.arguments.contains("--show") { show() }
    }

    private func preparePanel() {
        panel.title = "Nook"
        panel.delegate = self
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.animationBehavior = .none
        room.controls = controls
        controls.refresh = { [weak room] in try room?.refresh($0) }
        controls.highlight = { [weak room] in room?.highlight($0) }
        room.onFailure = { [weak controls] in controls?.problem = $0 }
        controls.applySize = { [weak self] in self?.reposition() }
        controls.applyRate = { [weak self] in
            guard let self else { return }
            self.room.preferredFramesPerSecond = self.controls.fps
        }
        let host = NSHostingView(rootView: PanelContent(controls: controls, room: room))
        host.sizingOptions = []
        host.wantsLayer = true
        host.layer?.cornerRadius = 20
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        panel.contentView = host
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    @objc func toggle() {
        if controls.visible { hide() } else { show() }
    }

    func show() {
        guard !controls.visible else { return }
        if panel.delegate == nil { preparePanel() }
        controls.problem = nil
        controls.visible = true
        reposition()
        panel.makeKeyAndOrderFront(nil)
        syncRenderer()
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in
            self?.dismissIfTransient(at: NSEvent.mouseLocation)
        }
    }

    // A nonactivating panel can lose key status without our app deactivating.
    // The global mouse monitor also covers clicks that never change the key window.
    func windowDidResignKey(_ notification: Notification) {
        dismissIfTransient(at: NSEvent.mouseLocation)
    }

    func dismissIfTransient(at point: NSPoint) {
        // The system location prompt can take focus before returning a fix.
        guard controls.visible, !controls.pinned, !controls.environment.weather.locating else { return }
        // The status button owns its own mouse-up toggle.
        if item.button?.window?.frame.contains(point) == true { return }
        hide()
    }

    func hide() {
        guard controls.visible else { return }
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
        outsideMonitor = nil
        room.cancelDrag()
        controls.visible = false
        syncRenderer()
        panel.orderOut(nil)
    }

    @objc private func reposition() {
        guard controls.visible, let anchor = item.button?.window, let screen = anchor.screen ?? NSScreen.main else { return }
        let size = CGSize(width: controls.side, height: controls.side)
        panel.setFrame(PanelPlacement.frame(anchor: anchor.frame, visible: screen.visibleFrame, size: size),
                       display: true)
    }

    @objc private func powerChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: systemAsleep = true
        case NSWorkspace.didWakeNotification: systemAsleep = false
        case NSWorkspace.screensDidSleepNotification: screensAsleep = true
        case NSWorkspace.screensDidWakeNotification: screensAsleep = false
        default: return
        }
        syncRenderer()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { syncRenderer() }

    private func syncRenderer() {
        guard controls.visible || panel.delegate != nil else { return }
        room.setRunning(controls.visible && !systemAsleep && !screensAsleep && panel.occlusionState.contains(.visible))
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }

    @objc private func togglePin() {
        controls.pinned.toggle()
        if controls.pinned { show() }
    }

    private func showMenu() {
        guard let button = item.button else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: controls.visible ? "Hide Nook" : "Show Nook",
                     action: #selector(toggle), keyEquivalent: "").target = self
        let pin = menu.addItem(withTitle: "Pin Window", action: #selector(togglePin), keyEquivalent: "")
        pin.state = controls.pinned ? .on : .off
        pin.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Nook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
    }
}
