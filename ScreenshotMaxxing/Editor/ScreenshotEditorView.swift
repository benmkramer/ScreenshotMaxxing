//
//  ScreenshotEditorView.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import SwiftUI

struct ScreenshotEditorView: View {
    let imageURL: URL
    private let capture: Capture?
    private let imageLoad: Task<ScreenshotImage, Error>
    private let copyAndTrashAction: ([Annotation], @escaping (String) -> Void) -> Void
    @State private var image: ScreenshotPreviewImage?
    @State private var loadFailed = false
    private let editorSettingsStore: EditorSettingsStore
    private let savedFilePresenter: SavedFilePresenter
    private let closeAction: () -> Void
    @State private var editorState: ScreenshotEditorState
    @State private var draftBlurRect: CGRect?
    @State private var draftStroke: AnnotationStroke?
    @State private var draftArrow: AnnotationArrow?
    @State private var draftRectangleRect: CGRect?
    @State private var draftTextRect: CGRect?
    @State private var zoomScale: CGFloat = 1
    @State private var magnificationGestureBaseZoomScale: CGFloat?
    @State private var statusMessage: String?
    @State private var canRetryCopyAndTrash = false
    @State private var isClosing = false
    private static let successfulActionCloseDelay: TimeInterval = 0.6
    private static let minimumZoomScale: CGFloat = 0.5
    private static let maximumZoomScale: CGFloat = 8

    init(
        imageURL: URL,
        imageLoad: Task<ScreenshotImage, Error>,
        capture: Capture? = nil,
        editorSettingsStore: EditorSettingsStore = EditorSettingsStore(),
        savedFilePresenter: SavedFilePresenter = SavedFilePresenter(),
        copyAndTrashAction: @escaping ([Annotation], @escaping (String) -> Void) -> Void,
        closeAction: @escaping () -> Void = {}
    ) {
        self.imageURL = imageURL
        self.capture = capture
        self.editorSettingsStore = editorSettingsStore
        self.savedFilePresenter = savedFilePresenter
        self.closeAction = closeAction
        self.copyAndTrashAction = copyAndTrashAction
        self.imageLoad = imageLoad
        self._editorState = State(
            initialValue: ScreenshotEditorState(
                originalImageURL: imageURL,
                strokeToolSettings: editorSettingsStore.strokeToolSettings()
            ))
    }

    var body: some View {
        Group {
            if loadFailed {
                unavailableImageView
            } else {
                VStack(spacing: 0) {
                    if let tool = editorState.settingsTool {
                        EditorToolOptions(
                            tool: tool,
                            state: $editorState,
                            isEditingText: editorState.editingTextID != nil,
                            remove: removeSelectedAnnotation
                        )
                        Divider()
                    }
                    if let image {
                        ScreenshotImageCanvas(
                            image: image,
                            editorState: $editorState,
                            draftBlurRect: $draftBlurRect,
                            draftStroke: $draftStroke,
                            draftArrow: $draftArrow,
                            draftRectangleRect: $draftRectangleRect,
                            draftTextRect: $draftTextRect,
                            zoomScale: zoomScale,
                            scrollZoomAction: zoomByScroll
                        )
                        .simultaneousGesture(canvasMagnificationGesture)
                        .overlay(alignment: .bottomTrailing) {
                            if showsResetZoomButton {
                                resetZoomButton
                            }
                        }
                    } else {
                        ProgressView("Loading screenshot…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    if let statusMessage {
                        Divider()
                        statusBar(statusMessage)
                    }
                }
            }
        }
        .toolbar {
            ScreenshotEditorToolbar(
                selectedTool: editorState.selectedTool, isReady: image != nil && !isClosing,
                isEditingText: editorState.editingTextID != nil, canUndo: editorState.canUndo,
                select: selectTool, undo: undoLastAnnotation, copy: copyEditedImage, save: saveEditedImage,
                copyAndTrash: copyEditedImageAndDeleteCapture
            )
        }
        .task {
            guard image == nil else { return }
            do {
                let source = try await imageLoad.value
                guard !Task.isCancelled else { return }
                image = ScreenshotPreviewImage(pixels: source.pixels)
            } catch {
                loadFailed = true
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .topLeading) {
            Group {
                zoomOutCommandButton
                resetZoomCommandButton
                zoomInCommandButton
            }
        }
        .onChange(of: editorState.strokeToolSettings) { _, _ in
            persistStrokeToolSettings()
        }
    }

    private func selectTool(_ tool: EditorTool) {
        editorState.selectTool(tool)
    }

    private func statusBar(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: isClosing ? "checkmark.circle" : "exclamationmark.triangle")
                .foregroundStyle(isClosing ? Color.green : .orange)
            Text(message).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if canRetryCopyAndTrash {
                Button("Copy & Trash Again", action: copyEditedImageAndDeleteCapture)
            }
            if !isClosing {
                Button {
                    statusMessage = nil
                    canRetryCopyAndTrash = false
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss message")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var zoomOutCommandButton: some View {
        Button("Zoom Out", action: zoomOut)
            .keyboardShortcut("-", modifiers: .command)
            .disabled(zoomScale <= Self.minimumZoomScale)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private var resetZoomCommandButton: some View {
        Button("Actual Size", action: resetZoom)
            .keyboardShortcut("0", modifiers: .command)
            .disabled(zoomScale == 1)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private var zoomInCommandButton: some View {
        Button("Zoom In", action: zoomIn)
            .keyboardShortcut("+", modifiers: .command)
            .disabled(zoomScale >= Self.maximumZoomScale)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private var showsResetZoomButton: Bool {
        abs(zoomScale - 1) > 0.001
    }

    private var resetZoomButton: some View {
        Button(action: resetZoom) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.counterclockwise")
                Text("\(Int((zoomScale * 100).rounded()))%")
                    .monospacedDigit()
            }
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("Reset zoom")
        .padding(12)
    }

    private var canvasMagnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                if magnificationGestureBaseZoomScale == nil {
                    magnificationGestureBaseZoomScale = zoomScale
                }

                zoomScale = clampedZoomScale((magnificationGestureBaseZoomScale ?? zoomScale) * value)
            }
            .onEnded { _ in
                magnificationGestureBaseZoomScale = nil
            }
    }

    private var unavailableImageView: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)

            Text("Could not load \(imageURL.lastPathComponent)")
                .font(.headline)
                .lineLimit(1)

            Text("The file may have been moved or deleted.")
                .foregroundStyle(.secondary)
        }
        .padding(32)
    }

