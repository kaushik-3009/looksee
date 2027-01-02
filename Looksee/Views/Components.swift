import SwiftUI
import AppKit

/// A small circular icon button used on top of the dark camera feed.
struct ControlButton: View {
    let systemName: String
    let help: String
    var isActive: Bool = false
    var size: CGFloat = 32
    var iconSize: CGFloat = 13
    var foreground: Color = .white
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isActive ? Color.black : foreground)
                .frame(width: size, height: size)
                .background(
                    Circle().fill(isActive ? Color.white : Color.white.opacity(hovering ? 0.24 : 0.10))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// A capsule button with white-on-dark styling, used on the camera feed and Snap editor.
struct PillButton: View {
    let title: String
    var systemName: String? = nil
    var prominent: Bool = false
    var compact: Bool = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(prominent ? Color.black : Color.white)
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                Capsule().fill(
                    prominent
                        ? Color.white.opacity(hovering ? 0.92 : 1.0)
                        : Color.white.opacity(hovering ? 0.24 : 0.14)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    Color.white.opacity(prominent ? 0 : 0.14),
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
    }
}

/// Bubble shape for the popover, including a small centered arrow at the top.
struct PopoverBubbleShape: Shape {
    var cornerRadius: CGFloat = 26
    var arrowWidth: CGFloat = 13
    var arrowHeight: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius, (rect.height - arrowHeight) / 2, rect.width / 2)
        let top = rect.minY + arrowHeight
        let bottom = rect.maxY
        let left = rect.minX
        let right = rect.maxX
        let arrowCenter = rect.midX
        let arrowHalf = arrowWidth

        var path = Path()
        path.move(to: CGPoint(x: left + radius, y: top))
        path.addLine(to: CGPoint(x: arrowCenter - arrowHalf - 9, y: top))
        path.addQuadCurve(
            to: CGPoint(x: arrowCenter, y: rect.minY),
            control: CGPoint(x: arrowCenter - arrowHalf + 2, y: top)
        )
        path.addQuadCurve(
            to: CGPoint(x: arrowCenter + arrowHalf + 9, y: top),
            control: CGPoint(x: arrowCenter + arrowHalf - 2, y: top)
        )
        path.addLine(to: CGPoint(x: right - radius, y: top))

        path.addArc(
            center: CGPoint(x: right - radius, y: top + radius),
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: right, y: bottom - radius))
        path.addArc(
            center: CGPoint(x: right - radius, y: bottom - radius),
            radius: radius,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: left + radius, y: bottom))
        path.addArc(
            center: CGPoint(x: left + radius, y: bottom - radius),
            radius: radius,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: left, y: top + radius))
        path.addArc(
            center: CGPoint(x: left + radius, y: top + radius),
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

/// Compact microphone level pill shown at the top-left of the camera feed.
struct MicLevelView: View {
    let level: Float
    let isBlocked: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isBlocked ? "mic.slash.fill" : "waveform")
                .font(.system(size: 11, weight: .semibold))

            if isBlocked {
                Text("Mic off")
                    .font(.system(size: 10.5, weight: .semibold))
            } else {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.20))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0x63E07A), Color(hex: 0xF7D154), Color(hex: 0xFA6B5A)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(3, geo.size.width * CGFloat(min(max(level, 0), 1))))
                    }
                }
                .frame(width: 56, height: 5)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .help(isBlocked ? "Microphone access is off. Use the mic button to retry." : "Microphone input level")
    }
}

/// Observes the microphone itself so its 30 Hz meter updates only redraw this
/// small pill instead of invalidating the entire mirror view hierarchy.
struct MicStatusView: View {
    @ObservedObject var mic: MicrophoneMonitor

    var body: some View {
        let blocked = mic.authorizationStatus == .denied
            || mic.authorizationStatus == .restricted
            || mic.errorMessage != nil
        MicLevelView(level: mic.level, isBlocked: blocked)
    }
}
