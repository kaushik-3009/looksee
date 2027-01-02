import Foundation
import Combine

/// All user preferences, persisted in UserDefaults as soon as they change.
final class AppSettings: ObservableObject {
    private enum Key {
        static let cameraID = "looksee.cameraID"
        static let microphoneID = "looksee.microphoneID"
        static let mirrorVideo = "looksee.mirrorVideo"
        static let rotation = "looksee.rotation"
        static let windowMode = "looksee.windowMode"
        static let windowMask = "looksee.windowMask"
        static let lockAspectRatio = "looksee.lockAspectRatio"
        static let keepInFront = "looksee.keepInFront"
        static let closeWhenUnfocused = "looksee.closeWhenUnfocused"
        static let windowAnchor = "looksee.windowAnchor"
        static let selectedDisplayID = "looksee.selectedDisplayID"
        static let menuBarIcon = "looksee.menuBarIcon"
        static let notchTriggerEnabled = "looksee.notchTriggerEnabled"
        static let micCheckEnabled = "looksee.micCheckEnabled"
        static let reactionsEnabled = "looksee.reactionsEnabled"
        static let snapDestination = "looksee.snapDestination"
        static let lastSnapFolder = "looksee.lastSnapFolder"
    }

    private static let defaultValues: [String: Any] = [
        Key.mirrorVideo: true,
        Key.rotation: 0,
        Key.windowMode: WindowMode.popover.rawValue,
        Key.windowMask: WindowMask.rounded.rawValue,
        Key.lockAspectRatio: true,
        Key.keepInFront: true,
        Key.closeWhenUnfocused: false,
        Key.windowAnchor: WindowAnchor.topCenter.rawValue,
        Key.menuBarIcon: MenuBarIcon.camera.rawValue,
        Key.notchTriggerEnabled: false,
        Key.micCheckEnabled: false,
        Key.reactionsEnabled: false,
        Key.snapDestination: SnapDestination.photos.rawValue
    ]

    private let defaults: UserDefaults

    @Published var selectedCameraID: String? {
        didSet { defaults.set(selectedCameraID, forKey: Key.cameraID) }
    }

    @Published var selectedMicrophoneID: String? {
        didSet { defaults.set(selectedMicrophoneID, forKey: Key.microphoneID) }
    }

    @Published var mirrorVideo: Bool {
        didSet { defaults.set(mirrorVideo, forKey: Key.mirrorVideo) }
    }

    /// Degrees: 0, 90, 180, or 270.
    @Published var rotation: Int {
        didSet { defaults.set(rotation, forKey: Key.rotation) }
    }

    @Published var windowMode: WindowMode {
        didSet { defaults.set(windowMode.rawValue, forKey: Key.windowMode) }
    }

    @Published var windowMask: WindowMask {
        didSet { defaults.set(windowMask.rawValue, forKey: Key.windowMask) }
    }

    @Published var lockAspectRatio: Bool {
        didSet { defaults.set(lockAspectRatio, forKey: Key.lockAspectRatio) }
    }

    @Published var keepInFront: Bool {
        didSet { defaults.set(keepInFront, forKey: Key.keepInFront) }
    }

    @Published var closeWhenUnfocused: Bool {
        didSet { defaults.set(closeWhenUnfocused, forKey: Key.closeWhenUnfocused) }
    }

    @Published var windowAnchor: WindowAnchor {
        didSet { defaults.set(windowAnchor.rawValue, forKey: Key.windowAnchor) }
    }

    /// `nil` means the main display.
    @Published var selectedDisplayID: UInt32? {
        didSet {
            if let selectedDisplayID {
                defaults.set(NSNumber(value: selectedDisplayID), forKey: Key.selectedDisplayID)
            } else {
                defaults.removeObject(forKey: Key.selectedDisplayID)
            }
        }
    }

    @Published var menuBarIcon: MenuBarIcon {
        didSet { defaults.set(menuBarIcon.rawValue, forKey: Key.menuBarIcon) }
    }

    @Published var notchTriggerEnabled: Bool {
        didSet { defaults.set(notchTriggerEnabled, forKey: Key.notchTriggerEnabled) }
    }

