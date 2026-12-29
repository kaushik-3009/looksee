import AppKit

/// AppKit entry point for Looksee.
///
/// The app runs as an accessory (menu bar only) app. It owns a status item and
/// a custom borderless panel for the mirror, so it does not use SwiftUI's `App`
/// scene lifecycle.
@main
enum LookseeMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