    private func copyEditedImage() {
        canRetryCopyAndTrash = false
        do {
            let pngData = try ImageRenderer().renderPNG(
                imageURL: imageURL,
                annotations: editorState.exportAnnotations
            )
            _ = try saveEditedPNG(pngData)

            if EditorClipboard.copyPNGData(pngData) {
                statusMessage = "Saved and copied image to clipboard"
                closeAfterShowingSuccess()
            } else {
                statusMessage = "Saved, but copy failed"
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func copyEditedImageAndDeleteCapture() {
        canRetryCopyAndTrash = false
        statusMessage = nil
        copyAndTrashAction(editorState.exportAnnotations) { message in
            canRetryCopyAndTrash = true
            statusMessage = message
        }
    }

    private func saveEditedImage() {
        canRetryCopyAndTrash = false
        do {
            let pngData = try ImageRenderer().renderPNG(
                imageURL: imageURL,
                annotations: editorState.exportAnnotations
            )
            let editedFileURL = try saveEditedPNG(pngData)
            savedFilePresenter.revealInFinder(editedFileURL)

            if EditorClipboard.copyString(editedFileURL.fileSystemPath) {
                statusMessage = "Saved; opened in Finder and path copied"
                closeAfterShowingSuccess()
            } else {
                statusMessage = "Saved and opened in Finder, but path copy failed"
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func saveEditedPNG(_ pngData: Data) throws -> URL {
        try EditorFileSaver().saveEditedPNG(
            pngData,
            originalFileName: capture?.fileName ?? imageURL.lastPathComponent,
            capture: capture
        )
    }

    private func closeAfterShowingSuccess() {
        isClosing = true
        let closeAction = closeAction

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.successfulActionCloseDelay) {
            closeAction()
        }
    }

    private func removeSelectedAnnotation() {
        editorState.removeSelectedAnnotation()
    }

    private func undoLastAnnotation() {
        editorState.undoLastAnnotation()
    }

    private func zoomOut() {
        zoomScale = clampedZoomScale(zoomScale / 1.25)
    }

    private func resetZoom() {
        zoomScale = 1
    }

    private func zoomIn() {
        zoomScale = clampedZoomScale(zoomScale * 1.25)
    }

    private func zoomByScroll(_ scrollDelta: CGFloat) {
        guard scrollDelta.isFinite, scrollDelta != 0 else {
            return
        }

        let scrollDirection: CGFloat = scrollDelta > 0 ? 1 : -1
        let scrollAmount = min(max(abs(scrollDelta), 1), 12)
        let zoomMultiplier = pow(1.015, scrollDirection * scrollAmount)
        zoomScale = clampedZoomScale(zoomScale * zoomMultiplier)
    }

    private func clampedZoomScale(_ scale: CGFloat) -> CGFloat {
        min(max(scale, Self.minimumZoomScale), Self.maximumZoomScale)
    }

    private func persistStrokeToolSettings() {
        do {
            try editorSettingsStore.saveStrokeToolSettings(editorState.strokeToolSettings)
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}

struct ScreenshotPreviewImage {
    let displayImage: NSImage
    let pixelSize: CGSize

    init(pixels: CGImage) {
        // AppKit can add higher-resolution display representations. Edits use the source PNG's pixels.
        pixelSize = CGSize(width: pixels.width, height: pixels.height)
        displayImage = NSImage(cgImage: pixels, size: pixelSize)
    }
}

struct ScreenshotImageCanvas: View {
    let image: ScreenshotPreviewImage
    @Binding var editorState: ScreenshotEditorState
    @Binding var draftBlurRect: CGRect?
    @Binding var draftStroke: AnnotationStroke?
    @Binding var draftArrow: AnnotationArrow?
    @Binding var draftRectangleRect: CGRect?
    @Binding var draftTextRect: CGRect?
    let zoomScale: CGFloat
    let scrollZoomAction: (CGFloat) -> Void
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme

    private var canvasBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.10, green: 0.106, blue: 0.12)
            : Color(red: 0.914, green: 0.918, blue: 0.932)
    }

    @State private var activeAnnotationDrag: AnnotationDrag?
    @State private var textDoesNotFit = false
    @State private var pendingSingleTapWorkItem: DispatchWorkItem?
    @State private var suppressSingleTapUntil: Date = .distantPast

    var body: some View {
        GeometryReader { proxy in
            let geometry = ImageCanvasGeometry(
                imageSize: image.pixelSize,
                containerSize: proxy.size,
                displayScale: displayScale,
                zoomScale: zoomScale,
                previewInset: 20
            )
            let draftPreviewBlurRadius = geometry.viewDistance(forImageDistance: editorState.selectedBlurRadius)

            ScrollView([.horizontal, .vertical]) {
                ZStack(alignment: .topLeading) {
                    canvasBackground

                    Image(nsImage: image.displayImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: geometry.imageRect.width, height: geometry.imageRect.height)
                        .overlay { Rectangle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5) }
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                        .position(x: geometry.imageRect.midX, y: geometry.imageRect.midY)
                        .accessibilityLabel("Screenshot")

                    ForEach(editorState.annotations) { annotation in
                        AnnotationPreviewOverlay(
                            annotation: annotation,
                            image: image.displayImage,
                            imageFrame: geometry.imageRect,
                            containerSize: geometry.contentSize,
                            geometry: geometry,
                            isSelected: annotation.id == editorState.selectedAnnotationID,
                            usesArrowEndpoints: editorState.selectedTool == .arrow,
                            isEditingText: annotation.id == editorState.editingTextID,
                            updateText: { content in
                                let accepted = editorState.updateText(id: annotation.id, content)
                                textDoesNotFit = !accepted
                                return accepted
                            },
                            finishText: { editorState.finishTextEditing() }
                        )
                    }

                    if let draftBlurRect {
                        BlurPreviewOverlay(
                            image: image.displayImage,
                            imageFrame: geometry.imageRect,
                            containerSize: geometry.contentSize,
                            rect: geometry.viewRect(forImageRect: draftBlurRect),
                            blurRadius: draftPreviewBlurRadius,
                            isSelected: false,
                            isDraft: true
                        )
                    }

                    if let draftStroke {
                        StrokePreviewOverlay(
                            stroke: draftStroke,
                            geometry: geometry,
                            selectionRect: geometry.viewRect(forImageRect: draftStroke.visibleBounds),
                            isSelected: false,
                            isDraft: true
                        )
                    }

                    if let draftArrow {
                        ArrowPreviewOverlay(
                            arrow: draftArrow,
                            geometry: geometry,
                            selectionRect: geometry.viewRect(forImageRect: draftArrow.visibleBounds),
                            isSelected: false,
                            usesArrowEndpoints: true
                        )
                    }

                    if let draftRectangleRect {
                        RectanglePreviewOverlay(
                            rectangle: editorState.rectangleToolSettings,
                            rect: geometry.viewRect(forImageRect: draftRectangleRect),
                            isSelected: false,
                            isDraft: true
                        )
                    }

                    if let draftTextRect {
                        let draft = geometry.viewRect(forImageRect: draftTextRect)
                        Rectangle()
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                            .frame(width: draft.width, height: max(34, draft.height))
                            .offset(x: draft.minX, y: draft.minY)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: geometry.contentSize.width, height: geometry.contentSize.height)
                .contentShape(Rectangle())
                .gesture(canvasDragGesture(geometry: geometry))
                .simultaneousGesture(selectTapGesture(geometry: geometry))
                .simultaneousGesture(textEditDoubleTapGesture(geometry: geometry))
            }
            .background(canvasBackground)
            .background(CanvasScrollZoomView(scrollZoomAction: scrollZoomAction))
            .overlay(alignment: .bottom) {
                if textDoesNotFit {
                    Text("Text won’t fit. Widen the box or reduce the size.")
                        .font(.callout)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 8)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: editorState.editingTextID) { textDoesNotFit = false }
            .onChange(of: editorState.selectedTextFontSize) { textDoesNotFit = false }
            .onChange(of: geometry, initial: true) { _, geometry in
                editorState.configureTextLayout(geometry)
            }
            .onChange(of: editorState.selectedTool) {
                pendingSingleTapWorkItem?.cancel()
                pendingSingleTapWorkItem = nil
            }
        }
    }

    private func canvasDragGesture(geometry: ImageCanvasGeometry) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .onChanged { value in
                if activeAnnotationDrag == nil, isInsideEditor(value.startLocation, geometry: geometry) { return }
                if activeAnnotationDrag == nil,
                    let activeDrag = annotationDrag(startingAt: value.startLocation, geometry: geometry)
                {
                    let mark = activeDrag.originalAnnotation
                    if case .text(let text) = mark.type, text.isBlank, mark.id == editorState.editingTextID {
                        // An empty label is still a draft. Its handles must work before the first keystroke.
                        textDoesNotFit = false
                    } else {
                        editorState.finishTextEditing()
                    }
                    activeAnnotationDrag = activeDrag
                    editorState.setContinuousEditing(true)
                    editorState.selectAnnotation(id: activeDrag.originalAnnotation.id)
                }

                if let activeAnnotationDrag {
                    let translation = geometry.imageTranslation(
                        fromViewStart: value.startLocation,
                        toViewEnd: value.location
                    )
                    updateActiveAnnotationDrag(activeAnnotationDrag, by: translation)
                    draftBlurRect = nil
                    draftStroke = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                    return
                }

                switch editorState.selectedTool {
                case .blur:
                    draftStroke = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                    draftBlurRect = geometry.imageRect(
                        fromViewStart: value.startLocation,
                        toViewEnd: value.location
                    )
                case .pen, .highlighter:
                    draftBlurRect = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                    updateDraftStroke(with: value, geometry: geometry)
                case .arrow:
                    draftBlurRect = nil
                    draftStroke = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                    updateDraftArrow(with: value, geometry: geometry)
                case .rectangle:
                    draftBlurRect = nil
                    draftStroke = nil
                    draftArrow = nil
                    draftTextRect = nil
                    draftRectangleRect = geometry.imageRect(
                        fromViewStart: value.startLocation,
                        toViewEnd: value.location
                    )
                case .text:
                    draftBlurRect = nil
                    draftStroke = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = textDragRect(value, geometry: geometry)
                case .select:
                    draftBlurRect = nil
                    draftStroke = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                }
            }
            .onEnded { value in
                defer {
                    activeAnnotationDrag = nil
                    draftBlurRect = nil
                    draftStroke = nil
                    draftArrow = nil
                    draftRectangleRect = nil
                    draftTextRect = nil
                }

                guard activeAnnotationDrag == nil else {
                    editorState.setContinuousEditing(false)
                    return
                }
                if isInsideEditor(value.startLocation, geometry: geometry) { return }

                if editorState.selectedTool == .blur,
                    let imageRect = geometry.imageRect(
                        fromViewStart: value.startLocation,
                        toViewEnd: value.location
                    )
                {
                    editorState.addBlurRect(imageRect, radius: editorState.selectedBlurRadius)
                    return
                }

                if editorState.selectedTool == .arrow {
                    let arrowStyle = editorState.strokeToolSettings.arrow
                    let arrowPoints = arrowPoints(from: value, geometry: geometry)
                    if let startPoint = arrowPoints.first,
                        let endPoint = arrowPoints.last
                    {
                        editorState.addArrow(
                            from: startPoint,
                            to: endPoint,
                            color: arrowStyle.color,
                            lineWidth: arrowStyle.lineWidth
                        )
                    }
                    return
                }

                if editorState.selectedTool == .rectangle,
                    let imageRect = geometry.imageRect(
                        fromViewStart: value.startLocation,
                        toViewEnd: value.location
                    )
                {
                    editorState.addRectangle(imageRect)
                    return
                }

                if editorState.selectedTool == .text, let rect = textDragRect(value, geometry: geometry) {
                    let fixedWidth = geometry.viewDistance(forImageDistance: rect.width) > 12 ? rect.width : nil
                    editorState.addText(at: rect.origin, wrappingAt: fixedWidth)
                    return
                }

                guard let strokeKind = editorState.selectedTool.strokeKind else {
                    return
                }

                let strokeStyle = editorState.strokeStyle(for: strokeKind)
                let strokePoints = draftStroke?.points ?? strokePoints(from: value, geometry: geometry)
                editorState.addStroke(
                    kind: strokeKind,
                    points: strokePoints,
                    color: strokeStyle.color,
                    lineWidth: strokeStyle.lineWidth
                )
            }
    }

    private func textDragRect(_ value: DragGesture.Value, geometry: ImageCanvasGeometry) -> CGRect? {
        // Horizontal drags still set the line width. Height always follows the text.
        var end = value.location
        if end.y == value.startLocation.y { end.y += 1 }
        return geometry.imageRect(fromViewStart: value.startLocation, toViewEnd: end)
    }

    private func isInsideEditor(_ point: CGPoint, geometry: ImageCanvasGeometry) -> Bool {
        guard let id = editorState.editingTextID, let mark = editorState.annotation(id: id) else { return false }
        return geometry.viewRect(forImageRect: mark.rect).contains(point)
    }

    private func updateDraftStroke(with value: DragGesture.Value, geometry: ImageCanvasGeometry) {
        guard let strokeKind = editorState.selectedTool.strokeKind,
            let imagePoint = geometry.imagePoint(forViewPoint: value.location)
        else {
            return
        }

        if var draftStroke {
            if draftStroke.points.last != imagePoint {
                draftStroke.points.append(imagePoint)
                self.draftStroke = draftStroke
            }
            return
        }

        guard let startImagePoint = geometry.imagePoint(forViewPoint: value.startLocation) else {
            return
        }

        let strokeStyle = editorState.strokeStyle(for: strokeKind)
        draftStroke = AnnotationStroke(
            kind: strokeKind,
            points: [startImagePoint, imagePoint],
            color: strokeStyle.color,
            lineWidth: strokeStyle.lineWidth
        )
    }

    private func updateDraftArrow(with value: DragGesture.Value, geometry: ImageCanvasGeometry) {
        let points = arrowPoints(from: value, geometry: geometry)
        guard let startPoint = points.first,
            let endPoint = points.last
        else {
            return
        }

        let arrowStyle = editorState.strokeToolSettings.arrow
        draftArrow = AnnotationArrow(
            startPoint: startPoint,
            endPoint: endPoint,
            color: arrowStyle.color,
            lineWidth: arrowStyle.lineWidth
        )
    }

    private func arrowPoints(from value: DragGesture.Value, geometry: ImageCanvasGeometry) -> [CGPoint] {
        guard let startImagePoint = geometry.imagePoint(forViewPoint: value.startLocation),
            let endImagePoint = geometry.imagePoint(forViewPoint: value.location)
        else {
            return []
        }

        return [startImagePoint, endImagePoint]
    }

    private func strokePoints(from value: DragGesture.Value, geometry: ImageCanvasGeometry) -> [CGPoint] {
        guard let startImagePoint = geometry.imagePoint(forViewPoint: value.startLocation),
            let endImagePoint = geometry.imagePoint(forViewPoint: value.location)
        else {
            return []
        }

        return [startImagePoint, endImagePoint]
    }

    private func selectTapGesture(geometry: ImageCanvasGeometry) -> some Gesture {
        SpatialTapGesture(coordinateSpace: .local)
            .onEnded { value in
                guard Date() >= suppressSingleTapUntil else {
                    return
                }

                pendingSingleTapWorkItem?.cancel()
                if editorState.selectedTool == .text {
                    handleSelectTap(at: value.location, geometry: geometry)
                    return
                }
                let workItem = DispatchWorkItem {
                    handleSelectTap(at: value.location, geometry: geometry)
                }
                pendingSingleTapWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: workItem)
            }
    }

    private func textEditDoubleTapGesture(geometry: ImageCanvasGeometry) -> some Gesture {
        SpatialTapGesture(count: 2, coordinateSpace: .local)
            .onEnded { value in
                pendingSingleTapWorkItem?.cancel()
                pendingSingleTapWorkItem = nil
                suppressSingleTapUntil = Date().addingTimeInterval(0.24)

                guard let imagePoint = geometry.imagePoint(forViewPoint: value.location),
                    let annotationID = editorState.annotationID(containing: imagePoint),
                    case .text = editorState.annotation(id: annotationID)?.type
                else { return }
                editorState.beginTextEditing(id: annotationID)
            }
    }

    private func handleSelectTap(at viewPoint: CGPoint, geometry: ImageCanvasGeometry) {
        pendingSingleTapWorkItem = nil
        guard Date() >= suppressSingleTapUntil, !isInsideEditor(viewPoint, geometry: geometry),
            handleDrag(at: viewPoint, geometry: geometry) == nil
        else { return }
        let point = geometry.imagePoint(forViewPoint: viewPoint)
        let hit = point.flatMap { editorState.annotationID(containing: $0) }
        if editorState.selectedTool == .text, let hit, editorState.textContent(id: hit) != nil {
            editorState.beginTextEditing(id: hit)
        } else if editorState.editingTextID != nil {
            editorState.finishTextEditing()
            editorState.selectAnnotation(id: hit)
        } else if editorState.selectedTool == .text, let point, hit == nil {
            editorState.addText(at: point)
        } else {
            editorState.selectAnnotation(id: hit)
        }
    }

    private func annotationDrag(startingAt startLocation: CGPoint, geometry: ImageCanvasGeometry) -> AnnotationDrag? {
        if let drag = handleDrag(at: startLocation, geometry: geometry) { return drag }

        guard let startImagePoint = geometry.imagePoint(forViewPoint: startLocation),
            let annotationID = editorState.annotationID(containing: startImagePoint),
            let annotation = editorState.annotation(id: annotationID)
        else {
            return nil
        }

        return AnnotationDrag(originalAnnotation: annotation, action: .move)
    }

    private func handleDrag(at viewPoint: CGPoint, geometry: ImageCanvasGeometry) -> AnnotationDrag? {
        guard let selectedAnnotationID = editorState.selectedAnnotationID,
            let annotation = editorState.annotation(id: selectedAnnotationID)
        else {
            return nil
        }

        if editorState.selectedTool == .arrow, case .arrow(let arrow) = annotation.type {
            func distance(_ endpoint: ArrowEndpoint) -> CGFloat {
                let point = geometry.viewPoint(forImagePoint: endpoint.point(on: arrow))
                return hypot(point.x - viewPoint.x, point.y - viewPoint.y)
            }
            let endpoint: ArrowEndpoint = distance(.start) < distance(.end) ? .start : .end
            guard distance(endpoint) <= EditorCanvasMetrics.resizeHandleHitSize / 2 else { return nil }
            return AnnotationDrag(originalAnnotation: annotation, action: .aim(endpoint))
        }

        let viewRect = geometry.viewRect(forImageRect: annotation.rect)
        if case .text = annotation.type {
            let frame = viewRect.insetBy(dx: -8, dy: -5)
            if let handle = AnnotationResizeHandle.textHandles.first(where: {
                $0.hitRect(in: frame).contains(viewPoint)
            }) {
                return AnnotationDrag(originalAnnotation: annotation, action: .resize(handle))
            }
            if frame.contains(viewPoint), !viewRect.contains(viewPoint) {
                return AnnotationDrag(originalAnnotation: annotation, action: .move)
            }
            return nil
        }
        let handle = AnnotationResizeHandle.allCases.first { handle in
            handle.hitRect(in: viewRect).contains(viewPoint)
        }
        return handle.map { AnnotationDrag(originalAnnotation: annotation, action: .resize($0)) }
    }

    private func updateActiveAnnotationDrag(_ annotationDrag: AnnotationDrag, by translation: CGSize) {
        let original = annotationDrag.originalAnnotation
        switch annotationDrag.action {
        case .aim(let endpoint):
            editorState.moveArrowEndpoint(endpoint, from: original, by: translation, within: image.pixelSize)
        case .resize(let resizeHandle):
            editorState.resizeAnnotation(
                id: original.id,
                from: original,
                handle: resizeHandle,
                by: translation,
                within: image.pixelSize
            )
        case .move:
            editorState.moveAnnotation(
                id: original.id,
                from: original,
                by: translation,
                within: image.pixelSize
            )
        }
    }
}

private struct AnnotationDrag: Equatable {
    enum Action: Equatable {
        case move
        case resize(AnnotationResizeHandle)
        case aim(ArrowEndpoint)
    }
    let originalAnnotation: Annotation
    let action: Action
}

private struct CanvasScrollZoomView: NSViewRepresentable {
    let scrollZoomAction: (CGFloat) -> Void

    func makeNSView(context: Context) -> CanvasScrollZoomNSView {
        let view = CanvasScrollZoomNSView()
        view.scrollZoomAction = scrollZoomAction
        return view
    }

    func updateNSView(_ nsView: CanvasScrollZoomNSView, context: Context) {
        nsView.scrollZoomAction = scrollZoomAction
    }
}

private final class CanvasScrollZoomNSView: NSView {
    var scrollZoomAction: (CGFloat) -> Void = { _ in }
    private var scrollWheelMonitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateScrollWheelMonitor()
    }

    deinit {
        if let scrollWheelMonitor {
            NSEvent.removeMonitor(scrollWheelMonitor)
        }
    }

    private func updateScrollWheelMonitor() {
        if let scrollWheelMonitor {
            NSEvent.removeMonitor(scrollWheelMonitor)
            self.scrollWheelMonitor = nil
        }

        guard window != nil else {
            return
        }

        scrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self,
                event.window === self.window,
                self.bounds.contains(self.convert(event.locationInWindow, from: nil))
            else {
                return event
            }

            let scrollDelta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : -event.scrollingDeltaX
            guard scrollDelta != 0 else {
                return event
            }

            self.scrollZoomAction(scrollDelta)
            return nil
        }
    }
}

private enum EditorCanvasMetrics {
    static let resizeHandleVisualSize: CGFloat = 8
    static let resizeHandleHitSize: CGFloat = 18
}

private extension AnnotationResizeHandle {
    func viewPosition(in rect: CGRect) -> CGPoint {
        switch self {
        case .topLeft:
            CGPoint(x: rect.minX, y: rect.minY)
        case .top:
            CGPoint(x: rect.midX, y: rect.minY)
        case .topRight:
            CGPoint(x: rect.maxX, y: rect.minY)
        case .right:
            CGPoint(x: rect.maxX, y: rect.midY)
        case .bottomRight:
            CGPoint(x: rect.maxX, y: rect.maxY)
        case .bottom:
            CGPoint(x: rect.midX, y: rect.maxY)
        case .bottomLeft:
            CGPoint(x: rect.minX, y: rect.maxY)
        case .left:
            CGPoint(x: rect.minX, y: rect.midY)
        }
    }

