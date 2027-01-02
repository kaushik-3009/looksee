import SwiftUI
import AppKit
import AVFoundation
import Combine

/// Window-related callbacks that need the AppKit panel controller.
struct SettingsActions {
    var setWindowMode: (WindowMode) -> Void = { _ in }
    var setWindowAnchor: (WindowAnchor) -> Void = { _ in }
    var setDisplay: (UInt32?) -> Void = { _ in }
    var openMicrophonePrivacySettings: () -> Void = {}
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case window
    case snaps
    case notch
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .window: return "Window"
        case .snaps: return "Snaps"
        case .notch: return "Notch & Icons"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Camera, microphone, and Reactions."
        case .window: return "Shape, placement, and behavior."
        case .snaps: return "Polaroid-style notes saved as PNG cards."
        case .notch: return "Open the mirror from the notch area and pick a menu bar icon."
        case .about: return "An original Swift app for quick camera checks."
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .window: return "macwindow"
        case .snaps: return "camera.viewfinder"
        case .notch: return "menubar.rectangle"
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var camera: CameraController
    @ObservedObject var mic: MicrophoneMonitor
    let actions: SettingsActions

    @State private var selection: SettingsTab
    @State private var displays: [DisplayOption] = DisplayOption.current()
    @State private var hasNotch: Bool = NSScreen.screenWithNotch != nil

