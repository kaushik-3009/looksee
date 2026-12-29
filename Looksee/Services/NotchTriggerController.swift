import AppKit

/// Covers the empty menu bar strip behind a MacBook notch and turns clicks into a mirror toggle.
final class NotchTriggerController {
    var onTrigger: (() -> Void)?

    private var enabled = false
    private var window: NotchTriggerPanel?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        window?.orderOut(nil)
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        refresh()
    }

    /// Rebuilds the invisible trigger window after display changes.
    func refresh() {
        window?.orderOut(nil)
        window = nil

        guard enabled,
              let screen = NSScreen.screenWithNotch,
              let rect = Self.triggerRect(for: screen) else { return }

        let panel = NotchTriggerPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let triggerView = NotchTriggerView(frame: NSRect(origin: .zero, size: rect.size))
        triggerView.onClick = { [weak self] in
            self?.onTrigger?()
        }
        panel.contentView = triggerView
        panel.orderFrontRegardless()
        window = panel
    }

    /// The trigger covers the menu bar strip where the notch sits.
    static func triggerRect(for screen: NSScreen) -> NSRect? {
        guard screen.safeAreaInsets.top > 0,
              let leftArea = screen.auxiliaryTopLeftArea,
              let rightArea = screen.auxiliaryTopRightArea else { return nil }

        let minX = leftArea.maxX
        let maxX = rightArea.minX
        let width = maxX - minX
        guard width > 40 else { return nil }

        let menuBarHeight = screen.safeAreaInsets.top
        return NSRect(
            x: minX,
            y: screen.frame.maxY - menuBarHeight + 1,
            width: width,
            height: max(menuBarHeight - 2, 18)
        )
    }
}

private final class NotchTriggerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class NotchTriggerView: NSView {
    var onClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
