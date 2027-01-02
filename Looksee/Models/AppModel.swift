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
    private var activeSnapRequestID: Int?
    private var nextSnapRequestID = 0

    init(settings: AppSettings, camera: CameraController, mic: MicrophoneMonitor) {
        self.settings = settings
        self.camera = camera
        self.mic = mic
    }

    // MARK: - Snaps

    func takeSnap() {
        guard snapDraft == nil, activeSnapRequestID == nil else { return }
        guard camera.isRunning else {
            showToast("The camera is not ready yet.")
            return
        }

        nextSnapRequestID &+= 1
        let requestID = nextSnapRequestID
        activeSnapRequestID = requestID

        camera.captureSnapshot { [weak self] image in
            guard let self, self.activeSnapRequestID == requestID else { return }
            self.activeSnapRequestID = nil
            guard let image else {
                self.showToast("Could not take a snap. Try again.")
                return
            }
            self.snapDraft = SnapDraft(image: image)
        }
    }

    func discardSnap() {
        activeSnapRequestID = nil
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
        activeSnapRequestID = nil
        toastWorkItem?.cancel()
        toast = nil
        snapDraft = nil
    }
}