    func hitRect(in rect: CGRect) -> CGRect {
        let center = viewPosition(in: rect)
        let hitSize = EditorCanvasMetrics.resizeHandleHitSize

        return CGRect(
            x: center.x - hitSize / 2,
            y: center.y - hitSize / 2,
            width: hitSize,
            height: hitSize
        )
    }
}

private struct AnnotationPreviewOverlay: View {
    let annotation: Annotation
    let image: NSImage
    let imageFrame: CGRect
    let containerSize: CGSize
    let geometry: ImageCanvasGeometry
    let isSelected: Bool
    let usesArrowEndpoints: Bool
    let isEditingText: Bool
    let updateText: (String) -> Bool
    let finishText: () -> Void

    var body: some View {
        switch annotation.type {
        case .blur(let blur):
            BlurPreviewOverlay(
                image: image,
                imageFrame: imageFrame,
                containerSize: containerSize,
                rect: geometry.viewRect(forImageRect: annotation.rect),
                blurRadius: geometry.viewDistance(forImageDistance: blur.radius),
                isSelected: isSelected,
                isDraft: false
            )
        case .stroke(let stroke):
            StrokePreviewOverlay(
                stroke: stroke,
                geometry: geometry,
                selectionRect: geometry.viewRect(forImageRect: annotation.rect),
                isSelected: isSelected,
                isDraft: false
            )
        case .arrow(let arrow):
            ArrowPreviewOverlay(
                arrow: arrow,
                geometry: geometry,
                selectionRect: geometry.viewRect(forImageRect: annotation.rect),
                isSelected: isSelected,
                usesArrowEndpoints: usesArrowEndpoints
            )
        case .rectangle(let rectangle):
            RectanglePreviewOverlay(
                rectangle: rectangle,
                rect: geometry.viewRect(forImageRect: annotation.rect),
                isSelected: isSelected,
                isDraft: false
            )
        case .text(let text):
            let rect = geometry.viewRect(forImageRect: annotation.rect)
            AnnotationTextView(
                text: text, sourceSize: annotation.rect.size, editing: isEditingText,
                update: updateText, finish: finishText
            )
            .frame(width: rect.width, height: rect.height)
            .offset(x: rect.minX, y: rect.minY)
            .allowsHitTesting(isEditingText)

            if isSelected {
                let frame = rect.insetBy(dx: -8, dy: -5)
                Rectangle()
                    .stroke(Color.accentColor, lineWidth: 1.5)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)
                ForEach(AnnotationResizeHandle.textHandles, id: \.self) { handle in
                    let side = handle == .left || handle == .right
                    Capsule()
                        .fill(.white)
                        .stroke(Color.accentColor, lineWidth: 1.5)
                        .frame(width: side ? 5 : 8, height: side ? 12 : 8)
                        .position(handle.viewPosition(in: frame))
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

private struct RectanglePreviewOverlay: View {
    let rectangle: AnnotationRectangle
    let rect: CGRect
    let isSelected: Bool
    let isDraft: Bool

    var body: some View {
        Path { path in
            path.addRect(rect)
        }
        .stroke(
            Color(annotationColor: rectangle.color),
            lineWidth: rectangle.lineWidth
        )
        .overlay(alignment: .topLeading) {
            if isSelected || isDraft {
                Rectangle()
                    .strokeBorder(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 2, dash: isDraft ? [6, 4] : [])
                    )
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .overlay(alignment: .topLeading) {
            if isSelected && !isDraft {
                ForEach(AnnotationResizeHandle.allCases, id: \.self) { handle in
                    ResizeHandleView()
                        .position(handle.viewPosition(in: rect))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ArrowPreviewOverlay: View {
    let arrow: AnnotationArrow
    let geometry: ImageCanvasGeometry
    let selectionRect: CGRect
    let isSelected: Bool
    let usesArrowEndpoints: Bool

    var body: some View {
        let lineWidth = max(geometry.viewDistance(forImageDistance: Double(arrow.lineWidth)), 1)

        Path { path in
            path.move(to: geometry.viewPoint(forImagePoint: arrow.startPoint))
            path.addLine(to: geometry.viewPoint(forImagePoint: arrow.endPoint))
            for (headStart, headEnd) in arrow.arrowHeadSegments {
                path.move(to: geometry.viewPoint(forImagePoint: headStart))
                path.addLine(to: geometry.viewPoint(forImagePoint: headEnd))
            }
        }
        .stroke(
            Color(annotationColor: arrow.color),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )
        .overlay(alignment: .topLeading) {
            if isSelected && !usesArrowEndpoints {
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: selectionRect.width, height: selectionRect.height)
                    .offset(x: selectionRect.minX, y: selectionRect.minY)
            }
        }
        .overlay(alignment: .topLeading) {
            if isSelected && usesArrowEndpoints {
                ForEach(ArrowEndpoint.allCases, id: \.self) { endpoint in
                    Circle()
                        .fill(.white)
                        .overlay { Circle().strokeBorder(Color.accentColor, lineWidth: 1.5) }
                        .frame(width: 8, height: 8)
                        .position(geometry.viewPoint(forImagePoint: endpoint.point(on: arrow)))
                }
            } else if isSelected {
                ForEach(AnnotationResizeHandle.allCases, id: \.self) { handle in
                    ResizeHandleView()
                        .position(handle.viewPosition(in: selectionRect))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct StrokePreviewOverlay: View {
    let stroke: AnnotationStroke
    let geometry: ImageCanvasGeometry
    let selectionRect: CGRect
    let isSelected: Bool
    let isDraft: Bool

    var body: some View {
        let lineWidth = max(geometry.viewDistance(forImageDistance: Double(stroke.lineWidth)), 1)

        Path { path in
            guard let firstPoint = stroke.points.first else {
                return
            }

            path.move(to: geometry.viewPoint(forImagePoint: firstPoint))
            for point in stroke.points.dropFirst() {
                path.addLine(to: geometry.viewPoint(forImagePoint: point))
            }
        }
        .stroke(
            Color(annotationColor: stroke.color).opacity(stroke.opacity),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )
        .overlay(alignment: .topLeading) {
            if isSelected || isDraft {
                Rectangle()
                    .strokeBorder(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 2, dash: isDraft ? [6, 4] : [])
                    )
                    .frame(width: selectionRect.width, height: selectionRect.height)
                    .offset(x: selectionRect.minX, y: selectionRect.minY)
            }
        }
        .overlay(alignment: .topLeading) {
            if isSelected && !isDraft {
                ForEach(AnnotationResizeHandle.allCases, id: \.self) { handle in
                    ResizeHandleView()
                        .position(handle.viewPosition(in: selectionRect))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct BlurPreviewOverlay: View {
    let image: NSImage
    let imageFrame: CGRect
    let containerSize: CGSize
    let rect: CGRect
    let blurRadius: CGFloat
    let isSelected: Bool
    let isDraft: Bool

    var body: some View {
        PixelatedBlurPreviewImageView(
            image: image,
            imageFrame: imageFrame,
            rect: rect,
            pixelBlockSize: pixelBlockSize
        )
        .frame(width: containerSize.width, height: containerSize.height, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            if isSelected || isDraft {
                Rectangle()
                    .strokeBorder(
                        Color.accentColor,
                        style: StrokeStyle(lineWidth: 2, dash: isDraft ? [6, 4] : [])
                    )
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .overlay(alignment: .topLeading) {
            if isSelected && !isDraft {
                ForEach(AnnotationResizeHandle.allCases, id: \.self) { handle in
                    ResizeHandleView()
                        .position(handle.viewPosition(in: rect))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private var pixelBlockSize: CGFloat {
        guard blurRadius.isFinite else {
            return CGFloat(AnnotationBlur.defaultRadius)
        }

        return max(blurRadius.rounded(), 4)
    }
}

private struct PixelatedBlurPreviewImageView: NSViewRepresentable {
    let image: NSImage
    let imageFrame: CGRect
    let rect: CGRect
    let pixelBlockSize: CGFloat

    func makeNSView(context: Context) -> PixelatedBlurPreviewNSView {
        let view = PixelatedBlurPreviewNSView()
        view.image = image
        view.imageFrame = imageFrame
        view.rect = rect
        view.pixelBlockSize = pixelBlockSize
        return view
    }

    func updateNSView(_ nsView: PixelatedBlurPreviewNSView, context: Context) {
        nsView.image = image
        nsView.imageFrame = imageFrame
        nsView.rect = rect
        nsView.pixelBlockSize = pixelBlockSize
    }
}

private final class PixelatedBlurPreviewNSView: NSView {
    var image: NSImage? {
        didSet {
            needsDisplay = true
        }
    }
    var imageFrame: CGRect = .zero {
        didSet {
            needsDisplay = true
        }
    }
    var rect: CGRect = .zero {
        didSet {
            needsDisplay = true
        }
    }
    var pixelBlockSize: CGFloat = CGFloat(AnnotationBlur.defaultRadius) {
        didSet {
            needsDisplay = true
        }
    }

    override var isFlipped: Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image,
            imageFrame.width > 0,
            imageFrame.height > 0,
            rect.width > 0,
            rect.height > 0,
            let graphicsContext = NSGraphicsContext.current
        else {
            return
        }

        let clippedRect = rect.intersection(imageFrame)
        guard !clippedRect.isNull,
            clippedRect.width > 0,
            clippedRect.height > 0
        else {
            return
        }

        let blockSize = max(pixelBlockSize, 1)
        let sampleSize = CGSize(
            width: max((imageFrame.width / blockSize).rounded(.up), 1),
            height: max((imageFrame.height / blockSize).rounded(.up), 1)
        )
        let sampledImage = NSImage(size: sampleSize)

        sampledImage.lockFocus()
        if let sampleContext = NSGraphicsContext.current {
            sampleContext.imageInterpolation = .medium
        }
        image.draw(
            in: CGRect(origin: .zero, size: sampleSize),
            from: CGRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1,
            respectFlipped: true,
            hints: nil
        )
        sampledImage.unlockFocus()

        graphicsContext.saveGraphicsState()
        NSBezierPath(rect: clippedRect).setClip()
        graphicsContext.imageInterpolation = .none
        sampledImage.draw(
            in: imageFrame,
            from: CGRect(origin: .zero, size: sampleSize),
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: nil
        )
        graphicsContext.restoreGraphicsState()
    }
}

private struct ResizeHandleView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color(nsColor: .windowBackgroundColor))
            .overlay {
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
            }
            .frame(
                width: EditorCanvasMetrics.resizeHandleVisualSize,
                height: EditorCanvasMetrics.resizeHandleVisualSize
            )
    }
}

extension Color {
    init(annotationColor: AnnotationColor) {
        self.init(
            red: Double(annotationColor.red),
            green: Double(annotationColor.green),
            blue: Double(annotationColor.blue)
        )
    }
}

#Preview {
    let url = URL(fileURLWithPath: "/tmp/capture.png")
    ScreenshotEditorView(
        imageURL: url, imageLoad: Task { try ScreenshotImage(contentsOf: url) }, copyAndTrashAction: { _, _ in })
}
