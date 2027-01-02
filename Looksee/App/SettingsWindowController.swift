import AppKit
import SwiftUI

/// Hosts the SwiftUI settings view in a standard macOS window.
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    /// Called after the window closes so the owner can release the controller and its view tree.
    var onClose: (() -> Void)?

    init(settings: AppSettings, camera: CameraController, mic: MicrophoneMonitor, actions: SettingsActions) {
        let root = SettingsView(settings: settings, camera: camera, mic: mic, actions: actions)
        let hosting = NSHostingController(rootView: root)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 580),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Looksee Settings"
        window.contentViewController = hosting
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 740, height: 540)
        window.tabbingMode = .disallowed
        window.center()
        window.setFrameAutosaveName("LookseeSettingsWindow")

        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}
