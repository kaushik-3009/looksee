import AppKit
import AVFoundation
import SwiftUI

// MARK: - Window options

enum WindowMode: String, CaseIterable, Identifiable, Codable {
    case popover
    case smart

    var id: String { rawValue }

    var title: String {
        switch self {
        case .popover: return "Popover"
        case .smart: return "Smart Window"
        }
    }

    var subtitle: String {
        switch self {
        case .popover: return "A quick bubble that sits under the menu bar icon."
        case .smart: return "A resizable, draggable window that can stay on top."
        }
    }

    var symbolName: String {
        switch self {
        case .popover: return "rectangle"
        case .smart: return "macwindow"
        }
    }
}

enum WindowMask: String, CaseIterable, Identifiable, Codable {
    case rounded
    case square
    case circle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rounded: return "Rounded"
        case .square: return "Square"
        case .circle: return "Circle"
        }
    }

    var detail: String {
        switch self {
        case .rounded: return "A soft bubble shape"
        case .square: return "Sharp corners for a clean crop"
        case .circle: return "A round camera bubble for recordings"
        }
    }

    var symbolName: String {
        switch self {
        case .rounded: return "app"
        case .square: return "square"
        case .circle: return "circle"
        }
    }
}

/// The nine places where a Smart Window can first appear on its display.
/// Order matters: the settings grid lays these out row by row from the top.
enum WindowAnchor: String, CaseIterable, Identifiable, Codable {
    case topLeft
    case topCenter
    case topRight
    case centerLeft
    case center
    case centerRight
    case bottomLeft
    case bottomCenter
    case bottomRight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topCenter: return "Top Center"
        case .topRight: return "Top Right"
        case .centerLeft: return "Middle Left"
        case .center: return "Center"
        case .centerRight: return "Middle Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomCenter: return "Bottom Center"
        case .bottomRight: return "Bottom Right"
        }
    }

    var column: Int {
        switch self {
        case .topLeft, .centerLeft, .bottomLeft: return 0
        case .topCenter, .center, .bottomCenter: return 1
        case .topRight, .centerRight, .bottomRight: return 2
        }
    }

    var row: Int {
        switch self {
        case .topLeft, .topCenter, .topRight: return 0
        case .centerLeft, .center, .centerRight: return 1
        case .bottomLeft, .bottomCenter, .bottomRight: return 2
        }
    }

    /// Returns the bottom-left origin for a window of `size` inside `visibleFrame`.
    func origin(in visibleFrame: NSRect, size: NSSize, margin: CGFloat = 28) -> NSPoint {
        let usableWidth = max(visibleFrame.width - size.width - margin * 2, 0)
        let usableHeight = max(visibleFrame.height - size.height - margin * 2, 0)
        let x = visibleFrame.minX + margin + usableWidth * CGFloat(column) / 2
        let y = visibleFrame.maxY - margin - size.height - usableHeight * CGFloat(row) / 2
        return NSPoint(x: round(x), y: round(y))
    }
}

enum MenuBarIcon: String, CaseIterable, Identifiable, Codable {
    case camera
    case cameraFill
    case webcam
    case video
    case videoFill
    case viewfinder
    case photo
    case eye
    case cameraCircle
    case cameraCircleFill
    case cameraViewfinder
    case shutter
    case aperture
    case portrait
    case portraitCircle
    case eyeFill
    case camcorderCircle
    case photoCircle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .camera: return "Camera"
        case .cameraFill: return "Solid Camera"
        case .webcam: return "Webcam"
        case .video: return "Camcorder"
        case .videoFill: return "Solid Camcorder"
        case .viewfinder: return "Viewfinder"
        case .photo: return "Photo"
        case .eye: return "Eye"
        case .cameraCircle: return "Camera Badge"
        case .cameraCircleFill: return "Solid Camera Badge"
        case .cameraViewfinder: return "Camera Frame"
        case .shutter: return "Shutter"
        case .aperture: return "Aperture"
        case .portrait: return "Portrait"
        case .portraitCircle: return "Portrait Circle"
        case .eyeFill: return "Solid Eye"
        case .camcorderCircle: return "Camcorder Badge"
        case .photoCircle: return "Photo Badge"
        }
    }

    var symbolName: String {
        switch self {
        case .camera: return "camera"
        case .cameraFill: return "camera.fill"
        case .webcam: return "web.camera"
        case .video: return "video"
        case .videoFill: return "video.fill"
        case .viewfinder: return "viewfinder"
        case .photo: return "photo.on.rectangle"
        case .eye: return "eye"
        case .cameraCircle: return "camera.circle"
        case .cameraCircleFill: return "camera.circle.fill"
        case .cameraViewfinder: return "camera.viewfinder"
        case .shutter: return "camera.shutter.button"
        case .aperture: return "camera.aperture"
        case .portrait: return "person.crop.square"
        case .portraitCircle: return "person.crop.circle"
        case .eyeFill: return "eye.fill"
        case .camcorderCircle: return "video.circle.fill"
        case .photoCircle: return "photo.circle"
        }
    }
}

