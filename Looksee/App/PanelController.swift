import AppKit
import SwiftUI
import Combine

final class MirrorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the camera panel. It handles the popover look, the resizable Smart Window,
/// dragging and detaching, outside-click dismissal, masks, and Snap editor sizing.
final class PanelController: NSObject, NSWindowDelegate {
    let panel: MirrorPanel

    /// Returns the screen rectangle of the menu bar icon and its screen, when available.
    var anchorProvider: (() -> (rect: NSRect, screen: NSScreen?)?)?
    /// The status item's window. Clicks there should toggle the panel, not count as an outside click.
    var statusWindowProvider: (() -> NSWindow?)?
    var onVisibilityChange: ((Bool) -> Void)?
    var onOpenSettings: (() -> Void)?

    private(set) var isVisible = false

    private let model: AppModel
    private let settings: AppSettings

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    /// Last non-circle Smart Window size. A circle always uses a square.
    private var smartSize = NSSize(width: 480, height: 320)

    private var dragStartFrame: NSRect?
    private var dragStartMouse: NSPoint?

    /// Frame to restore after the Snap editor closes. `nil` when not editing.
    private var preSnapFrame: NSRect?

    init(model: AppModel) {
        self.model = model
        self.settings = model.settings
        self.panel = MirrorPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        installRootView()
        observeSettings()
    }

    // MARK: - Setup

    private func configurePanel() {
        panel.delegate = self
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.animationBehavior = .utilityWindow
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.acceptsMouseMovedEvents = true
    }

    private func installRootView() {
        let actions = MirrorActions(
            closePanel: { [weak self] in self?.close() },
            openSettings: { [weak self] in self?.onOpenSettings?() },
            dragBegan: { [weak self] in self?.dragBegan() },
            dragMoved: { [weak self] in self?.dragMoved() },
            dragEnded: { [weak self] in self?.dragEnded() },
            toggleMic: { [weak self] in self?.model.settings.micCheckEnabled.toggle() },
            requestCamera: { [weak self] in self?.model.camera.start() },
            openPrivacySettings: { Self.openPrivacySettings(camera: true) }
        )
        let root = MirrorRootView(model: model, actions: actions)
        panel.contentViewController = NSHostingController(rootView: root)
    }

    private func observeSettings() {
        // @Published sends the new value before the stored property changes, so these
        // closures pass the new value explicitly instead of reading `settings` synchronously.
        model.$snapDraft
            .receive(on: RunLoop.main)
            .sink { [weak self] draft in self?.snapDraftChanged(isEditing: draft != nil) }
            .store(in: &cancellables)

        settings.$windowMask
            .dropFirst()
            .sink { [weak self] mask in self?.maskChanged(mask) }
            .store(in: &cancellables)

        settings.$lockAspectRatio
            .dropFirst()
            .sink { [weak self] enabled in self?.lockAspectChanged(enabled) }
            .store(in: &cancellables)

        settings.$keepInFront
            .dropFirst()
            .sink { [weak self] enabled in self?.applyLevel(keepInFront: enabled) }
            .store(in: &cancellables)
    }

    // MARK: - Show and close

    func toggle() {
        if isVisible {
            close()
        } else {
            show()
        }
    }

    func show() {
        guard !isVisible else { return }
        model.toast = nil
        removeMonitorsForFreshShow()

        if settings.windowMode == .popover {
            panel.styleMask = [.borderless]
            applyAspectRatio(mode: .popover, mask: settings.windowMask, lock: settings.lockAspectRatio)
            placePopover(mask: settings.windowMask)
        } else {
            panel.styleMask = [.borderless, .resizable]
            placeSmart()
            applyAspectRatio(mode: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio)
        }
        applyLevel(keepInFront: settings.keepInFront)

        isVisible = true
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        installMonitors()
        onVisibilityChange?(true)
    }

