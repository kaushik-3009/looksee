import SwiftUI
import AVFoundation
import AppKit
import QuartzCore

/// Hosts an `AVCaptureVideoPreviewLayer` inside SwiftUI.
struct CameraPreviewView: NSViewRepresentable {
    let controller: CameraController

    func makeNSView(context: Context) -> CameraPreviewContainerView {
        let view = CameraPreviewContainerView()
        controller.attachPreviewLayer(view.previewLayer)
        return view
    }

    func updateNSView(_ nsView: CameraPreviewContainerView, context: Context) {}
}

final class CameraPreviewContainerView: NSView {
    // The current SDK requires a non-optional session at init time. The controller
    // attaches the real capture session immediately after creating this view.
    let previewLayer = AVCaptureVideoPreviewLayer(session: AVCaptureSession())

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = bounds
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
    }

    /// Let the SwiftUI overlay receive drags and clicks over the video feed.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
