import AVFoundation
import AppKit
import Combine
import Foundation

/// Captures from the selected microphone and publishes a simple input level.
/// Audio is analyzed in memory only. It is never recorded, stored, or sent anywhere.
final class MicrophoneMonitor: NSObject, ObservableObject {
    @Published private(set) var devices: [AudioInputOption] = []
    @Published private(set) var activeInputID: String?
    @Published private(set) var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @Published private(set) var isRunning = false
    /// A smoothed value from 0 (silence) to 1 (loud).
    @Published private(set) var level: Float = 0
    @Published private(set) var errorMessage: String?

    /// Called on the main thread when the microphone in use changes.
    var onActiveInputChange: ((String) -> Void)?

    private let session = AVCaptureSession()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.kaushik.looksee.mic.session")
    private var currentInput: AVCaptureDeviceInput?
    private var configured = false
    private var wantsRunning = false
    private var desiredInputID: String?
    private var isRequestingAccess = false
    private var observers: [NSObjectProtocol] = []
    private var smoothedLevel: Float = 0
    private var lastPublishTime: CFAbsoluteTime = 0
    private var scratchSamples: [Int16] = []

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

    private static func discoverAudioDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        )
        return discovery.devices
    }

    func refreshDevices() {
        let found = Self.discoverAudioDevices()
            .map { AudioInputOption(id: $0.uniqueID, name: $0.localizedName) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if found != devices {
            devices = found
        }
        if let active = activeInputID, !found.contains(where: { $0.id == active }) {
            activeInputID = nil
        }
    }

    private func deviceListChanged() {
        refreshDevices()
        guard wantsRunning, authorizationStatus == .authorized else { return }
        configureAndRun()
    }

    private func authorizationMayHaveChanged() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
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

    /// Turns the meter on or off. Starts the microphone only while the mirror is visible.
    func setActive(_ active: Bool) {
        if active {
            wantsRunning = true
            start()
        } else {
            wantsRunning = false
            stopSession()
        }
    }

    private func start() {
        refreshDevices()

        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        authorizationStatus = status

        switch status {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            guard !isRequestingAccess else { return }
            isRequestingAccess = true
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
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

    private func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.smoothedLevel = 0
            DispatchQueue.main.async {
                self.isRunning = false
                self.level = 0
            }
        }
    }

    /// Switches to a microphone. `nil` falls back to the current one, then the first one.
    func selectInput(_ uniqueID: String?) {
        desiredInputID = uniqueID
        guard wantsRunning, authorizationStatus == .authorized else { return }
        configureAndRun()
    }

    // MARK: - Session setup

    private func configureAndRun() {
        guard authorizationStatus == .authorized else { return }
        let wantedID = desiredInputID
        let wantsRunningNow = wantsRunning

        sessionQueue.async { [weak self] in
            guard let self else { return }
            let candidates = Self.discoverAudioDevices()
            guard let device = candidates.first(where: { $0.uniqueID == wantedID })
                    ?? candidates.first(where: { $0.uniqueID == self.currentInput?.device.uniqueID })
                    ?? candidates.first else {
                DispatchQueue.main.async {
                    self.errorMessage = "No microphone found."
                    self.isRunning = false
                    self.level = 0
                }
                return
            }

            var failure: String?
            self.session.beginConfiguration()

            if !self.configured {
                self.audioOutput.audioSettings = [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 44_100.0,
                    AVNumberOfChannelsKey: 1,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ]
                self.audioOutput.setSampleBufferDelegate(self, queue: self.sessionQueue)
                if self.session.canAddOutput(self.audioOutput) {
                    self.session.addOutput(self.audioOutput)
                } else {
                    failure = "Could not read audio from the microphone."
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
                    failure = "Could not open the microphone: \(error.localizedDescription)"
                }
            }

            self.session.commitConfiguration()

            let hasInput = self.currentInput != nil
            let resolvedID = self.currentInput?.device.uniqueID ?? device.uniqueID

            if failure == nil, wantsRunningNow, hasInput, self.wantsRunning, !self.session.isRunning {
                self.session.startRunning()
            }
            let running = self.session.isRunning && hasInput && failure == nil

            DispatchQueue.main.async {
                self.errorMessage = failure
                if self.activeInputID != resolvedID {
                    self.activeInputID = resolvedID
                    self.onActiveInputChange?(resolvedID)
                }
                self.isRunning = running
                if !running {
                    self.level = 0
                }
            }
        }
    }
}

// MARK: - Audio samples

extension MicrophoneMonitor: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let length = CMBlockBufferGetDataLength(blockBuffer)
        let sampleCount = length / MemoryLayout<Int16>.size
        guard sampleCount > 0 else { return }
        guard let sumOfSquares = Self.sumOfSquares(
            in: blockBuffer,
            length: length,
            sampleCount: sampleCount,
            scratch: &scratchSamples
        ) else { return }

        let meanSquare = Double(sumOfSquares) / Double(sampleCount) / (32_768.0 * 32_768.0)
        let rms = sqrt(meanSquare)
        let decibels = 20.0 * log10(max(rms, 0.000_001))
        // Map -55 dB...0 dB to 0...1. This covers quiet speech through loud input.
        let normalized = Float(min(max((decibels + 55.0) / 55.0, 0.0), 1.0))
        let smoothed = max(normalized, smoothedLevel * 0.82)
        smoothedLevel = smoothed

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastPublishTime >= 1.0 / 30.0 else { return }
        lastPublishTime = now
        DispatchQueue.main.async { [weak self] in
            self?.level = smoothed
        }
    }

    /// Uses the audio block directly when it is contiguous and aligned; otherwise
    /// copies into a reusable scratch buffer. No allocation happens per audio buffer.
    private static func sumOfSquares(
        in blockBuffer: CMBlockBuffer,
        length: Int,
        sampleCount: Int,
        scratch: inout [Int16]
    ) -> Int64? {
        var lengthAtOffset = 0
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<CChar>?
        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: &lengthAtOffset,
            totalLengthOut: &totalLength,
            dataPointerOut: &dataPointer
        )

        if status == kCMBlockBufferNoErr,
           lengthAtOffset == length,
           let dataPointer {
            let rawPointer = UnsafeMutableRawPointer(dataPointer)
            if Int(bitPattern: rawPointer) % MemoryLayout<Int16>.alignment == 0 {
                let samples = UnsafeBufferPointer(
                    start: rawPointer.assumingMemoryBound(to: Int16.self),
                    count: sampleCount
                )
                var sum: Int64 = 0
                for sample in samples {
                    let value = Int64(sample)
                    sum += value * value
                }
                return sum
            }
        }

        if scratch.count < sampleCount {
            scratch = [Int16](repeating: 0, count: sampleCount)
        }
        let copyStatus = scratch.withUnsafeMutableBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: base)
        }
        guard copyStatus == kCMBlockBufferNoErr else { return nil }

        var sum: Int64 = 0
        for index in 0..<sampleCount {
            let value = Int64(scratch[index])
            sum += value * value
        }
        return sum
    }
}
