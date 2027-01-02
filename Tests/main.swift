import AppKit
import AVFoundation
import CoreGraphics
import CoreImage
import SwiftUI

// Looksee smoke checks. Compiled against the app sources by scripts/test.sh.
// These cover settings persistence, window placement, Snap rendering, snapshot
// orientation, the panel shell, and optional offscreen UI snapshots.

private var failures = 0
private var checks = 0

private func check(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition {
        failures += 1
        print("  FAIL: \(message)")
    }
}

private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
    check(actual == expected, "\(message) (got \(actual), expected \(expected))")
}

private func expectClose(_ actual: CGFloat, _ expected: CGFloat, _ message: String, tolerance: CGFloat = 0.51) {
    check(abs(actual - expected) <= tolerance, "\(message) (got \(actual), expected \(expected))")
}

private func section(_ name: String) {
    print("• \(name)")
}

private func pumpRunLoop(_ seconds: TimeInterval = 0.15) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

private func makeDefaults(_ name: String) -> (UserDefaults, String) {
    let suite = "looksee.tests.\(name)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (defaults, suite)
}

private func makeTestImage(width: Int = 400, height: Int = 300) -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let colors = [
        CGColor(red: 0.86, green: 0.42, blue: 0.36, alpha: 1),
        CGColor(red: 0.24, green: 0.42, blue: 0.62, alpha: 1)
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1])!
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: CGFloat(height)),
        end: CGPoint(x: CGFloat(width), y: 0),
        options: []
    )
    context.setFillColor(CGColor(red: 0.95, green: 0.88, blue: 0.76, alpha: 1))
    context.fillEllipse(in: CGRect(x: CGFloat(width) * 0.3, y: CGFloat(height) * 0.25, width: CGFloat(width) * 0.4, height: CGFloat(height) * 0.5))
    return context.makeImage()!
}

private func samplePixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
    var pixel = [UInt8](repeating: 0, count: 4)
    let width = image.width
    let height = image.height
    let context = CGContext(
        data: &pixel,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .none
    context.translateBy(x: -CGFloat(x), y: -CGFloat(height - 1 - y))
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
}

private func closeEnough(_ value: Int, _ expected: Int, tolerance: Int = 12) -> Bool {
    abs(value - expected) <= tolerance
}

private func makePixelBuffer(width: Int, height: Int) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    let attributes: [String: Any] = [
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
    ]
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        attributes as CFDictionary,
        &buffer
    )
    precondition(status == kCVReturnSuccess && buffer != nil)
    let pixelBuffer = buffer!
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    let base = CVPixelBufferGetBaseAddress(pixelBuffer)!
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    let bytes = base.assumingMemoryBound(to: UInt8.self)

    // B, G, R, A
    let red: [UInt8] = [0, 0, 255, 255]
    let green: [UInt8] = [0, 255, 0, 255]
    let blue: [UInt8] = [255, 0, 0, 255]
    let white: [UInt8] = [255, 255, 255, 255]

    for y in 0..<height {
        for x in 0..<width {
            let color: [UInt8]
            switch (x < width / 2, y < height / 2) {
            case (true, true): color = red
            case (false, true): color = green
            case (true, false): color = blue
            case (false, false): color = white
            }
            let offset = y * bytesPerRow + x * 4
            bytes[offset] = color[0]
            bytes[offset + 1] = color[1]
            bytes[offset + 2] = color[2]
            bytes[offset + 3] = color[3]
        }
    }
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
    return pixelBuffer
}

private func renderPNG<V: View>(_ view: V, size: CGSize, appearance: NSAppearance.Name = .aqua, to url: URL) {
    let hosting = NSHostingView(rootView: view)
    hosting.frame = NSRect(origin: .zero, size: size)
    hosting.appearance = NSAppearance(named: appearance)

    let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.isOpaque = false
    window.backgroundColor = .clear
    window.contentView = hosting
    window.setFrameOrigin(NSPoint(x: -6000, y: -6000))
    window.orderFrontRegardless()
    hosting.layoutSubtreeIfNeeded()
    pumpRunLoop(0.35)

    let scale: CGFloat = 2
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = size
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let cgContext = graphics.cgContext
    // Layer rendering uses the AppKit flipped orientation; flip it back for PNG.
    cgContext.translateBy(x: 0, y: size.height)
    cgContext.scaleBy(x: 1, y: -1)
    hosting.layer?.render(in: cgContext)
    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: url)
    }
    window.orderOut(nil)
}