enum SnapDestination: String, CaseIterable, Identifiable, Codable {
    case photos
    case folder

    var id: String { rawValue }

    var title: String {
        switch self {
        case .photos: return "Photos"
        case .folder: return "Folder"
        }
    }
}

// MARK: - Snaps

enum MarkerColor: String, CaseIterable, Identifiable {
    case ink
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ink: return "Black"
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .white: return "White"
        }
    }

    var nsColor: NSColor {
        switch self {
        case .ink: return NSColor(srgbRed: 0.11, green: 0.10, blue: 0.09, alpha: 1)
        case .red: return NSColor(srgbRed: 0.93, green: 0.22, blue: 0.20, alpha: 1)
        case .orange: return NSColor(srgbRed: 0.98, green: 0.55, blue: 0.17, alpha: 1)
        case .yellow: return NSColor(srgbRed: 0.99, green: 0.82, blue: 0.20, alpha: 1)
        case .green: return NSColor(srgbRed: 0.23, green: 0.72, blue: 0.40, alpha: 1)
        case .blue: return NSColor(srgbRed: 0.18, green: 0.50, blue: 0.96, alpha: 1)
        case .purple: return NSColor(srgbRed: 0.58, green: 0.36, blue: 0.92, alpha: 1)
        case .white: return NSColor(srgbRed: 0.98, green: 0.98, blue: 0.96, alpha: 1)
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

/// A marker stroke in normalized card coordinates. (0, 0) is the top-left corner.
struct MarkerStroke: Identifiable, Equatable {
    let id: UUID
    var points: [CGPoint]
    var color: MarkerColor
    /// Line width relative to the card width.
    var width: CGFloat

    init(id: UUID = UUID(), points: [CGPoint], color: MarkerColor, width: CGFloat) {
        self.id = id
        self.points = points
        self.color = color
        self.width = width
    }
}

struct SnapDraft: Identifiable {
    let id: UUID
    let image: CGImage
    let createdAt: Date

    init(id: UUID = UUID(), image: CGImage, createdAt: Date = Date()) {
        self.id = id
        self.image = image
        self.createdAt = createdAt
    }
}

// MARK: - Devices

struct CameraOption: Identifiable, Hashable {
    let id: String
    let name: String
}

struct AudioInputOption: Identifiable, Hashable {
    let id: String
    let name: String
}

struct DisplayOption: Identifiable, Hashable {
    let id: String
    let displayID: UInt32?
    let name: String

    static func current() -> [DisplayOption] {
        let screens = NSScreen.screens
        let sorted = screens.sorted { $0.frame.minX < $1.frame.minX }
        var nameCounts: [String: Int] = [:]
        for screen in screens {
            nameCounts[screen.localizedName, default: 0] += 1
        }

        return screens.compactMap { screen in
            guard let id = screen.displayID else { return nil }
            var name = screen.localizedName
            if (nameCounts[name] ?? 0) > 1, let rank = sorted.firstIndex(where: { $0 === screen }) {
                if rank == 0 {
                    name += " (Left)"
                } else if rank == sorted.count - 1 {
                    name += " (Right)"
                } else {
                    name += " (Display \(rank + 1))"
                }
            }
            return DisplayOption(id: String(id), displayID: id, name: name)
        }
    }
}

// MARK: - Reactions

enum MirrorReaction: String, CaseIterable, Identifiable {
    case thumbsUp
    case thumbsDown
    case heart
    case balloons
    case confetti
    case rain
    case fireworks
    case lasers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thumbsUp: return "Thumbs Up"
        case .thumbsDown: return "Thumbs Down"
        case .heart: return "Heart"
        case .balloons: return "Balloons"
        case .confetti: return "Confetti"
        case .rain: return "Rain"
        case .fireworks: return "Fireworks"
        case .lasers: return "Lasers"
        }
    }

    var symbolName: String {
        switch self {
        case .thumbsUp: return "hand.thumbsup"
        case .thumbsDown: return "hand.thumbsdown"
        case .heart: return "heart"
        case .balloons: return "balloon"
        case .confetti: return "party.popper"
        case .rain: return "cloud.rain"
        case .fireworks: return "sparkles"
        case .lasers: return "wand.and.rays"
        }
    }

    var avType: AVCaptureReactionType {
        switch self {
        case .thumbsUp: return .thumbsUp
        case .thumbsDown: return .thumbsDown
        case .heart: return .heart
        case .balloons: return .balloons
        case .confetti: return .confetti
        case .rain: return .rain
        case .fireworks: return .fireworks
        case .lasers: return .lasers
        }
    }
}

// MARK: - Helpers

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (deviceDescription[key] as? NSNumber)?.uint32Value
    }

    var hasNotch: Bool {
        safeAreaInsets.top > 0 && auxiliaryTopLeftArea != nil && auxiliaryTopRightArea != nil
    }

    static var screenWithNotch: NSScreen? {
        screens.first(where: { $0.hasNotch })
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}
