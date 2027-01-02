import SwiftUI
import AppKit
import AVFoundation

/// Closures that connect the SwiftUI mirror UI to its AppKit window shell.
struct MirrorActions {
    var closePanel: () -> Void = {}
    var openSettings: () -> Void = {}
    var dragBegan: () -> Void = {}
    var dragMoved: () -> Void = {}
    var dragEnded: () -> Void = {}
    var toggleMic: () -> Void = {}
    var requestCamera: () -> Void = {}
    var openPrivacySettings: () -> Void = {}
}

/// The content of the camera panel. It shows either the live mirror or, while a Snap is open,
/// the Snap editor. It also draws the popover bubble, masks, and hover controls.
struct MirrorRootView: View {
    @ObservedObject var model: AppModel
    let actions: MirrorActions

    @ObservedObject private var settings: AppSettings
    @ObservedObject private var camera: CameraController

    @State private var isHovering = false
    @State private var isDragging = false

    init(model: AppModel, actions: MirrorActions) {
        self.model = model
        self.actions = actions
        _settings = ObservedObject(wrappedValue: model.settings)
        _camera = ObservedObject(wrappedValue: model.camera)
    }

    var body: some View {
        withWindowDrag(
            ZStack {
                if let draft = model.snapDraft {
                    SnapEditorView(model: model, settings: settings, draft: draft)
                        .id(draft.id)
                } else {
                    cameraStage
                }
                if let toast = model.toast {
                    toastView(toast)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.clear)
            .environment(\.colorScheme, .dark)
            .onHover { hovering in
                isHovering = hovering
            }
        )
    }

    /// Only attach the window-drag gesture while showing the camera so drawing in the
    /// Snap editor always receives its own drag events.
    @ViewBuilder
    private func withWindowDrag<Content: View>(_ content: Content) -> some View {
        if model.snapDraft == nil {
            content.gesture(windowDragGesture)
        } else {
            content
        }
    }

    // MARK: - Camera stage

    private var controlsVisible: Bool {
        isHovering || isDragging || !camera.isRunning
    }

    private var hasArrow: Bool {
        settings.windowMode == .popover && settings.windowMask != .circle
    }

    private var isCircle: Bool {
        settings.windowMask == .circle
    }

    private var cameraStage: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                CameraPreviewView(controller: camera)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                cameraStateOverlay
                    .padding(.top, 46)
                    .padding(.bottom, 54)
                    .padding(.horizontal, isCircle ? 60 : 14)

                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    bottomBar
                }
                .padding(.horizontal, isCircle ? 62 : 12)
                .padding(.top, (hasArrow ? 10 : 0) + (isCircle ? 64 : 10))
                .padding(.bottom, isCircle ? 48 : 12)
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
                .animation(.easeInOut(duration: 0.16), value: controlsVisible)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(stageShape)
            .overlay(stageShape.stroke(Color.white.opacity(0.14), lineWidth: 1))
            .contentShape(stageShape)
        }
    }

    private var stageShape: AnyShape {
        switch settings.windowMask {
        case .circle:
            return AnyShape(Circle())
        case .square:
            if hasArrow {
                return AnyShape(PopoverBubbleShape(cornerRadius: 8, arrowWidth: 13, arrowHeight: 10))
            }
            return AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .rounded:
            if hasArrow {
                return AnyShape(PopoverBubbleShape(cornerRadius: 26, arrowWidth: 13, arrowHeight: 10))
            }
            return AnyShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    // MARK: - Top bar

    private var activeCameraName: String? {
        camera.devices.first(where: { $0.id == camera.activeDeviceID })?.name
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            if let name = activeCameraName, camera.isRunning, !isCircle {
                Label(name, systemImage: "video.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }

            if settings.micCheckEnabled {
                MicStatusView(mic: model.mic)
            }

            Spacer(minLength: 6)

            ControlButton(systemName: "xmark", help: "Close Mirror", action: actions.closePanel)
        }
    }

    // MARK: - Bottom controls

    private var bottomBar: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ControlButton(
                    systemName: settings.micCheckEnabled ? "waveform" : "waveform.slash",
                    help: settings.micCheckEnabled ? "Hide mic check" : "Show mic check",
                    isActive: settings.micCheckEnabled,
                    action: actions.toggleMic
                )

                if settings.reactionsEnabled {
                    reactionMenu
                }

                if camera.devices.count > 1 {
                    cameraMenu
                }

                snapButton

                ControlButton(systemName: "gearshape", help: "Settings", action: actions.openSettings)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.50)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            Spacer(minLength: 0)
        }
    }

    private var reactionMenu: some View {
        Menu {
            ForEach(MirrorReaction.allCases) { reaction in
                Button {
                    camera.perform(reaction)
                } label: {
                    Label(reaction.title, systemImage: reaction.symbolName)
                }
            }
        } label: {
            Image(systemName: "face.smiling")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.10)))
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Reactions")
        .accessibilityLabel("Reactions")
    }

    private var cameraMenu: some View {
        Menu {
            ForEach(camera.devices) { device in
                Button {
                    settings.selectedCameraID = device.id
                    camera.selectCamera(device.id)
                } label: {
                    Label(device.name, systemImage: device.id == camera.activeDeviceID ? "checkmark" : "video")
                }
            }
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.white.opacity(0.10)))
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Switch Camera")
        .accessibilityLabel("Switch Camera")
    }

    private var snapButton: some View {
        Button(action: { model.takeSnap() }) {
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 2)
                    .frame(width: 38, height: 38)
                Circle()
                    .fill(Color.white.opacity(camera.isRunning ? 1.0 : 0.4))
                    .frame(width: 30, height: 30)
                Image(systemName: "camera.fill")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(Color.black.opacity(camera.isRunning ? 0.9 : 0.45))
            }
            .frame(width: 38, height: 38)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!camera.isRunning)
        .help("Take a Snap (Space)")
        .accessibilityLabel("Take a Snap")
    }

    // MARK: - Camera states

    @ViewBuilder
    private var cameraStateOverlay: some View {
        switch camera.authorizationStatus {
        case .denied, .restricted:
            CameraMessageView(
                icon: "lock.fill",
                title: "Camera access is off",
                message: "Allow Looksee in System Settings → Privacy & Security → Camera.",
                primaryTitle: "Open System Settings",
                primaryAction: actions.openPrivacySettings,
                secondaryTitle: "Try Again",
                secondaryAction: actions.requestCamera
            )
        case .notDetermined:
            if camera.isRunning {
                EmptyView()
            } else {
                CameraMessageView(
                    icon: "video",
                    title: "Camera access needed",
                    message: "Looksee needs your camera to show your reflection. Your video stays on this Mac.",
                    primaryTitle: "Allow Camera",
                    primaryAction: actions.requestCamera
                )
            }
        case .authorized:
            if let message = camera.errorMessage, !camera.isRunning {
                CameraMessageView(
                    icon: "exclamationmark.triangle.fill",
                    title: "Camera unavailable",
                    message: message,
                    primaryTitle: "Try Again",
                    primaryAction: actions.requestCamera,
                    secondaryTitle: "Settings",
                    secondaryAction: actions.openSettings
                )
            } else if camera.devices.isEmpty && !camera.isRunning {
                CameraMessageView(
                    icon: "video.slash.fill",
                    title: "No camera found",
                    message: "Connect a camera and it will appear here automatically.",
                    secondaryTitle: "Settings",
                    secondaryAction: actions.openSettings
                )
            } else if !camera.isRunning {
                VStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                    Text("Starting camera…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.45)))
            }
        @unknown default:
            EmptyView()
        }
    }

    // MARK: - Toast

    private func toastView(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.74)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 64)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    // MARK: - Dragging

    /// Drives both popover-to-floating detachment and Smart Window movement.
    /// Window movement uses the real mouse location, so it stays smooth even as the panel resizes.
    private var windowDragGesture: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .local)
            .onChanged { value in
                if !isDragging {
                    let distance = abs(value.translation.width) + abs(value.translation.height)
                    guard distance > 8 else { return }
                    isDragging = true
                    actions.dragBegan()
                }
                actions.dragMoved()
            }
            .onEnded { _ in
                if isDragging {
                    isDragging = false
                    actions.dragEnded()
                }
            }
    }
}

/// Centered message card shown over the dark camera area for permissions and errors.
private struct CameraMessageView: View {
    let icon: String
    let title: String
    let message: String
    var primaryTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.96))
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.white.opacity(0.11)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .lineSpacing(1.5)
                .frame(maxWidth: 270)

            if primaryTitle != nil || secondaryTitle != nil {
                HStack(spacing: 8) {
                    if let primaryTitle, let primaryAction {
                        PillButton(title: primaryTitle, prominent: true, compact: true, action: primaryAction)
                    }
                    if let secondaryTitle, let secondaryAction {
                        PillButton(title: secondaryTitle, compact: true, action: secondaryAction)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: 310)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .padding(10)
    }
}