// MARK: - Main

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

var snapshotDirectory: URL?
if let index = CommandLine.arguments.firstIndex(of: "--snapshots"),
   index + 1 < CommandLine.arguments.count {
    snapshotDirectory = URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: snapshotDirectory!, withIntermediateDirectories: true)
}

section("Settings defaults, validation, and persistence")
do {
    let (defaults, suite) = makeDefaults("defaults")
    let settings = AppSettings(defaults: defaults)
    expectEqual(settings.mirrorVideo, true, "mirrorVideo default")
    expectEqual(settings.rotation, 0, "rotation default")
    expectEqual(settings.windowMode, .popover, "windowMode default")
    expectEqual(settings.windowMask, .rounded, "windowMask default")
    expectEqual(settings.lockAspectRatio, true, "lockAspectRatio default")
    expectEqual(settings.keepInFront, true, "keepInFront default")
    expectEqual(settings.closeWhenUnfocused, false, "closeWhenUnfocused default")
    expectEqual(settings.windowAnchor, .topCenter, "windowAnchor default")
    expectEqual(settings.menuBarIcon, .camera, "menuBarIcon default")
    expectEqual(settings.snapDestination, .photos, "snapDestination default")
    expectEqual(settings.reactionsEnabled, false, "reactions default")

    settings.selectedCameraID = "camera-2"
    settings.selectedMicrophoneID = "mic-2"
    settings.mirrorVideo = false
    settings.rotation = 270
    settings.windowMode = .smart
    settings.windowMask = .circle
    settings.lockAspectRatio = false
    settings.keepInFront = false
    settings.closeWhenUnfocused = true
    settings.windowAnchor = .bottomRight
    settings.menuBarIcon = .viewfinder
    settings.notchTriggerEnabled = true
    settings.micCheckEnabled = true
    settings.reactionsEnabled = true
    settings.snapDestination = .folder
    settings.lastSnapFolder = "/tmp"

    let reloaded = AppSettings(defaults: defaults)
    expectEqual(reloaded.selectedCameraID, "camera-2", "camera persists")
    expectEqual(reloaded.selectedMicrophoneID, "mic-2", "microphone persists")
    expectEqual(reloaded.mirrorVideo, false, "mirror persists")
    expectEqual(reloaded.rotation, 270, "rotation persists")
    expectEqual(reloaded.windowMode, .smart, "mode persists")
    expectEqual(reloaded.windowMask, .circle, "mask persists")
    expectEqual(reloaded.lockAspectRatio, false, "aspect lock persists")
    expectEqual(reloaded.keepInFront, false, "keep in front persists")
    expectEqual(reloaded.closeWhenUnfocused, true, "close when unfocused persists")
    expectEqual(reloaded.windowAnchor, .bottomRight, "anchor persists")
    expectEqual(reloaded.menuBarIcon, .viewfinder, "menu icon persists")
    expectEqual(reloaded.notchTriggerEnabled, true, "notch trigger persists")
    expectEqual(reloaded.micCheckEnabled, true, "mic check persists")
    expectEqual(reloaded.reactionsEnabled, true, "reactions persists")
    expectEqual(reloaded.snapDestination, .folder, "snap destination persists")
    expectEqual(reloaded.lastSnapFolder, "/tmp", "last folder persists")

    defaults.set(45, forKey: "looksee.rotation")
    expectEqual(AppSettings(defaults: defaults).rotation, 0, "invalid rotation falls back to 0")
    defaults.removePersistentDomain(forName: suite)
}

section("Menu bar icons")
do {
    let icons = MenuBarIcon.allCases
    expectEqual(icons.count, 18, "menu bar icon count")
    check(Set(icons.map(\.symbolName)).count == icons.count, "menu bar symbols are unique")
    check(Set(icons.map(\.title)).count == icons.count, "menu bar titles are unique")
    for icon in icons {
        check(!icon.title.isEmpty, "menu bar icon has a title")
        check(NSImage(systemSymbolName: icon.symbolName, accessibilityDescription: nil) != nil, "menu bar symbol \(icon.symbolName) resolves")
    }
    expectEqual(MenuBarIcon(rawValue: "webcam"), .webcam, "menu bar icon raw values stay stable")
}