    @Published var micCheckEnabled: Bool {
        didSet { defaults.set(micCheckEnabled, forKey: Key.micCheckEnabled) }
    }

    @Published var reactionsEnabled: Bool {
        didSet { defaults.set(reactionsEnabled, forKey: Key.reactionsEnabled) }
    }

    @Published var snapDestination: SnapDestination {
        didSet { defaults.set(snapDestination.rawValue, forKey: Key.snapDestination) }
    }

    @Published var lastSnapFolder: String? {
        didSet {
            if let lastSnapFolder {
                defaults.set(lastSnapFolder, forKey: Key.lastSnapFolder)
            } else {
                defaults.removeObject(forKey: Key.lastSnapFolder)
            }
        }
    }

    private static let allKeys: [String] = [
        Key.cameraID, Key.microphoneID, Key.mirrorVideo, Key.rotation,
        Key.windowMode, Key.windowMask, Key.lockAspectRatio, Key.keepInFront,
        Key.closeWhenUnfocused, Key.windowAnchor, Key.selectedDisplayID,
        Key.menuBarIcon, Key.notchTriggerEnabled, Key.micCheckEnabled,
        Key.reactionsEnabled, Key.snapDestination, Key.lastSnapFolder
    ]

    /// Carries preferences forward from early builds that used the old `hmc.*` prefix.
    private static func migrateLegacyDefaults(_ defaults: UserDefaults, domainName: String?) {
        let persistent = domainName.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        for key in allKeys where persistent[key] == nil {
            let legacyKey = key.replacingOccurrences(of: "looksee.", with: "hmc.")
            if let legacy = persists(legacyKey, in: defaults, domainName: domainName) {
                defaults.set(legacy, forKey: key)
            }
        }
    }

    private static func persists(_ key: String, in defaults: UserDefaults, domainName: String?) -> Any? {
        if let domainName, let value = defaults.persistentDomain(forName: domainName)?[key] {
            return value
        }
        // Fall back to the standard app domain when no explicit suite is supplied.
        if domainName == nil, let value = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] {
            return value
        }
        return nil
    }

    init(defaults: UserDefaults = .standard, domainName: String? = Bundle.main.bundleIdentifier) {
        self.defaults = defaults
        Self.migrateLegacyDefaults(defaults, domainName: domainName)
        defaults.register(defaults: Self.defaultValues)

        selectedCameraID = defaults.string(forKey: Key.cameraID)
        selectedMicrophoneID = defaults.string(forKey: Key.microphoneID)
        mirrorVideo = defaults.bool(forKey: Key.mirrorVideo)
        rotation = defaults.integer(forKey: Key.rotation)
        windowMode = WindowMode(rawValue: defaults.string(forKey: Key.windowMode) ?? "") ?? .popover
        windowMask = WindowMask(rawValue: defaults.string(forKey: Key.windowMask) ?? "") ?? .rounded
        lockAspectRatio = defaults.bool(forKey: Key.lockAspectRatio)
        keepInFront = defaults.bool(forKey: Key.keepInFront)
        closeWhenUnfocused = defaults.bool(forKey: Key.closeWhenUnfocused)
        windowAnchor = WindowAnchor(rawValue: defaults.string(forKey: Key.windowAnchor) ?? "") ?? .topCenter
        selectedDisplayID = (defaults.object(forKey: Key.selectedDisplayID) as? NSNumber)?.uint32Value
        menuBarIcon = MenuBarIcon(rawValue: defaults.string(forKey: Key.menuBarIcon) ?? "") ?? .camera
        notchTriggerEnabled = defaults.bool(forKey: Key.notchTriggerEnabled)
        micCheckEnabled = defaults.bool(forKey: Key.micCheckEnabled)
        reactionsEnabled = defaults.bool(forKey: Key.reactionsEnabled)
        snapDestination = SnapDestination(rawValue: defaults.string(forKey: Key.snapDestination) ?? "") ?? .photos
        lastSnapFolder = defaults.string(forKey: Key.lastSnapFolder)

        if ![0, 90, 180, 270].contains(rotation) {
            rotation = 0
        }
    }
}