    init(
        settings: AppSettings,
        camera: CameraController,
        mic: MicrophoneMonitor,
        actions: SettingsActions,
        initialTab: SettingsTab = .general
    ) {
        _settings = ObservedObject(wrappedValue: settings)
        _camera = ObservedObject(wrappedValue: camera)
        _mic = ObservedObject(wrappedValue: mic)
        _selection = State(initialValue: initialTab)
        self.actions = actions
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(selection.title)
                    .font(.system(size: 22, weight: .bold))
                Text(selection.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 3)
                    .padding(.bottom, 14)

                ScrollView {
                    selectedContent
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 780, height: 580)
        .onAppear {
            camera.refreshDevices()
            mic.refreshDevices()
            displays = DisplayOption.current()
            hasNotch = NSScreen.screenWithNotch != nil
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            displays = DisplayOption.current()
            hasNotch = NSScreen.screenWithNotch != nil
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Looksee")
                        .font(.system(size: 12.5, weight: .bold))
                    Text("Quick camera check")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ForEach(SettingsTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .frame(width: 18)
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .foregroundStyle(selection == tab ? Color.white : Color.primary)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selection == tab ? Color.accentColor : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            Text("Version \(appVersion)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .frame(width: 190)
        .background(
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                Color.primary.opacity(0.035)
            }
        )
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    // MARK: - Tabs

    @ViewBuilder
    private var selectedContent: some View {
        switch selection {
        case .general:
            generalTab
        case .window:
            windowTab
        case .snaps:
            snapsTab
        case .notch:
            notchTab
        case .about:
            aboutTab
        }
    }

    // MARK: - General

    private var cameraSelection: Binding<String> {
        Binding(
            get: {
                if let active = camera.activeDeviceID, camera.devices.contains(where: { $0.id == active }) {
                    return active
                }
                if let saved = settings.selectedCameraID, camera.devices.contains(where: { $0.id == saved }) {
                    return saved
                }
                return camera.devices.first?.id ?? ""
            },
            set: { newValue in
                settings.selectedCameraID = newValue
                camera.selectCamera(newValue)
            }
        )
    }

    private var microphoneSelection: Binding<String> {
        Binding(
            get: {
                if let active = mic.activeInputID, mic.devices.contains(where: { $0.id == active }) {
                    return active
                }
                if let saved = settings.selectedMicrophoneID, mic.devices.contains(where: { $0.id == saved }) {
                    return saved
                }
                return mic.devices.first?.id ?? ""
            },
            set: { newValue in
                settings.selectedMicrophoneID = newValue
                mic.selectInput(newValue)
            }
        )
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Camera") {
                if camera.devices.isEmpty {
                    SettingsRow(
                        title: "Camera",
                        subtitle: "Open the mirror once to allow camera access. Connected cameras appear here."
                    ) {
                        Text("None found")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    SettingsRow(title: "Camera", subtitle: "Choose which camera the mirror uses.") {
                        Picker("Camera", selection: cameraSelection) {
                            ForEach(camera.devices) { device in
                                Text(device.name).tag(device.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 225)
                    }
                }

                SettingsDivider()

                SettingsRow(title: "Mirror video", subtitle: "Flip the image so it reads like a real mirror.") {
                    Toggle("", isOn: $settings.mirrorVideo)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(title: "Rotate video", subtitle: "Turn the picture for a sideways camera.") {
                    Picker("Rotation", selection: $settings.rotation) {
                        ForEach([0, 90, 180, 270], id: \.self) { angle in
                            Text("\(angle)°").tag(angle)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 225)
                }
            }

            SettingsCard(title: "Microphone") {
                if mic.devices.isEmpty {
                    SettingsRow(
                        title: "Microphone",
                        subtitle: "No microphone found yet. Turn on the mic check below or open the mirror so macOS can find it."
                    ) {
                        EmptyView()
                    }
                } else {
                    SettingsRow(title: "Microphone", subtitle: "Used only for the input level check.") {
                        Picker("Microphone", selection: microphoneSelection) {
                            ForEach(mic.devices) { device in
                                Text(device.name).tag(device.id)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 225)
                    }
                }

                SettingsDivider()

                SettingsRow(title: "Show mic check in the mirror", subtitle: "Shows a live input meter while the camera window is open.") {
                    Toggle("", isOn: $settings.micCheckEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                if mic.authorizationStatus == .denied {
                    SettingsDivider()
                    SettingsRow(title: "Microphone access is off", subtitle: "Allow access in System Settings to use the mic check.") {
                        Button("Open System Settings…") {
                            actions.openMicrophonePrivacySettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            SettingsCard(title: "Reactions") {
                SettingsRow(
                    title: "Reaction buttons",
                    subtitle: "Adds a menu to trigger macOS Reactions from the camera window. Reactions must be allowed for this app in Control Center → Video Effects."
                ) {
                    Toggle("", isOn: $settings.reactionsEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }
        }
    }

    // MARK: - Window

    private var windowTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Window type") {
                HStack(spacing: 10) {
                    ForEach(WindowMode.allCases) { mode in
                        WindowModeCard(
                            mode: mode,
                            selected: settings.windowMode == mode,
                            action: { actions.setWindowMode(mode) }
                        )
                    }
                }
                .padding(12)

                SettingsDivider()

                SettingsRow(title: "How it behaves", subtitle: settings.windowMode.subtitle) {
                    EmptyView()
                }
            }

            SettingsCard(title: "Smart Window") {
                SettingsRow(
                    title: "Starting position",
                    subtitle: "Where the Smart Window first appears on its display. You can still drag it anywhere."
                ) {
                    VStack(alignment: .trailing, spacing: 6) {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 6), count: 3), spacing: 6) {
                            ForEach(WindowAnchor.allCases) { anchor in
                                Button {
                                    actions.setWindowAnchor(anchor)
                                } label: {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(
                                            settings.windowAnchor == anchor
                                                ? Color.accentColor
                                                : Color.primary.opacity(0.09)
                                        )
                                        .frame(width: 44, height: 24)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(
                                                    settings.windowAnchor == anchor
                                                        ? Color.accentColor
                                                        : Color.primary.opacity(0.12),
                                                    lineWidth: 1
                                                )
                                        )
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.white)
                                                .opacity(settings.windowAnchor == anchor ? 1 : 0)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(anchor.title)
                                .accessibilityLabel(anchor.title)
                                .accessibilityAddTraits(settings.windowAnchor == anchor ? .isSelected : [])
                            }
                        }
                        Text(settings.windowAnchor.title)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                SettingsDivider()

                SettingsRow(title: "Display", subtitle: "The screen where the Smart Window opens.") {
                    Picker(
                        "Display",
                        selection: Binding(
                            get: { settings.selectedDisplayID },
                            set: { newValue in actions.setDisplay(newValue) }
                        )
                    ) {
                        Text("Follow Main Display").tag(Optional<UInt32>.none)
                        ForEach(displays) { display in
                            Text(display.name).tag(display.displayID)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }

                SettingsDivider()

                SettingsRow(title: "Lock aspect ratio", subtitle: "Keep the window at a 3:2 shape while resizing.") {
                    Toggle("", isOn: $settings.lockAspectRatio)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(title: "Keep window in front", subtitle: "Float above other apps, including while they are active.") {
                    Toggle("", isOn: $settings.keepInFront)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                SettingsDivider()

                SettingsRow(title: "Close window when unfocused", subtitle: "Hide the Smart Window as soon as you click another app or window.") {
                    Toggle("", isOn: $settings.closeWhenUnfocused)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            SettingsCard(title: "Window mask") {
                HStack(spacing: 10) {
                    ForEach(WindowMask.allCases) { mask in
                        MaskCard(mask: mask, selected: settings.windowMask == mask) {
                            settings.windowMask = mask
                        }
                    }
                }
                .padding(12)

                SettingsDivider()

                SettingsRow(title: settings.windowMask.title, subtitle: settings.windowMask.detail) {
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Snaps

    private var snapsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Snap format") {
                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0xFAF8F3))
                            .frame(width: 68, height: 84)
                            .shadow(color: Color.black.opacity(0.14), radius: 5, x: 0, y: 2)
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.black.opacity(0.68))
                                .frame(width: 50, height: 44)
                            HStack {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color.black.opacity(0.32))
                                    .frame(width: 26, height: 4)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9)
                        }
                        .frame(width: 68, height: 84)
                    }
                    .frame(width: 72, height: 88)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Polaroid-style card")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Each Snap is saved as a 1000 × 1220 PNG with a paper border, the date, and your marker drawings.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
            }

            SettingsCard(title: "Default destination") {
                SettingsRow(title: "Preferred save button", subtitle: "The Snap editor still offers both saving options.") {
                    Picker("Default destination", selection: $settings.snapDestination) {
                        ForEach(SnapDestination.allCases) { destination in
                            Text(destination.title).tag(destination)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }

                SettingsDivider()

                SettingsRow(
                    title: "Last folder",
                    subtitle: settings.lastSnapFolder ?? "No folder has been used yet. “Save to Folder” will ask you where to put the PNG."
                ) {
                    EmptyView()
                }
            }

            SettingsCard(title: "Try it") {
                SettingsRow(
                    title: "Open the mirror, hover over the camera feed, and click the white camera button. Space also takes a Snap while the mirror is focused."
                ) {
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Notch and icons

    private var notchTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Notch Trigger") {
                SettingsRow(
                    title: "Click behind the notch",
                    subtitle: hasNotch
                        ? "The empty menu bar strip behind the camera housing opens and closes the mirror."
                        : "No notch was found on this Mac. On a MacBook with a notch, this option becomes available automatically."
                ) {
                    Toggle("", isOn: $settings.notchTriggerEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!hasNotch)
                }

                SettingsDivider()

                SettingsRow(title: "Menu bar icon", subtitle: "The icon stays available, so the mirror is always one click away.") {
                    EmptyView()
                }
            }

            SettingsCard(title: "Menu bar icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(MenuBarIcon.allCases) { icon in
                        Button {
                            settings.menuBarIcon = icon
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: icon.symbolName)
                                    .font(.system(size: 18, weight: .medium))
                                    .frame(height: 24)
                                Text(icon.title)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 4)
                            .foregroundStyle(settings.menuBarIcon == icon ? Color.accentColor : Color.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(settings.menuBarIcon == icon ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        settings.menuBarIcon == icon ? Color.accentColor : Color.clear,
                                        lineWidth: 1.5
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .help(icon.title)
                        .accessibilityLabel(icon.title)
                        .accessibilityAddTraits(settings.menuBarIcon == icon ? .isSelected : [])
                    }
                }
                .padding(12)
            }
        }
    }

    // MARK: - About

    private var aboutTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Looksee")
                        .font(.system(size: 21, weight: .bold))
                    Text("Version \(appVersion)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("A quick camera check, right from the menu bar.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 2)

            SettingsCard(title: "What is inside") {
                VStack(alignment: .leading, spacing: 9) {
                    AboutFeatureRow(icon: "camera", text: "One-click camera mirror in the menu bar")
                    AboutFeatureRow(icon: "camera.viewfinder", text: "Snaps with a marker, copy, folder export, and Photos export")
                    AboutFeatureRow(icon: "waveform", text: "Mic check with a live input meter")
                    AboutFeatureRow(icon: "face.smiling", text: "Reaction buttons for macOS Reactions")
                    AboutFeatureRow(icon: "macwindow", text: "Resizable, always-on-top Smart Window with masks")
                    AboutFeatureRow(icon: "menubar.rectangle", text: "Notch Trigger and a menu bar icon picker")
                }
                .padding(14)
            }

            SettingsCard(title: "Privacy") {
                Text("Camera frames, Snaps, and microphone levels stay on this Mac. Looksee has no accounts, analytics, ads, or network code. Audio is analyzed in memory only and is never recorded.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
            }

            SettingsCard(title: "About this app") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Looksee is an original macOS menu bar mirror written in Swift with SwiftUI and AppKit. It gives you a quick look before you go on camera.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Link("View Looksee on GitHub", destination: URL(string: "https://github.com/kaushik-3009/looksee")!)
                        .font(.system(size: 12, weight: .semibold))
                    Text("All code, artwork, and copy in this project are original.")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
            }
        }
    }
}

// MARK: - Building blocks

private struct SettingsCard<Content: View>: View {
    let title: String?
    let content: Content

    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 2)
            }
            content
        }
        .padding(.bottom, title == nil ? 0 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

private struct SettingsRow<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    let content: Content

    init(title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(1.5)
                }
            }
            Spacer(minLength: 10)
            content
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .padding(.horizontal, 14)
            .opacity(0.7)
    }
}

private struct WindowModeCard: View {
    let mode: WindowMode
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.055))
                        .frame(height: 62)
                    WindowModeGlyph(mode: mode)
                }
                Text(mode.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: selected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct WindowModeGlyph: View {
    let mode: WindowMode

    var body: some View {
        switch mode {
        case .smart:
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.5), lineWidth: 1.5)
                    .frame(width: 64, height: 42)
                VStack(spacing: 0) {
                    HStack(spacing: 3) {
                        Circle().fill(Color.primary.opacity(0.35)).frame(width: 4, height: 4)
                        Circle().fill(Color.primary.opacity(0.35)).frame(width: 4, height: 4)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 5)
                    .frame(height: 11)
                    Divider().opacity(0.5)
                    Spacer(minLength: 0)
                }
                .frame(width: 64, height: 42)
            }
        case .popover:
            VStack(spacing: 0) {
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .rotationEffect(.degrees(180))
                    .offset(y: 1)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.5), lineWidth: 1.5)
                    .frame(width: 54, height: 36)
            }
        }
    }
}

private struct MaskCard: View {
    let mask: WindowMask
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack {
                    glyph
                }
                .frame(height: 46)
                Text(mask.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: selected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .help(mask.detail)
        .accessibilityLabel(mask.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var glyph: some View {
        switch mask {
        case .rounded:
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(selected ? 0.30 : 0.14))
                .frame(width: 42, height: 42)
        case .square:
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.primary.opacity(selected ? 0.30 : 0.14))
                .frame(width: 40, height: 40)
        case .circle:
            Circle()
                .fill(Color.primary.opacity(selected ? 0.30 : 0.14))
                .frame(width: 42, height: 42)
        }
    }
}

private struct AboutFeatureRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