do {
    let (defaults, suite) = makeDefaults("migration")
    defaults.set(false, forKey: "hmc.mirrorVideo")
    defaults.set("smart", forKey: "hmc.windowMode")
    defaults.set("orbit", forKey: "hmc.menuBarIcon")
    let settings = AppSettings(defaults: defaults, domainName: suite)
    expectEqual(settings.mirrorVideo, false, "legacy mirror preference migrates")
    expectEqual(settings.windowMode, .smart, "legacy window mode migrates")
    expectEqual(settings.menuBarIcon, .camera, "invalid legacy icon falls back")
    defaults.set(true, forKey: "looksee.mirrorVideo")
    expectEqual(AppSettings(defaults: defaults, domainName: suite).mirrorVideo, true, "new key wins over legacy")
    defaults.removePersistentDomain(forName: suite)
}

section("Window anchors")
do {
    let frame = NSRect(x: 0, y: 0, width: 1440, height: 875)
    let size = NSSize(width: 480, height: 320)
    let origins = WindowAnchor.allCases.map { $0.origin(in: frame, size: size) }
    check(Set(origins.map { "\($0.x),\($0.y)" }).count == 9, "all nine anchors produce unique origins")
    let topLeft = WindowAnchor.topLeft.origin(in: frame, size: size)
    expectClose(topLeft.x, 28, "top-left x")
    expectClose(topLeft.y, 527, "top-left y")
    let bottomRight = WindowAnchor.bottomRight.origin(in: frame, size: size)
    expectClose(bottomRight.x, 932, "bottom-right x")
    expectClose(bottomRight.y, 28, "bottom-right y")
    let center = WindowAnchor.center.origin(in: frame, size: size)
    expectClose(center.x, 480, "center x")
    expectClose(center.y, 277.5, "center y")
    for origin in origins {
        check(origin.x >= frame.minX && origin.y >= frame.minY, "anchor stays inside frame minimum")
        check(origin.x + size.width <= frame.maxX && origin.y + size.height <= frame.maxY, "anchor stays inside frame maximum")
    }
}

section("Snap renderer")
do {
    let image = makeTestImage()
    let date = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 in UTC-independent form
    check(SnapRenderer.suggestedFilename(for: date).hasPrefix("Mirror Snapshot "), "snapshot filename prefix")
    check(SnapRenderer.suggestedFilename(for: date).hasSuffix(".png"), "snapshot filename extension")
    check(SnapRenderer.footerText(for: date).hasPrefix("Looksee · "), "footer branding")
    check(SnapRenderer.footerText(for: date).count > "Looksee · ".count, "footer includes date")

    guard let plain = SnapRenderer.renderCard(photo: image, strokes: [], date: date) else {
        check(false, "render card without strokes")
        exit(1)
    }
    expectEqual(plain.width, 1000, "card width")
    expectEqual(plain.height, 1220, "card height")
    check(SnapRenderer.pngData(from: plain) != nil, "PNG encoding")

    let paperPixel = samplePixel(plain, x: 30, y: 600)
    check(paperPixel.r > 240 && paperPixel.g > 235 && paperPixel.b > 225, "card paper color")

    let strokes = [
        MarkerStroke(points: [CGPoint(x: 0.3, y: 0.3)], color: .blue, width: SnapRenderer.defaultMarkerWidth),
        MarkerStroke(
            points: [
                CGPoint(x: 0.2, y: 0.55),
                CGPoint(x: 0.35, y: 0.68),
                CGPoint(x: 0.5, y: 0.55),
                CGPoint(x: 0.65, y: 0.68),
                CGPoint(x: 0.8, y: 0.55)
            ],
            color: .red,
            width: SnapRenderer.defaultMarkerWidth
        )
    ]
    guard let marked = SnapRenderer.renderCard(photo: image, strokes: strokes, date: date),
          let markedData = SnapRenderer.pngData(from: marked),
          let plainData = SnapRenderer.pngData(from: plain) else {
        check(false, "render marked card")
        exit(1)
    }
    check(markedData != plainData, "marker strokes change exported card")
    let dotPixel = samplePixel(marked, x: 300, y: 366)
    check(dotPixel.b > 180 && dotPixel.r < 120, "marker dot is drawn at normalized coordinates")
}

