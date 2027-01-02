import SwiftUI
import AppKit
import Photos
import UniformTypeIdentifiers

/// Polaroid-style Snap editor: draw with a marker, then copy or save the finished card.
struct SnapEditorView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    let draft: SnapDraft

    @State private var strokes: [MarkerStroke] = []
    @State private var currentStroke: MarkerStroke?
    @State private var selectedColor: MarkerColor = .ink
    @State private var statusText: String?
    @State private var statusIsError = false
    @State private var isSaving = false

    init(model: AppModel, settings: AppSettings, draft: SnapDraft) {
        _model = ObservedObject(wrappedValue: model)
        _settings = ObservedObject(wrappedValue: settings)
        self.draft = draft
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x2C2520), Color(hex: 0x171412)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 12) {
                topBar

                GeometryReader { geo in
                    let size = fittedCardSize(in: geo.size)
                    PolaroidCardView(
                        image: draft.image,
                        date: draft.createdAt,
                        strokes: strokes,
                        currentStroke: currentStroke,
                        onChanged: handleDrawChanged,
                        onEnded: handleDrawEnded
                    )
                    .frame(width: size.width, height: size.height)
                    .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                bottomBar
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack(spacing: 8) {
            ControlButton(systemName: "xmark", help: "Discard Snap", action: { model.discardSnap() })

            VStack(alignment: .leading, spacing: 1) {
                Text("Snap")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Draw with the marker, then save.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            ControlButton(systemName: "doc.on.doc", help: "Copy Snap", action: copyToPasteboard)

            if settings.snapDestination == .folder {
                ControlButton(systemName: "photo", help: "Save to Photos", action: saveToPhotos)
                PillButton(title: "Save to Folder…", systemName: "folder", prominent: true, compact: true, action: saveToFolder)
            } else {
                ControlButton(systemName: "folder", help: "Save to Folder…", action: saveToFolder)
                PillButton(title: "Save to Photos", systemName: "photo", prominent: true, compact: true, action: saveToPhotos)
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 6) {
            ForEach(MarkerColor.allCases) { color in
                Button {
                    selectedColor = color
                } label: {
                    Circle()
                        .fill(color.color)
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle().strokeBorder(
                                Color.white.opacity(selectedColor == color ? 1 : 0),
                                lineWidth: 2
                            )
                        )
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                        .frame(width: 24, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(color.title)
                .accessibilityLabel(color.title)
                .accessibilityAddTraits(selectedColor == color ? .isSelected : [])
            }

            Divider()
                .frame(height: 18)
                .overlay(Color.white.opacity(0.18))
                .padding(.horizontal, 2)

            ControlButton(systemName: "arrow.uturn.backward", help: "Undo Marker Stroke", size: 28, iconSize: 11) {
                undo()
            }
            .disabled(strokes.isEmpty)
            .opacity(strokes.isEmpty ? 0.4 : 1)

            ControlButton(systemName: "trash", help: "Clear Marker", size: 28, iconSize: 11) {
                clear()
            }
            .disabled(strokes.isEmpty)
            .opacity(strokes.isEmpty ? 0.4 : 1)

            Spacer(minLength: 2)

            if let statusText {
                Text(statusText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(statusIsError ? Color(hex: 0xFFB25C) : Color(hex: 0x8BE28F))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text("Marker")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.4))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.32)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }

    private func fittedCardSize(in available: CGSize) -> CGSize {
        let aspect = SnapRenderer.aspectRatio
        guard available.width > 0, available.height > 0 else { return .zero }
        let widthFromHeight = available.height * aspect
        if widthFromHeight <= available.width {
            return CGSize(width: widthFromHeight, height: available.height)
        }
        return CGSize(width: available.width, height: available.width / aspect)
    }

    // MARK: - Drawing

    private var allStrokes: [MarkerStroke] {
        var all = strokes
        if let currentStroke {
            all.append(currentStroke)
        }
        return all
    }

    private func handleDrawChanged(location: CGPoint, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let point = CGPoint(
            x: min(max(location.x / size.width, 0), 1),
            y: min(max(location.y / size.height, 0), 1)
        )

        if var stroke = currentStroke {
            if let last = stroke.points.last {
                let dx = (point.x - last.x) * size.width
                let dy = (point.y - last.y) * size.height
                if hypot(dx, dy) < 1.2 { return }
            }
            stroke.points.append(point)
            currentStroke = stroke
        } else {
            currentStroke = MarkerStroke(points: [point], color: selectedColor, width: SnapRenderer.defaultMarkerWidth)
        }

        if statusText != nil {
            statusText = nil
        }
    }

    private func handleDrawEnded(size: CGSize) {
        if let stroke = currentStroke {
            strokes.append(stroke)
        }
        currentStroke = nil
    }

    private func undo() {
        if !strokes.isEmpty {
            strokes.removeLast()
        }
        currentStroke = nil
        statusText = nil
    }

    private func clear() {
        strokes.removeAll()
        currentStroke = nil
        statusText = nil
    }

    // MARK: - Saving

    private func setStatus(_ text: String?, isError: Bool = false) {
        statusText = text
        statusIsError = isError
    }

    private func copyToPasteboard() {
        let photo = draft.image
        let strokes = allStrokes
        let date = draft.createdAt

        DispatchQueue.global(qos: .userInitiated).async {
            let rendered = SnapRenderer.renderCard(photo: photo, strokes: strokes, date: date)
            DispatchQueue.main.async {
                guard let rendered else {
                    setStatus("Couldn't render the Snap", isError: true)
                    return
                }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                let nsImage = NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height))
                let objects: [NSPasteboardWriting] = [nsImage]
                let copied = pasteboard.writeObjects(objects)
                setStatus(copied ? "Copied" : "Couldn't copy", isError: !copied)
                model.showToast(copied ? "Snap copied to the clipboard" : "Could not copy the Snap")
            }
        }
    }

    private func saveToPhotos() {
        guard !isSaving else { return }
        isSaving = true
        setStatus("Saving…", isError: false)

        let photo = draft.image
        let strokes = allStrokes
        let date = draft.createdAt

        // Card composition and PNG encoding are image work, not UI work. Keep the
        // editor responsive even for Snaps with lots of marker strokes.
        DispatchQueue.global(qos: .userInitiated).async {
            let data = SnapRenderer.renderCard(photo: photo, strokes: strokes, date: date)
                .flatMap { SnapRenderer.pngData(from: $0) }
            DispatchQueue.main.async {
                guard model.snapDraft?.id == draft.id else { return }
                guard let data else {
                    finishSaving("Couldn't render the Snap", isError: true)
                    return
                }
                saveToPhotos(data: data)
            }
        }
    }

    private func saveToPhotos(data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { authorization in
            guard authorization == .authorized || authorization == .limited else {
                DispatchQueue.main.async {
                    self.finishSaving("Photos access is off", isError: true)
                    self.model.showToast("Allow Photos access in System Settings to save Snaps.")
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
            }, completionHandler: { success, _ in
                DispatchQueue.main.async {
                    self.finishSaving(success ? "Saved to Photos" : "Couldn't save", isError: !success)
                    if success {
                        self.model.showToast("Snap saved to Photos")
                    } else {
                        self.model.showToast("Could not save the Snap to Photos.")
                    }
                }
            })
        }
    }

    private func finishSaving(_ text: String, isError: Bool) {
        isSaving = false
        setStatus(text, isError: isError)
    }

    private func saveToFolder() {
        guard !isSaving else { return }
        isSaving = true
        let photo = draft.image
        let strokes = allStrokes
        let date = draft.createdAt

        DispatchQueue.global(qos: .userInitiated).async {
            let data = SnapRenderer.renderCard(photo: photo, strokes: strokes, date: date)
                .flatMap { SnapRenderer.pngData(from: $0) }
            DispatchQueue.main.async {
                guard model.snapDraft?.id == draft.id else { return }
                guard let data else {
                    finishSaving("Couldn't render the Snap", isError: true)
                    return
                }
                isSaving = false
                presentFolderSavePanel(data: data, date: date)
            }
        }
    }

    private func presentFolderSavePanel(data: Data, date: Date) {
        let panel = NSSavePanel()
        panel.title = "Save Snap"
        panel.prompt = "Save"
        panel.nameFieldStringValue = SnapRenderer.suggestedFilename(for: date)
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        if let folder = settings.lastSnapFolder {
            let url = URL(fileURLWithPath: folder, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                panel.directoryURL = url
            }
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try data.write(to: url, options: .atomic)
            settings.lastSnapFolder = url.deletingLastPathComponent().path
            setStatus("Saved", isError: false)
            model.showToast("Snap saved to \(url.lastPathComponent)")
        } catch {
            setStatus("Couldn't save", isError: true)
            model.showToast("Could not save the Snap. Check the folder and try again.")
        }
    }
}

// MARK: - Polaroid card

private struct PolaroidCardView: View {
    let image: CGImage
    let date: Date
    let strokes: [MarkerStroke]
    let currentStroke: MarkerStroke?
    let onChanged: (CGPoint, CGSize) -> Void
    let onEnded: (CGSize) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let photoWidth = width * SnapRenderer.photoRect.width / SnapRenderer.canvasWidth
            let photoHeight = height * SnapRenderer.photoRect.height / SnapRenderer.canvasHeight

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0xFAF8F3))

                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: photoWidth, height: photoHeight)
                    .clipped()
                    .offset(
                        x: width * SnapRenderer.photoRect.minX / SnapRenderer.canvasWidth,
                        y: height * SnapRenderer.photoRect.minY / SnapRenderer.canvasHeight
                    )

                Text(SnapRenderer.monthDay(from: date))
                    .font(.custom("Noteworthy-Bold", fixedSize: height * 112 / SnapRenderer.canvasHeight))
                    .foregroundStyle(Color(hex: 0x1C1A17))
                    .position(x: width / 2, y: height * (SnapRenderer.dateTop + 62) / SnapRenderer.canvasHeight)

                Text(SnapRenderer.footerText(for: date))
                    .font(.system(size: height * 23 / SnapRenderer.canvasHeight, weight: .medium, design: .monospaced))
                    .tracking(height * 1.2 / SnapRenderer.canvasHeight)
                    .foregroundStyle(Color(hex: 0x8F8A80))
                    .position(x: width / 2, y: height * (SnapRenderer.footerTop + 14) / SnapRenderer.canvasHeight)

                Canvas { context, size in
                    var all = strokes
                    if let currentStroke {
                        all.append(currentStroke)
                    }
                    for stroke in all {
                        draw(stroke, in: &context, size: size)
                    }
                }
                .frame(width: width, height: height)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        onChanged(value.location, geo.size)
                    }
                    .onEnded { _ in
                        onEnded(geo.size)
                    }
            )
        }
        .aspectRatio(SnapRenderer.aspectRatio, contentMode: .fit)
    }

    private func draw(_ stroke: MarkerStroke, in context: inout GraphicsContext, size: CGSize) {
        let points = stroke.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        guard let first = points.first else { return }

        let lineWidth = max(1.2, stroke.width * size.width)

        if points.count == 1 {
            let radius = lineWidth / 2
            let rect = CGRect(x: first.x - radius, y: first.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(stroke.color.color))
            return
        }

        var path = Path()
        path.move(to: first)

        if points.count == 2 {
            path.addLine(to: points[1])
        } else {
            for index in 1..<points.count {
                let previous = points[index - 1]
                let current = points[index]
                let midpoint = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
                if index == 1 {
                    path.addLine(to: midpoint)
                } else {
                    path.addQuadCurve(to: midpoint, control: previous)
                }
            }
            if let last = points.last {
                path.addLine(to: last)
            }
        }

        context.stroke(
            path,
            with: .color(stroke.color.color),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )
    }
}