    func close() {
        guard isVisible else { return }

        removeMonitors()
        preSnapFrame = nil
        dragStartFrame = nil
        dragStartMouse = nil
        model.resetTransientState()

        let hasOtherMainWindow = NSApp.windows.contains { window in
            window !== panel && window.isVisible && window.canBecomeMain
        }

        isVisible = false
        panel.orderOut(nil)
        onVisibilityChange?(false)

        // Give focus back to the app the user was in before opening the mirror.
        // Never hide the app while another main window, such as Settings, is open.
        if !hasOtherMainWindow {
            NSApp.hide(nil)
        }
    }

    /// Closes only when the panel is in popover mode and no Snap is being edited.
    func closeIfPopover() {
        guard isVisible, settings.windowMode == .popover, model.snapDraft == nil else { return }
        close()
    }

    // MARK: - Placement

    private func popoverSize(mask: WindowMask) -> NSSize {
        mask == .circle ? NSSize(width: 420, height: 420) : NSSize(width: 420, height: 300)
    }

    private func smartSize(for mask: WindowMask) -> NSSize {
        if mask == .circle {
            let side = min(max(smartSize.width, 280), 600)
            return NSSize(width: side, height: side)
        }
        return smartSize
    }

    private func placePopover(mask: WindowMask) {
        let size = popoverSize(mask: mask)
        let anchor = anchorProvider?()
        guard let screen = anchor?.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }

        let midX = anchor?.rect.midX ?? screen.frame.midX
        let top = screen.visibleFrame.maxY + 6
        let minX = screen.visibleFrame.minX + 8
        let maxX = screen.visibleFrame.maxX - size.width - 8
        let x = maxX >= minX ? min(max(midX - size.width / 2, minX), maxX) : screen.visibleFrame.midX - size.width / 2
        let origin = NSPoint(x: round(x), y: round(top - size.height))
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
    }

    private func targetScreen() -> NSScreen? {
        if let selected = settings.selectedDisplayID,
           let match = NSScreen.screens.first(where: { $0.displayID == selected }) {
            return match
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func placeSmart() {
        guard let screen = targetScreen() else { return }
        let size = smartSize(for: settings.windowMask)
        let origin = settings.windowAnchor.origin(in: screen.visibleFrame, size: size)
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
    }

    /// Keeps part of the window on screen while dragging. At least 60 points stay visible.
    private func clampedOrigin(_ origin: NSPoint, size: NSSize, screen: NSScreen) -> NSPoint {
        let frame = screen.visibleFrame
        let visibleMargin: CGFloat = 60
        let minX = frame.minX - size.width + visibleMargin
        let maxX = frame.maxX - visibleMargin
        let minY = frame.minY - size.height + visibleMargin
        let maxY = frame.maxY - visibleMargin
        let x = min(max(origin.x, minX), max(maxX, minX))
        let y = min(max(origin.y, minY), max(maxY, minY))
        return NSPoint(x: x, y: y)
    }

    // MARK: - Settings changes

    /// Applies a Popover/Smart Window switch. Called by the settings window or the menu.
    func handleWindowModeChange() {
        guard isVisible, preSnapFrame == nil, model.snapDraft == nil else { return }

        if settings.windowMode == .popover {
            panel.styleMask = [.borderless]
            applyAspectRatio(mode: .popover, mask: settings.windowMask, lock: settings.lockAspectRatio)
            placePopover(mask: settings.windowMask)
        } else {
            panel.styleMask = [.borderless, .resizable]
            placeSmart()
            applyAspectRatio(mode: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio)
        }
        applyLevel(keepInFront: settings.keepInFront)
        panel.makeKey()
        updateGlobalMonitor()
    }

    func handleAnchorChange() {
        guard isVisible, preSnapFrame == nil, model.snapDraft == nil, settings.windowMode == .smart else { return }
        placeSmart()
        applyAspectRatio(mode: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio)
    }

    func handleDisplayChange() {
        handleAnchorChange()
    }

    private func aspectRatio(for mode: WindowMode, mask: WindowMask, lock: Bool) -> CGFloat? {
        guard mode == .smart else { return nil }
        if mask == .circle { return 1.0 }
        return lock ? 1.5 : nil
    }

    private func applyAspectRatio(mode: WindowMode, mask: WindowMask, lock: Bool) {
        if let ratio = aspectRatio(for: mode, mask: mask, lock: lock) {
            panel.contentAspectRatio = NSSize(width: ratio, height: 1)
        } else {
            panel.contentAspectRatio = .zero
        }
    }

    private func applyLevel(keepInFront: Bool? = nil) {
        let inFront = keepInFront ?? settings.keepInFront
        if settings.windowMode == .popover || preSnapFrame != nil {
            panel.level = .floating
            panel.isFloatingPanel = true
        } else {
            panel.level = inFront ? .floating : .normal
            panel.isFloatingPanel = inFront
        }
    }

    private func maskChanged(_ mask: WindowMask) {
        guard isVisible, preSnapFrame == nil, model.snapDraft == nil else { return }

        if settings.windowMode == .popover {
            applyAspectRatio(mode: .popover, mask: mask, lock: settings.lockAspectRatio)
            placePopover(mask: mask)
            return
        }

        let frame = panel.frame
        let width = frame.width
        var height = frame.height
        if let ratio = aspectRatio(for: .smart, mask: mask, lock: settings.lockAspectRatio) {
            height = width / ratio
        }
        let size = NSSize(width: width, height: height)
        let screen = panel.screen ?? targetScreen()
        var origin = NSPoint(x: frame.minX, y: frame.maxY - height)
        if let screen {
            origin = clampedOrigin(origin, size: size, screen: screen)
        }
        applyAspectRatio(mode: .smart, mask: mask, lock: settings.lockAspectRatio)
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
    }

    private func lockAspectChanged(_ enabled: Bool) {
        guard isVisible, preSnapFrame == nil, model.snapDraft == nil else { return }
        let mode = settings.windowMode
        let mask = settings.windowMask
        applyAspectRatio(mode: mode, mask: mask, lock: enabled)

        guard mode == .smart, mask != .circle, let ratio = aspectRatio(for: mode, mask: mask, lock: enabled) else { return }

        let frame = panel.frame
        let height = frame.width / ratio
        guard abs(height - frame.height) > 1 else { return }
        let size = NSSize(width: frame.width, height: height)
        let screen = panel.screen ?? targetScreen()
        var origin = NSPoint(x: frame.minX, y: frame.maxY - height)
        if let screen {
            origin = clampedOrigin(origin, size: size, screen: screen)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
    }

    // MARK: - Dragging

    private func dragBegan() {
        guard isVisible, preSnapFrame == nil, model.snapDraft == nil, dragStartFrame == nil else { return }

        if settings.windowMode == .popover {
            // Dragging the popover away turns it into a floating Smart Window.
            settings.windowMode = .smart
            panel.styleMask = [.borderless, .resizable]

            let size = smartSize(for: settings.windowMask)
            let oldFrame = panel.frame
            var frame = NSRect(
                x: oldFrame.midX - size.width / 2,
                y: oldFrame.maxY - size.height,
                width: size.width,
                height: size.height
            )
            if let screen = panel.screen ?? targetScreen() {
                frame.origin = clampedOrigin(frame.origin, size: size, screen: screen)
            }
            panel.setFrame(frame, display: true, animate: false)
            applyAspectRatio(mode: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio)
            applyLevel(keepInFront: settings.keepInFront)
            panel.makeKey()
            updateGlobalMonitor()
        }

        dragStartFrame = panel.frame
        dragStartMouse = NSEvent.mouseLocation
    }

    private func dragMoved() {
        guard isVisible, let startFrame = dragStartFrame, let startMouse = dragStartMouse else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - startMouse.x
        let dy = now.y - startMouse.y
        var origin = NSPoint(x: startFrame.origin.x + dx, y: startFrame.origin.y + dy)
        if let screen = panel.screen ?? targetScreen() {
            origin = clampedOrigin(origin, size: startFrame.size, screen: screen)
        }
        panel.setFrameOrigin(origin)
    }

    private func dragEnded() {
        dragStartFrame = nil
        dragStartMouse = nil
    }

    // MARK: - Snap editor sizing

    private func snapDraftChanged(isEditing: Bool) {
        if isEditing {
            guard isVisible, preSnapFrame == nil else { return }
            preSnapFrame = panel.frame

            let size = NSSize(width: 560, height: 700)
            let current = panel.frame
            let screen = panel.screen ?? targetScreen()
            var origin = NSPoint(x: current.midX - size.width / 2, y: current.maxY - size.height)
            if let screen {
                origin = clampedOrigin(origin, size: size, screen: screen)
            }

            panel.styleMask = [.borderless]
            panel.contentAspectRatio = .zero
            panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
            panel.level = .floating
            panel.isFloatingPanel = true
            panel.makeKey()
            updateGlobalMonitor()
        } else {
            guard let saved = preSnapFrame else { return }
            preSnapFrame = nil
            guard isVisible else { return }

            if settings.windowMode == .popover {
                panel.styleMask = [.borderless]
                applyAspectRatio(mode: .popover, mask: settings.windowMask, lock: settings.lockAspectRatio)
                placePopover(mask: settings.windowMask)
            } else {
                panel.styleMask = [.borderless, .resizable]
                applyAspectRatio(mode: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio)

                var restored = saved
                if let ratio = aspectRatio(for: .smart, mask: settings.windowMask, lock: settings.lockAspectRatio) {
                    let width = min(max(saved.width, 280), 900)
                    let height = width / ratio
                    let size = NSSize(width: width, height: height)
                    var origin = NSPoint(x: saved.minX, y: saved.maxY - height)
                    if let screen = targetScreen() {
                        origin = clampedOrigin(origin, size: size, screen: screen)
                    }
                    restored = NSRect(origin: origin, size: size)
                }
                panel.setFrame(restored, display: true, animate: true)
            }
            applyLevel(keepInFront: settings.keepInFront)
            panel.makeKey()
            updateGlobalMonitor()
        }
    }

    // MARK: - Event monitors

    private func removeMonitorsForFreshShow() {
        removeMonitors()
    }

    private func installMonitors() {
        removeMonitors()
        updateGlobalMonitor()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { [weak self] event in
            guard let self, self.isVisible else { return event }

            if event.type == .keyDown {
                guard let window = event.window, window === self.panel else { return event }

                if event.keyCode == 53 { // Escape
                    if self.model.snapDraft != nil {
                        self.model.discardSnap()
                    } else {
                        self.close()
                    }
                    return nil
                }

                if event.keyCode == 49 { // Space
                    if self.model.snapDraft == nil {
                        self.model.takeSnap()
                        return nil
                    }
                    return event
                }

                return event
            }

            if event.window === self.panel {
                return event
            }
            if let statusWindow = self.statusWindowProvider?(), event.window === statusWindow {
                return event
            }
            if self.settings.windowMode == .popover, self.model.snapDraft == nil {
                self.close()
            }
            return event
        }
    }

    /// A global mouse monitor is only needed to dismiss a popover. Smart windows,
    /// the Snap editor, and hidden panels use their own focus/close handling.
    private func updateGlobalMonitor() {
        let needed = isVisible && settings.windowMode == .popover && model.snapDraft == nil
        if needed {
            guard globalMonitor == nil else { return }
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.closeIfPopover()
                }
            }
        } else if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    private func removeMonitors() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    // MARK: - NSWindowDelegate

    func windowDidResize(_ notification: Notification) {
        guard isVisible, preSnapFrame == nil, settings.windowMode == .smart, settings.windowMask != .circle else { return }
        let size = panel.frame.size
        if size.width >= 200, size.height >= 140 {
            smartSize = size
        }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        windowDidResize(notification)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isVisible,
              settings.windowMode == .smart,
              settings.closeWhenUnfocused,
              preSnapFrame == nil,
              model.snapDraft == nil else { return }

        // Clicking the menu bar icon should toggle the panel, not close and reopen it.
        if let event = NSApp.currentEvent, event.window === statusWindowProvider?() {
            return
        }
        close()
    }

    // MARK: - System Settings links

    static func openPrivacySettings(camera: Bool) {
        let anchor = camera ? "Privacy_Camera" : "Privacy_Microphone"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}