section("Snapshot orientation and mirroring")
do {
    let buffer = makePixelBuffer(width: 64, height: 32)

    let plain = CameraController.makeSnapshot(from: buffer, mirror: false, rotation: 0)!
    expectEqual(plain.width, 64, "plain snapshot width")
    expectEqual(plain.height, 32, "plain snapshot height")
    let tl = samplePixel(plain, x: 4, y: 4)
    let tr = samplePixel(plain, x: 60, y: 4)
    let bl = samplePixel(plain, x: 4, y: 28)
    check(closeEnough(tl.r, 255) && closeEnough(tl.g, 0) && closeEnough(tl.b, 0), "top-left is red")
    check(closeEnough(tr.g, 255) && closeEnough(tr.r, 0), "top-right is green")
    check(closeEnough(bl.b, 255) && closeEnough(bl.r, 0), "bottom-left is blue")

    let mirrored = CameraController.makeSnapshot(from: buffer, mirror: true, rotation: 0)!
    let mtr = samplePixel(mirrored, x: 60, y: 4)
    let mtl = samplePixel(mirrored, x: 4, y: 4)
    check(closeEnough(mtr.r, 255) && closeEnough(mtr.g, 0), "mirror moves red to top-right")
    check(closeEnough(mtl.g, 255), "mirror moves green to top-left")

    let rotated = CameraController.makeSnapshot(from: buffer, mirror: false, rotation: 90)!
    expectEqual(rotated.width, 32, "90° snapshot width")
    expectEqual(rotated.height, 64, "90° snapshot height")
    let rtl = samplePixel(rotated, x: 4, y: 4)
    let rtr = samplePixel(rotated, x: 28, y: 4)
    check(closeEnough(rtl.b, 255) && closeEnough(rtl.r, 0), "90° rotation puts blue at top-left")
    check(closeEnough(rtr.r, 255), "90° rotation puts red at top-right")

    let upsideDown = CameraController.makeSnapshot(from: buffer, mirror: false, rotation: 180)!
    let utl = samplePixel(upsideDown, x: 4, y: 4)
    check(closeEnough(utl.r, 255), "180° rotation puts original bottom-right at top-left")

    guard let plainPNG = SnapRenderer.pngData(from: plain) else {
        check(false, "encode snapshot for photo pipeline")
        exit(1)
    }
    let decoded = CameraController.makeSnapshot(fromPhotoData: plainPNG, mirror: true, rotation: 0)!
    expectEqual(decoded.width, 64, "photo snapshot width")
    expectEqual(decoded.height, 32, "photo snapshot height")
    let decodedTR = samplePixel(decoded, x: 60, y: 4)
    check(closeEnough(decodedTR.r, 255) && closeEnough(decodedTR.g, 0), "photo snapshot mirrors")

    let bounded = CameraController.makeSnapshot(fromPhotoData: plainPNG, mirror: false, rotation: 0, maxPixelSize: 32)!
    expectEqual(bounded.width, 32, "photo snapshot max edge limits width")
    expectEqual(bounded.height, 16, "photo snapshot max edge keeps aspect ratio")

    let unbounded = CameraController.makeSnapshot(fromPhotoData: plainPNG, mirror: false, rotation: 0)!
    expectEqual(unbounded.width, 64, "small photo snapshot is not upscaled")
}

