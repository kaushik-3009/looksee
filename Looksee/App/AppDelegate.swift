import AppKit
import SwiftUI
import Combine

/// Owns the menu bar item, shared model, panel, settings window, and notch trigger.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let settings = AppSettings()
    private let camera = CameraController()
    private let mic = MicrophoneMonitor()
    private var model: AppModel!
    private var panelController: PanelController!
    private var settingsWindowController: SettingsWindowController?
    private var notchController: NotchTriggerController!
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        model = AppModel(settings: settings, camera: camera, mic: mic)
        panelController = PanelController(model: model)
        panelController.anchorProvider = { [weak self] in
            guard let self,
                  let button = self.statusItem?.button,
                  let window = button.window else { return nil }
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            return (rect: rect, screen: window.screen)
        }
        panelController.statusWindowProvider = { [weak self] in
            self?.statusItem?.button?.window
        }
        panelController.onVisibilityChange = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.camera.start()
            } else {
                self.camera.stop()
            }
            self.updateMicActivity(enabled: self.settings.micCheckEnabled)
        }
        panelController.onOpenSettings = { [weak self] in
            self?.openSettings()
        }

        configureStatusItem()
        configureNotch()
        configureBindings()

        camera.setMirror(settings.mirrorVideo)
        camera.setRotation(settings.rotation)
        camera.selectCamera(settings.selectedCameraID)
        mic.selectInput(settings.selectedMicrophoneID)

        // If the app is launched while a Notch Trigger setting is already on, refresh()
        // inside configureNotch has already installed the trigger window.
    }

    func applicationWillTerminate(_ notification: Notification) {
        camera.stop()
        mic.setActive(false)
        notchController?.setEnabled(false)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: - Status item

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            _ = button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Looksee — click for a quick camera check"
            button.imagePosition = .imageOnly
        }
        updateStatusItemIcon(icon: settings.menuBarIcon)
    }

    private func updateStatusItemIcon(icon: MenuBarIcon) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        let image = NSImage(systemSymbolName: icon.symbolName, accessibilityDescription: "Looksee")?
            .withSymbolConfiguration(configuration)
            ?? NSImage(systemSymbolName: "camera", accessibilityDescription: "Looksee")?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        statusItem?.button?.image = image
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isSecondaryClick = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if isSecondaryClick {
            showStatusMenu()
        } else {
            togglePanel()
        }
    }

    private func showStatusMenu() {
        camera.refreshDevices()

        let menu = NSMenu()
        menu.autoenablesItems = false

        let showItem = NSMenuItem(
            title: panelController.isVisible ? "Hide Mirror" : "Show Mirror",
            action: #selector(menuToggleMirror),
            keyEquivalent: ""
        )
        showItem.target = self
        menu.addItem(showItem)

        let snapItem = NSMenuItem(title: "Take a Snap", action: #selector(menuTakeSnap), keyEquivalent: "")
        snapItem.target = self
        snapItem.isEnabled = panelController.isVisible && model.snapDraft == nil && camera.isRunning
        menu.addItem(snapItem)

        let modeItem = NSMenuItem(
            title: settings.windowMode == .popover ? "Switch to Smart Window" : "Switch to Popover",
            action: #selector(menuToggleMode),
            keyEquivalent: ""
        )
        modeItem.target = self
        menu.addItem(modeItem)

        let cameraItem = NSMenuItem(title: "Camera", action: nil, keyEquivalent: "")
        let cameraMenu = NSMenu(title: "Camera")
        cameraMenu.autoenablesItems = false
        if camera.devices.isEmpty {
            let emptyItem = NSMenuItem(title: "No cameras found", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            cameraMenu.addItem(emptyItem)
        } else {
            for device in camera.devices {
                let item = NSMenuItem(title: device.name, action: #selector(menuSelectCamera(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = device.id
                item.isEnabled = true
                item.state = device.id == camera.activeDeviceID ? .on : .off
                cameraMenu.addItem(item)
            }
        }
        cameraItem.submenu = cameraMenu
        menu.addItem(cameraItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        settingsItem.keyEquivalentModifierMask = [.command]
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Looksee",
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Actions

    private func togglePanel() {
        panelController.toggle()
    }

    @objc private func menuToggleMirror() {
        togglePanel()
    }

    @objc private func menuTakeSnap() {
        model.takeSnap()
    }

    @objc private func menuToggleMode() {
        settings.windowMode = settings.windowMode == .popover ? .smart : .popover
        if panelController.isVisible {
            panelController.handleWindowModeChange()
        } else {
            panelController.show()
        }
    }

    @objc private func menuSelectCamera(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        settings.selectedCameraID = id
        camera.selectCamera(id)
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func openSettings() {
        if panelController.isVisible {
            panelController.close()
        }

        camera.refreshDevices()
        mic.refreshDevices()

        if settingsWindowController == nil {
            let actions = SettingsActions(
                setWindowMode: { [weak self] mode in
                    guard let self else { return }
                    self.settings.windowMode = mode
                    self.panelController.handleWindowModeChange()
                },
                setWindowAnchor: { [weak self] anchor in
                    guard let self else { return }
                    self.settings.windowAnchor = anchor
                    self.panelController.handleAnchorChange()
                },
                setDisplay: { [weak self] displayID in
                    guard let self else { return }
                    self.settings.selectedDisplayID = displayID
                    self.panelController.handleDisplayChange()
                },
                openMicrophonePrivacySettings: {
                    PanelController.openPrivacySettings(camera: false)
                }
            )
            let controller = SettingsWindowController(
                settings: settings,
                camera: camera,
                mic: mic,
                actions: actions
            )
            controller.onClose = { [weak self, weak controller] in
                DispatchQueue.main.async {
                    guard let self, self.settingsWindowController === controller else { return }
                    self.settingsWindowController = nil
                }
            }
            settingsWindowController = controller
        }
        settingsWindowController?.present()
    }

    // MARK: - Notch

    private func configureNotch() {
        notchController = NotchTriggerController()
        notchController.onTrigger = { [weak self] in
            self?.togglePanel()
        }
        notchController.setEnabled(settings.notchTriggerEnabled)
    }

    // MARK: - Bindings

    private func configureBindings() {
        settings.$selectedCameraID
            .dropFirst()
            .sink { [weak self] id in
                guard let self else { return }
                guard self.camera.activeDeviceID != id else { return }
                self.camera.selectCamera(id)
            }
            .store(in: &cancellables)

        settings.$mirrorVideo
            .dropFirst()
            .sink { [weak self] enabled in
                self?.camera.setMirror(enabled)
            }
            .store(in: &cancellables)

        settings.$rotation
            .dropFirst()
            .sink { [weak self] degrees in
                self?.camera.setRotation(degrees)
            }
            .store(in: &cancellables)

        settings.$selectedMicrophoneID
            .dropFirst()
            .sink { [weak self] id in
                guard let self else { return }
                guard self.mic.activeInputID != id else { return }
                self.mic.selectInput(id)
            }
            .store(in: &cancellables)

        settings.$micCheckEnabled
            .dropFirst()
            .sink { [weak self] enabled in
                self?.updateMicActivity(enabled: enabled)
            }
            .store(in: &cancellables)

        settings.$menuBarIcon
            .dropFirst()
            .sink { [weak self] icon in
                self?.updateStatusItemIcon(icon: icon)
            }
            .store(in: &cancellables)

        settings.$notchTriggerEnabled
            .dropFirst()
            .sink { [weak self] enabled in
                self?.notchController.setEnabled(enabled)
            }
            .store(in: &cancellables)

        camera.onActiveDeviceChange = { [weak self] id in
            guard let self else { return }
            if self.settings.selectedCameraID != id {
                self.settings.selectedCameraID = id
            }
        }

        mic.onActiveInputChange = { [weak self] id in
            guard let self else { return }
            if self.settings.selectedMicrophoneID != id {
                self.settings.selectedMicrophoneID = id
            }
        }
    }

    private func updateMicActivity(enabled: Bool) {
        let active = panelController.isVisible && enabled
        mic.setActive(active)
    }
}
