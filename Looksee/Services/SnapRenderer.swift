import AppKit
import CoreGraphics
import CoreText

/// Draws a Snapshot into a Polaroid-style card: off-white paper, a cropped photo,
/// a handwritten date, a small footer, and any marker strokes on top.
enum SnapRenderer {
    static let canvasWidth: CGFloat = 1000
    static let canvasHeight: CGFloat = 1220
    static let photoRect = CGRect(x: 60, y: 60, width: 880, height: 800)
    static let dateTop: CGFloat = 888
    static let footerTop: CGFloat = 1090
    static let cardCornerRadius: CGFloat = 20
    static let aspectRatio: CGFloat = canvasWidth / canvasHeight
    static let defaultMarkerWidth: CGFloat = 0.009

    // MARK: - Text helpers

    private static let monthDayFormatter = makeFormatter("MMM d")
    private static let longDateFormatter = makeFormatter("MMM d, yyyy")
    private static let filenameFormatter = makeFormatter("yyyy-MM-dd 'at' HH.mm.ss")
    private static let dateFont = NSFont(name: "Noteworthy-Bold", size: 112)
        ?? NSFont.systemFont(ofSize: 112, weight: .bold)
    private static let footerFont = NSFont.monospacedSystemFont(ofSize: 23, weight: .medium)

    static func monthDay(from date: Date) -> String {
        monthDayFormatter.string(from: date)
    }

    static func longDate(from date: Date) -> String {
        longDateFormatter.string(from: date)
    }

    static func footerText(for date: Date) -> String {
        "Looksee · \(longDate(from: date))"
    }

    static func suggestedFilename(for date: Date) -> String {
        "Mirror Snapshot \(filenameFormatter.string(from: date)).png"
    }

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    // MARK: - Export

    static func pngData(from image: CGImage) -> Data? {
        let representation = NSBitmapImageRep(cgImage: image)
        return representation.representation(using: .png, properties: [:])
    }

    // MARK: - Card composition

    static func renderCard(photo: CGImage, strokes: [MarkerStroke], date: Date) -> CGImage? {
        let pixelWidth = Int(canvasWidth)
        let pixelHeight = Int(canvasHeight)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: pixelWidth,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: pixelWidth * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }

        context.clear(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        context.interpolationQuality = .high

        // Paper card.
        let cardRect = CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cardCornerRadius, cornerHeight: cardCornerRadius, transform: nil)
        context.addPath(cardPath)
        context.setFillColor(NSColor(srgbRed: 0.982, green: 0.974, blue: 0.953, alpha: 1).cgColor)
        context.fillPath()

        // Photo with a soft shadow and slightly rounded corners.
        let photoQuartzRect = quartzRect(photoRect)
        let photoClip = CGPath(roundedRect: photoQuartzRect, cornerWidth: 6, cornerHeight: 6, transform: nil)

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -5), blur: 16, color: NSColor.black.withAlphaComponent(0.20).cgColor)
        context.setFillColor(NSColor.black.withAlphaComponent(0.10).cgColor)
        context.addPath(photoClip)
        context.fillPath()
        context.restoreGState()

        if let cropped = aspectFillCrop(photo, targetAspect: photoRect.width / photoRect.height) {
            context.saveGState()
            context.addPath(photoClip)
            context.clip()
            context.draw(cropped, in: photoQuartzRect)
            context.restoreGState()
        }

        // Captions.
        drawCenteredText(
            monthDay(from: date),
            font: Self.dateFont,
            color: MarkerColor.ink.nsColor,
            topY: dateTop,
            tracking: 0,
            in: context
        )
        drawCenteredText(
            footerText(for: date),
            font: Self.footerFont,
            color: NSColor(srgbRed: 0.56, green: 0.54, blue: 0.50, alpha: 1),
            topY: footerTop,
            tracking: 1.2,
            in: context
        )

        // Marker strokes sit on top of everything, so notes can spill onto the paper.
        for stroke in strokes {
            draw(stroke, in: context)
        }

        return context.makeImage()
    }

    // MARK: - Drawing helpers

    private static func draw(_ stroke: MarkerStroke, in context: CGContext) {
        let points = stroke.points.map(quartzPoint)
        guard let first = points.first else { return }
        let lineWidth = max(1, stroke.width * canvasWidth)
        let color = stroke.color.nsColor.cgColor

        context.saveGState()
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        if points.count == 1 {
            let radius = lineWidth / 2
            context.fillEllipse(in: CGRect(x: first.x - radius, y: first.y - radius, width: lineWidth, height: lineWidth))
        } else {
            context.beginPath()
            context.move(to: first)

            if points.count == 2 {
                context.addLine(to: points[1])
            } else {
                // Match the editor's midpoint quadratic smoothing so the exported
                // PNG looks like what the user drew.
                for index in 1..<points.count {
                    let previous = points[index - 1]
                    let current = points[index]
                    let midpoint = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
                    if index == 1 {
                        context.addLine(to: midpoint)
                    } else {
                        context.addQuadCurve(to: midpoint, control: previous)
                    }
                }
                if let last = points.last {
                    context.addLine(to: last)
                }
            }
            context.strokePath()
        }
        context.restoreGState()
    }

    private static func drawCenteredText(
        _ text: String,
        font: NSFont,
        color: NSColor,
        topY: CGFloat,
        tracking: CGFloat,
        in context: CGContext
    ) {
        let ctFont = CTFontCreateWithName(font.fontName as CFString, font.pointSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color.cgColor,
            NSAttributedString.Key(rawValue: kCTKernAttributeName as String): tracking
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])

        guard !bounds.isEmpty else { return }
        let x = (canvasWidth - bounds.width) / 2 - bounds.minX
        let y = (canvasHeight - topY) - bounds.maxY

        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static func aspectFillCrop(_ image: CGImage, targetAspect: CGFloat) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard width > 0, height > 0, targetAspect > 0 else { return image }
        let imageAspect = width / height

        var crop = CGRect(x: 0, y: 0, width: width, height: height)
        if imageAspect > targetAspect {
            let newWidth = height * targetAspect
            crop = CGRect(x: (width - newWidth) / 2, y: 0, width: newWidth, height: height)
        } else if imageAspect < targetAspect {
            let newHeight = width / targetAspect
            crop = CGRect(x: 0, y: (height - newHeight) / 2, width: width, height: newHeight)
        }

        return image.cropping(to: crop.integral) ?? image
    }

    /// Converts a rectangle from top-left layout coordinates into Core Graphics coordinates.
    private static func quartzRect(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: canvasHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts a normalized top-left point into Core Graphics coordinates.
    private static func quartzPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * canvasWidth, y: canvasHeight - point.y * canvasHeight)
    }
}