section("Panel shell and snap editing window")
do {
    let (defaults, suite) = makeDefaults("panel")
    let settings = AppSettings(defaults: defaults)
    let camera = CameraController()
    let mic = MicrophoneMonitor()
    let model = AppModel(settings: settings, camera: camera, mic: mic)
    let controller = PanelController(model: model)
    if let screen = NSScreen.main ?? NSScreen.screens.first {
    controller.anchorProvider = {
        (rect: NSRect(x: screen.visibleFrame.midX - 12, y: screen.visibleFrame.maxY - 24, width: 24, height: 24), screen: screen)
    }

    settings.windowMode = .popover
    settings.windowMask = .rounded
    controller.show()
    expectEqual(controller.isVisible, true, "popover shows")
    expectEqual(controller.panel.frame.width, 420, "popover width")
    expectEqual(controller.panel.frame.height, 300, "popover height")
    expectClose(controller.panel.frame.maxY, screen.visibleFrame.maxY, "popover sits flush under the menu bar")
    controller.close()
    expectEqual(controller.isVisible, false, "popover closes")

    settings.windowMask = .circle
    controller.show()
    expectEqual(controller.panel.frame.width, 420, "circle popover width")
    expectEqual(controller.panel.frame.height, 420, "circle popover height")
    controller.close()

    settings.windowMode = .smart
    settings.windowMask = .rounded
    settings.windowAnchor = .bottomRight
    settings.lockAspectRatio = true
    settings.selectedDisplayID = nil
    controller.show()
    let expectedOrigin = WindowAnchor.bottomRight.origin(in: screen.visibleFrame, size: NSSize(width: 480, height: 320))
    expectEqual(controller.panel.frame.width, 480, "smart window width")
    expectEqual(controller.panel.frame.height, 320, "smart window height")
    expectClose(controller.panel.frame.minX, expectedOrigin.x, "smart window anchor x")
    expectClose(controller.panel.frame.minY, expectedOrigin.y, "smart window anchor y")
    check(controller.panel.styleMask.contains(.resizable), "smart window is resizable")

    let draft = SnapDraft(image: makeTestImage())
    model.snapDraft = draft
    pumpRunLoop(0.4)
    expectEqual(controller.panel.frame.width, 560, "snap editor width")
    expectEqual(controller.panel.frame.height, 700, "snap editor height")

    model.discardSnap()
    pumpRunLoop(0.4)
    expectEqual(controller.panel.frame.width, 480, "smart window width restores after snap")
    expectEqual(controller.panel.frame.height, 320, "smart window height restores after snap")

    settings.windowMask = .circle
    pumpRunLoop(0.4)
    expectEqual(controller.panel.frame.width, controller.panel.frame.height, "circle mask keeps smart window square")

    model.snapDraft = draft
    controller.close()
    check(model.snapDraft == nil, "closing discards an in-progress snap")
    check(model.toast == nil, "closing clears toasts")
    expectEqual(controller.isVisible, false, "smart window closes")
    } else {
        print("  (panel checks skipped: no display)")
    }
    if let notchScreen = NSScreen.screenWithNotch, let notchRect = NotchTriggerController.triggerRect(for: notchScreen) {
        check(notchRect.width > 40, "notch trigger strip has a usable width")
        check(notchRect.maxY <= notchScreen.frame.maxY + 1, "notch trigger stays in the menu bar")
    }
    defaults.removePersistentDomain(forName: suite)
}

if let snapshotDirectory {
    section("Offscreen UI snapshots")
    let (defaults, suite) = makeDefaults("snapshots")
    let settings = AppSettings(defaults: defaults)
    settings.micCheckEnabled = true
    let camera = CameraController()
    let mic = MicrophoneMonitor()
    let model = AppModel(settings: settings, camera: camera, mic: mic)
    let actions = SettingsActions()
    let viewSize = CGSize(width: 780, height: 580)

    for tab in SettingsTab.allCases {
        let view = SettingsView(
            settings: settings,
            camera: camera,
            mic: mic,
            actions: actions,
            initialTab: tab
        )
        renderPNG(view, size: viewSize, to: snapshotDirectory.appendingPathComponent("settings-\(tab.rawValue).png"))
        renderPNG(view, size: viewSize, appearance: .darkAqua, to: snapshotDirectory.appendingPathComponent("settings-\(tab.rawValue)-dark.png"))
    }

    let draft = SnapDraft(image: makeTestImage(width: 960, height: 720))
    let editor = SnapEditorView(model: model, settings: settings, draft: draft)
        .frame(width: 560, height: 700)
    renderPNG(editor, size: CGSize(width: 560, height: 700), to: snapshotDirectory.appendingPathComponent("snap-editor-photos-default.png"))

    settings.snapDestination = .folder
    let folderEditor = SnapEditorView(model: model, settings: settings, draft: draft)
        .frame(width: 560, height: 700)
    renderPNG(folderEditor, size: CGSize(width: 560, height: 700), to: snapshotDirectory.appendingPathComponent("snap-editor-folder-default.png"))
    settings.snapDestination = .photos

    let mirror = MirrorRootView(model: model, actions: MirrorActions())
        .frame(width: 420, height: 300)
    renderPNG(mirror, size: CGSize(width: 420, height: 300), to: snapshotDirectory.appendingPathComponent("mirror-root.png"))

    settings.windowMask = .circle
    let circleMirror = MirrorRootView(model: model, actions: MirrorActions())
        .frame(width: 420, height: 420)
    renderPNG(circleMirror, size: CGSize(width: 420, height: 420), to: snapshotDirectory.appendingPathComponent("mirror-root-circle.png"))
    settings.windowMask = .rounded

    defaults.removePersistentDomain(forName: suite)
}

print("")
if failures == 0 {
    print("All \(checks) checks passed.")
    exit(0)
} else {
    print("\(failures) of \(checks) checks failed.")
    exit(1)
}
