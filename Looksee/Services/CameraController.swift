import AVFoundation
import AppKit
import CoreImage
import Combine
import ImageIO

/// Owns the capture session, lists cameras, starts and stops the feed,
/// applies mirror/rotation settings, and captures a still photo for Snaps.
final class CameraController: NSObject, ObservableObject {
    @Published private(set) var devices: [CameraOption] = []
    @Published private(set) var activeDeviceID: String?
    @Published private(set) var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var isRunning = false
    @Published private(set) var errorMessage: String?

    /// Called on the main thread when the camera in use changes.
    var onActiveDeviceChange: ((String) -> Void)?

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.kaushik.looksee.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private let photoLock = NSLock()
    private var photoProcessors: [Int64: PhotoCaptureProcessor] = [:]
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var currentInput: AVCaptureDeviceInput?
    private var configured = false
    private var wantsRunning = false
    private var desiredDeviceID: String?
    private var mirrorVideo = true
    private var rotation = 0
    private var isRequestingAccess = false
    private var observers: [NSObjectProtocol] = []

    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    override init() {
        super.init()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVCaptureDeviceWasConnected, object: nil, queue: .main) { [weak self] _ in
            self?.deviceListChanged()
        })
        observers.append(center.addObserver(forName: .AVCaptureDeviceWasDisconnected, object: nil, queue: .main) { [weak self] _ in
            self?.deviceListChanged()
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.authorizationMayHaveChanged()
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Device list

    private static func discoverVideoDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices
    }

    func refreshDevices() {
        let found = Self.discoverVideoDevices()
            .map { CameraOption(id: $0.uniqueID, name: $0.localizedName) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if found != devices {
            devices = found
        }
        if let active = activeDeviceID, !found.contains(where: { $0.id == active }) {
            activeDeviceID = nil
        }
    }

    private func deviceListChanged() {
        refreshDevices()
        guard wantsRunning, authorizationStatus == .authorized else { return }
        configureAndRun()
    }

    private func authorizationMayHaveChanged() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        guard status != authorizationStatus else { return }
        authorizationStatus = status

        switch status {
        case .authorized:
            refreshDevices()
            if wantsRunning { configureAndRun() }
        case .denied, .restricted:
            wantsRunning = false
            stopSession()
        default:
            break
        }
    }

    // MARK: - Start and stop

    /// Asks for camera access when needed, then starts the live feed.
    func start() {
        wantsRunning = true
        refreshDevices()

        let status = AVCaptureDevice.authorizationStatus(for: .video)
        authorizationStatus = status

        switch status {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            guard !isRequestingAccess else { return }
            isRequestingAccess = true
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isRequestingAccess = false
                    self.authorizationStatus = granted ? .authorized : .denied
                    if granted, self.wantsRunning {
                        self.refreshDevices()
                        self.configureAndRun()
                    }
                }
            }
        case .denied, .restricted:
            break
        @unknown default:
            break
        }
    }

    /// Stops the feed and releases the camera indicator.
    func stop() {
        wantsRunning = false
        stopSession()
    }

    private func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }

    /// Switches to a camera. `nil` falls back to the current camera, then the first camera.
    func selectCamera(_ uniqueID: String?) {
        desiredDeviceID = uniqueID
        guard wantsRunning, authorizationStatus == .authorized else { return }
        configureAndRun()
    }

    // MARK: - Session setup

    private func configureAndRun() {
        guard authorizationStatus == .authorized else { return }
        let wantedID = desiredDeviceID
        let wantsRunningNow = wantsRunning

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let candidates = Self.discoverVideoDevices()
            guard let device = candidates.first(where: { $0.uniqueID == wantedID })
                    ?? candidates.first(where: { $0.uniqueID == self.currentInput?.device.uniqueID })
                    ?? candidates.first else {
                DispatchQueue.main.async {
                    self.errorMessage = "No camera found. Connect a camera and try again."
                    self.isRunning = false
                }
                return
            }

            var failure: String?
            self.session.beginConfiguration()
            if self.session.sessionPreset != .high {
                self.session.sessionPreset = .high
            }

            if !self.configured {
                // Stills are captured on demand with AVCapturePhotoOutput. Earlier builds
                // kept a continuous video data output alive just to hold the latest frame,
                // which converted every frame to BGRA and retained a full-size buffer even
                // when the user never took a Snap. The preview layer already renders the
                // live feed directly, so the photo output is all Snaps need.
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                } else {
                    failure = "Could not prepare the camera for Snapshots."
                }
                self.configured = true
            }

            if self.currentInput?.device.uniqueID != device.uniqueID {
                if let existing = self.currentInput {
                    self.session.removeInput(existing)
                    self.currentInput = nil
                }
                do {
                    let input = try AVCaptureDeviceInput(device: device)
                    if self.session.canAddInput(input) {
                        self.session.addInput(input)
                        self.currentInput = input
                    } else {
                        failure = "Could not use \(device.localizedName)."
                    }
                } catch {
                    failure = "Could not open the camera: \(error.localizedDescription)"
                }
            }

            self.session.commitConfiguration()

            let hasInput = self.currentInput != nil
            let resolvedID = self.currentInput?.device.uniqueID ?? device.uniqueID

            if failure == nil, wantsRunningNow, hasInput, self.wantsRunning, !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning && hasInput

            DispatchQueue.main.async {
                self.errorMessage = failure
                if self.activeDeviceID != resolvedID {
                    self.activeDeviceID = resolvedID
                    self.onActiveDeviceChange?(resolvedID)
                }
                self.applyConnectionSettings()
                self.isRunning = running && failure == nil
                if failure != nil {
                    self.errorMessage = failure
                } else if !hasInput {
                    self.errorMessage = "No camera is ready."
                } else {
                    self.errorMessage = nil
                }
            }
        }
    }

    // MARK: - Preview configuration

    func attachPreviewLayer(_ layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        layer.session = session
        layer.videoGravity = .resizeAspectFill
        layer.backgroundColor = NSColor.black.cgColor
        applyConnectionSettings()
    }

    func setMirror(_ enabled: Bool) {
        mirrorVideo = enabled
        applyConnectionSettings()
    }

    func setRotation(_ degrees: Int) {
        guard [0, 90, 180, 270].contains(degrees) else { return }
        rotation = degrees
        applyConnectionSettings()
    }

    private func applyConnectionSettings() {
        guard let connection = previewLayer?.connection else { return }

        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrorVideo
        }

        let angle = CGFloat(rotation)
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    // MARK: - Snapshots

    /// Delivers a still image on the main thread, captured on demand as a photo.
    /// Nothing is streamed or retained between Snaps.
    func captureSnapshot(completion: @escaping (CGImage?) -> Void) {
        let mirror = mirrorVideo
        let rotation = rotation

        sessionQueue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            guard self.session.isRunning,
                  self.currentInput != nil,
                  self.photoOutput.connection(with: .video) != nil else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            let settings = AVCapturePhotoSettings()
            // Snaps are quick mirror captures, not gallery photography. Speed keeps
            // capture latency and photo-processing memory low.
            settings.photoQualityPrioritization = .speed
            let id = settings.uniqueID
            let processor = PhotoCaptureProcessor(mirror: mirror, rotation: rotation) { [weak self] image in
                if let self {
                    self.removePhotoProcessor(id: id)
                }
                DispatchQueue.main.async { completion(image) }
            }
            self.storePhotoProcessor(processor, id: id)
            self.photoOutput.capturePhoto(with: settings, delegate: processor)
        }
    }

    private func storePhotoProcessor(_ processor: PhotoCaptureProcessor, id: Int64) {
        photoLock.lock()
        photoProcessors[id] = processor
        photoLock.unlock()
    }

    private func removePhotoProcessor(id: Int64) {
        photoLock.lock()
        photoProcessors[id] = nil
        photoLock.unlock()
    }

    static func makeSnapshot(from pixelBuffer: CVPixelBuffer, mirror: Bool, rotation: Int) -> CGImage? {
        makeSnapshot(from: CIImage(cvPixelBuffer: pixelBuffer), mirror: mirror, rotation: rotation)
    }

    static func makeSnapshot(from image: CGImage, mirror: Bool, rotation: Int) -> CGImage? {
        makeSnapshot(from: CIImage(cgImage: image), mirror: mirror, rotation: rotation)
    }

    /// Decodes a captured photo at a bounded size so a high-resolution camera never
    /// holds a full 12-megapixel image in memory just to fill a 1000 × 1220 card.
    static func makeSnapshot(
        fromPhotoData data: Data,
        mirror: Bool,
        rotation: Int,
        maxPixelSize: Int = 1600
    ) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return makeSnapshot(from: thumbnail, mirror: mirror, rotation: rotation)
    }

    private static func makeSnapshot(from source: CIImage, mirror: Bool, rotation: Int) -> CGImage? {
        var image = source

        switch rotation {
        case 90:
            image = image.oriented(.right)
        case 180:
            image = image.oriented(.down)
        case 270:
            image = image.oriented(.left)
        default:
            break
        }

        if mirror {
            let extent = image.extent
            let flip = CGAffineTransform(translationX: extent.maxX + extent.minX, y: 0)
                .scaledBy(x: -1, y: 1)
            image = image.transformed(by: flip)
        }

        let extent = image.extent
        guard !extent.isEmpty, extent.width.isFinite, extent.height.isFinite else { return nil }
        return ciContext.createCGImage(image, from: extent)
    }

    // MARK: - Reactions

    func perform(_ reaction: MirrorReaction) {
        let type = reaction.avType
        sessionQueue.async { [weak self] in
            guard let device = self?.currentInput?.device else { return }
            guard device.canPerformReactionEffects,
                  device.availableReactionTypes.contains(type) else { return }
            device.performEffect(for: type)
        }
    }
}

// MARK: - Photo capture delegate

private final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private let mirror: Bool
    private let rotation: Int
    private let completion: (CGImage?) -> Void
    private let lock = NSLock()
    private var finished = false

    init(mirror: Bool, rotation: Int, completion: @escaping (CGImage?) -> Void) {
        self.mirror = mirror
        self.rotation = rotation
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image: CGImage?
        if error == nil, let data = photo.fileDataRepresentation() {
            image = CameraController.makeSnapshot(fromPhotoData: data, mirror: mirror, rotation: rotation)
        } else {
            image = nil
        }
        finish(image)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // Always unblock the caller, even if photo processing never delivered an image.
        finish(nil)
    }

    private func finish(_ image: CGImage?) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        completion(image)
    }
}
