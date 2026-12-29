import AppKit
import Combine
import CoreGraphics

/// Shared state for the mirror UI: settings, devices, the current Snap draft, and small toasts.
final class AppModel: ObservableObject {
    let settings: AppSettings
    let camera: CameraController
    let mic: MicrophoneMonitor

    @Published var snapDraft: SnapDraft?
    @Published var toast: String?

    private var toastWorkItem: DispatchWorkItem?

    init(settings: AppSettings, camera: CameraController, mic: MicrophoneMonitor) {
        self.settings = settings
        self.camera = camera
        self.mic = mic
    }

    // MARK: - Snaps

    func takeSnap() {
        guard snapDraft == nil else { return }
        guard camera.isRunning else {
            showToast("The camera is not ready yet.")
            return
        }

        camera.captureSnapshot { [weak self] image in
            guard let self else { return }
            guard let image else {
                self.showToast("Could not take a snap. Try again.")
                return
            }
            self.snapDraft = SnapDraft(image: image)
        }
    }

    func discardSnap() {
        snapDraft = nil
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toast = message
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.toast == message {
                self.toast = nil
            }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: item)
    }

    func resetTransientState() {
        toastWorkItem?.cancel()
        toast = nil
        snapDraft = nil
    }
}
