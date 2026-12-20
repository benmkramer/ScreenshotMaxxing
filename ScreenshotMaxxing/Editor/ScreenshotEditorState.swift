//
//  ScreenshotEditorState.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import CoreGraphics
import Foundation

enum AnnotationResizeHandle: CaseIterable, Hashable {
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left

    static let textHandles: [Self] = [.topLeft, .topRight, .bottomLeft, .bottomRight, .left, .right]
}

enum ArrowEndpoint: CaseIterable {
    case start, end

    func point(on arrow: AnnotationArrow) -> CGPoint {
        self == .start ? arrow.startPoint : arrow.endPoint
    }
}

struct ScreenshotEditorState: Equatable {
    static let minimumAnnotationSideLength: CGFloat = 8
    static let minimumStrokeLineWidth = AnnotationStrokeStyle.minimumLineWidth
    static let maximumStrokeLineWidth = AnnotationStrokeStyle.maximumLineWidth
    static let strokeSelectionHitPadding: CGFloat = 6
    static let arrowSelectionHitPadding: CGFloat = 6
    static let minimumBlurRadius = AnnotationBlur.minimumRadius
    static let maximumBlurRadius = AnnotationBlur.maximumRadius

    let originalImageURL: URL
    private(set) var selectedTool: EditorTool
    private(set) var annotations: [Annotation]
    private var undoHistory: [[Annotation]] = []
    private var continuousEditStart: [Annotation]?
    private var lastTextEditID: UUID?
    private var textLayout: TextBoxLayout?
    private var hasCustomTextSize = false
    private(set) var editingTextID: UUID?

    var exportAnnotations: [Annotation] {
        annotations.filter { mark in
            if case .text(let text) = mark.type { return !text.isBlank }
            return true
        }
    }

    var canUndo: Bool { !undoHistory.isEmpty && continuousEditStart == nil }

    var selectedAnnotationID: UUID?
    var strokeToolSettings: StrokeToolSettings
    var blurToolSettings: AnnotationBlur
    var rectangleToolSettings: AnnotationRectangle
    var textToolSettings: AnnotationText

    // An existing mark owns the inspector until another tool is chosen.
    var settingsTool: EditorTool? {
        guard let selectedAnnotationID, let mark = annotation(id: selectedAnnotationID) else {
            return selectedTool == .select ? nil : selectedTool
        }
        switch mark.type {
        case .blur: return .blur
        case .stroke(let stroke): return stroke.kind == .pen ? .pen : .highlighter
        case .rectangle: return .rectangle
        case .arrow: return .arrow
        case .text: return .text
        }
    }

    mutating func selectTool(_ tool: EditorTool) {
        setContinuousEditing(false)
        selectedTool = tool
        selectAnnotation(id: nil)
    }

    var selectedTextUsesAutoWidth: Bool? { selectedTextAnnotation()?.autoWidth }

    mutating func configureTextLayout(_ geometry: ImageCanvasGeometry) {
        guard geometry.imageRect.width > 0 else { return }
        let layout = TextBoxLayout(geometry)
        textLayout = layout
        if !hasCustomTextSize { textToolSettings.fontSize = layout.startingFontSize }
    }

    var selectedRectangleColor: AnnotationColor {
        selectedRectangleAnnotation()?.color ?? rectangleToolSettings.color
    }

    var selectedRectangleLineWidth: CGFloat {
        selectedRectangleAnnotation()?.lineWidth ?? rectangleToolSettings.lineWidth
    }

    var selectedTextColor: AnnotationColor {
        selectedTextAnnotation()?.color ?? textToolSettings.color
    }

    var selectedTextFontSize: CGFloat {
        selectedTextAnnotation()?.fontSize ?? textToolSettings.fontSize
    }

    var selectedStrokeColor: AnnotationColor {
        selectedStrokeStyle.color
    }

    var selectedStrokeLineWidth: CGFloat {
        selectedStrokeStyle.lineWidth
    }

    var selectedBlurRadius: Double {
        selectedBlurAnnotation()?.radius ?? blurToolSettings.radius
    }

    init(
        originalImageURL: URL,
        selectedTool: EditorTool = .select,
        annotations: [Annotation] = [],
        selectedAnnotationID: UUID? = nil,
        strokeToolSettings: StrokeToolSettings = .defaultSettings,
        blurToolSettings: AnnotationBlur = AnnotationBlur(),
        rectangleToolSettings: AnnotationRectangle = AnnotationRectangle(),
        textToolSettings: AnnotationText = AnnotationText()
    ) {
        self.originalImageURL = originalImageURL
        self.selectedTool = selectedTool
        self.annotations = annotations
        self.selectedAnnotationID = selectedAnnotationID
        self.strokeToolSettings = strokeToolSettings.normalized
        self.blurToolSettings = blurToolSettings.normalized
        self.rectangleToolSettings = rectangleToolSettings.normalized
        self.textToolSettings = textToolSettings.normalized
    }

    @discardableResult
    mutating func addBlurRect(_ rect: CGRect, radius: Double? = nil, id: UUID = UUID()) -> Annotation? {
        guard rect.width > 0, rect.height > 0 else {
            return nil
        }

        let blur = AnnotationBlur(radius: radius ?? selectedBlurRadius)
        let annotation = Annotation(id: id, type: .blur(blur), rect: rect)
        changeAnnotations { $0.append(annotation) }
        blurToolSettings = blur
        selectAnnotation(id: annotation.id)
        return annotation
    }

    @discardableResult
    mutating func addStroke(
        kind: AnnotationStrokeKind,
        points: [CGPoint],
        color: AnnotationColor,
        lineWidth: CGFloat,
        id: UUID = UUID()
    ) -> Annotation? {
        let clampedLineWidth = AnnotationStrokeStyle.clampedLineWidth(lineWidth)
        let stroke = AnnotationStroke(
            kind: kind,
            points: points,
            color: color,
            lineWidth: clampedLineWidth
        )

        guard stroke.points.count >= 2, stroke.hasVisibleLength else {
            return nil
        }

        let annotation = Annotation(id: id, type: .stroke(stroke), rect: stroke.visibleBounds)
        changeAnnotations { $0.append(annotation) }
        strokeToolSettings.update(stroke.style, for: kind)
        selectAnnotation(id: annotation.id)
        return annotation
    }

    @discardableResult
    mutating func addArrow(
        from startPoint: CGPoint,
        to endPoint: CGPoint,
        color: AnnotationColor,
        lineWidth: CGFloat,
        id: UUID = UUID()
    ) -> Annotation? {
        let arrow = AnnotationArrow(
            startPoint: startPoint,
            endPoint: endPoint,
            color: color,
            lineWidth: AnnotationStrokeStyle.clampedLineWidth(lineWidth)
        )

        guard arrow.hasVisibleLength else {
            return nil
        }

        let annotation = Annotation(id: id, type: .arrow(arrow), rect: arrow.visibleBounds)
        changeAnnotations { $0.append(annotation) }
        strokeToolSettings.arrow = arrow.style
        selectAnnotation(id: annotation.id)
        return annotation
    }

    @discardableResult
    mutating func addRectangle(_ rect: CGRect, id: UUID = UUID()) -> Annotation? {
        guard rect.width > 0, rect.height > 0 else {
            return nil
        }

        let rectangle = rectangleToolSettings.normalized
        let annotation = Annotation(id: id, type: .rectangle(rectangle), rect: rect)
        changeAnnotations { $0.append(annotation) }
        selectAnnotation(id: annotation.id)
        return annotation
    }

    @discardableResult
    mutating func addText(
        _ content: String = "", at origin: CGPoint, wrappingAt width: CGFloat? = nil, id: UUID = UUID()
    ) -> Annotation? {
        finishTextEditing()
        let text = AnnotationText(
            content: content, color: textToolSettings.color, fontSize: textToolSettings.fontSize,
            autoWidth: width == nil)
        let proposed = CGRect(origin: origin, size: CGSize(width: width ?? 0, height: 0))
        guard let rect = textLayout?.fit(text, in: proposed, editing: content.isEmpty) else { return nil }
        let annotation = Annotation(id: id, type: .text(text), rect: rect)
        changeAnnotations { $0.append(annotation) }
        selectAnnotation(id: id)
        if content.isEmpty { editingTextID = id }
        return annotation
    }

    mutating func beginTextEditing(id: UUID) {
        guard editingTextID != id, textContent(id: id) != nil else { return }
        selectAnnotation(id: id)
        editingTextID = id
    }

    mutating func finishTextEditing() {
        guard let id = editingTextID else { return }
        let wasTyping = lastTextEditID == id
        editingTextID = nil
        lastTextEditID = nil
        guard let index = annotations.firstIndex(where: { $0.id == id }),
            case .text(let text) = annotations[index].type
        else { return }
        if text.isBlank {
            annotations.remove(at: index)
            if selectedAnnotationID == id { selectedAnnotationID = nil }
        } else if text.autoWidth, let rect = textLayout?.fit(text, in: annotations[index].rect, editing: false) {
            annotations[index].rect = rect
        }
        if wasTyping, undoHistory.last == annotations { undoHistory.removeLast() }
    }

    mutating func removeAnnotation(id: UUID) {
        if editingTextID == id { editingTextID = nil }
        changeAnnotations { $0.removeAll { $0.id == id } }
        if selectedAnnotationID == id {
            selectedAnnotationID = nil
        }
    }

    mutating func removeSelectedAnnotation() {
        guard let selectedAnnotationID else {
            return
        }

        removeAnnotation(id: selectedAnnotationID)
    }

    mutating func selectAnnotation(id: UUID?) {
        if editingTextID != id { finishTextEditing() }
        lastTextEditID = nil
        selectedAnnotationID = id
        guard let id else {
            return
        }

        switch annotation(id: id)?.type {
        case .blur(let blur):
            blurToolSettings = blur.normalized
        case .rectangle(let rectangle):
            rectangleToolSettings = rectangle.normalized
        case .text(let text):
            textToolSettings.color = text.color
        case .stroke, .arrow, nil:
            break
        }
    }

    @discardableResult
    mutating func selectAnnotation(containing imagePoint: CGPoint) -> UUID? {
        let annotationID = annotationID(containing: imagePoint)
        selectAnnotation(id: annotationID)
        return annotationID
    }

    func annotationID(containing imagePoint: CGPoint) -> UUID? {
        annotations.reversed().first { annotation in
            switch annotation.type {
            case .blur:
                annotation.rect.standardized.contains(imagePoint)
            case .stroke(let stroke):
                stroke.contains(imagePoint, hitPadding: Self.strokeSelectionHitPadding)
            case .arrow(let arrow):
                arrow.contains(imagePoint, hitPadding: Self.arrowSelectionHitPadding)
            case .rectangle, .text:
                annotation.rect.standardized.contains(imagePoint)
            }
        }?.id
    }

    func annotation(id: UUID) -> Annotation? {
        annotations.first { $0.id == id }
    }

    func textContent(id: UUID) -> String? {
        guard case .text(let text) = annotation(id: id)?.type else {
            return nil
        }

        return text.content
    }

    mutating func moveAnnotation(id: UUID, from originalRect: CGRect, by translation: CGSize, within imageSize: CGSize)
    {
        guard let annotation = annotation(id: id) else {
            return
        }

        moveAnnotation(id: id, from: annotation.withRect(originalRect), by: translation, within: imageSize)
    }

    mutating func moveAnnotation(
        id: UUID, from originalAnnotation: Annotation, by translation: CGSize, within imageSize: CGSize
    ) {
        let imageBounds = CGRect(origin: .zero, size: imageSize)
        let movedRect = originalAnnotation.rect.offsetBy(dx: translation.width, dy: translation.height)

        updateAnnotation(id: id, from: originalAnnotation, to: movedRect.clamped(within: imageBounds))
    }

    mutating func resizeAnnotation(
        id: UUID,
        from originalRect: CGRect,
        handle: AnnotationResizeHandle,
        by translation: CGSize,
        within imageSize: CGSize
    ) {
        guard let annotation = annotation(id: id) else {
            return
        }

        resizeAnnotation(
            id: id, from: annotation.withRect(originalRect), handle: handle, by: translation, within: imageSize)
    }

    mutating func resizeAnnotation(
        id: UUID,
        from originalAnnotation: Annotation,
        handle: AnnotationResizeHandle,
        by translation: CGSize,
        within imageSize: CGSize
    ) {
        let imageBounds = CGRect(origin: .zero, size: imageSize)
        if case .text(let text) = originalAnnotation.type {
            guard let index = annotations.firstIndex(where: { $0.id == id }),
                let (resized, rect) = textLayout?.resize(
                    text, rect: originalAnnotation.rect, handle: handle, by: translation)
            else { return }
            changeAnnotations { $0[index] = Annotation(id: id, type: .text(resized), rect: rect) }
            return
        }
        let resizedRect = originalAnnotation.rect.resized(
            by: translation,
            handle: handle,
            within: imageBounds,
            minimumSideLength: Self.minimumAnnotationSideLength
        )

        updateAnnotation(id: id, from: originalAnnotation, to: resizedRect)
    }

    mutating func moveArrowEndpoint(
        _ endpoint: ArrowEndpoint, from original: Annotation, by translation: CGSize, within size: CGSize
    ) {
        guard case .arrow(var arrow) = original.type, selectedAnnotationID == original.id else { return }
        let start = endpoint.point(on: arrow)
        let target = CGPoint(
            x: min(max(start.x + translation.width, 0), size.width),
            y: min(max(start.y + translation.height, 0), size.height))
        switch endpoint {
        case .start: arrow.startPoint = target
        case .end: arrow.endPoint = target
        }
        guard arrow.hasVisibleLength else { return }
        updateSelectedArrow { $0 = arrow }
    }

    // Record one undo step per drag or slider adjustment.
    mutating func setContinuousEditing(_ editing: Bool) {
        if editing {
            if continuousEditStart == nil { continuousEditStart = exportAnnotations }
        } else if let before = continuousEditStart {
            continuousEditStart = nil
            recordUndo(before)
        }
    }

    private mutating func changeAnnotations(
        typingIn textID: UUID? = nil, _ change: (inout [Annotation]) -> Void
    ) {
        if continuousEditStart != nil || (textID != nil && lastTextEditID == textID) {
            change(&annotations)
        } else {
            let before = exportAnnotations
            change(&annotations)
            guard recordUndo(before) else { return }
        }
        lastTextEditID = textID
    }

    @discardableResult
    private mutating func recordUndo(_ before: [Annotation]) -> Bool {
        guard before != exportAnnotations else { return false }
        undoHistory.append(before)
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        return true
    }

    mutating func undoLastAnnotation() {
        guard canUndo, let previous = undoHistory.popLast() else { return }
        editingTextID = nil
        annotations = previous
        selectAnnotation(id: nil)
    }

    mutating func updateSelectedStrokeColor(_ color: AnnotationColor) {
        var style = selectedStrokeStyle
        style.color = color
        setStrokeStyle(style)
        updateSelectedStroke { stroke in
            stroke.color = color
        }
        updateSelectedArrow { arrow in
            arrow.color = color
        }
    }

    mutating func updateSelectedStrokeLineWidth(_ lineWidth: CGFloat) {
        let clampedLineWidth = AnnotationStrokeStyle.clampedLineWidth(lineWidth)
        var style = selectedStrokeStyle
        style.lineWidth = clampedLineWidth
        setStrokeStyle(style)
        updateSelectedStroke { stroke in
            stroke.lineWidth = clampedLineWidth
        }
        updateSelectedArrow { arrow in
            arrow.lineWidth = clampedLineWidth
        }
    }

    mutating func updateSelectedBlurRadius(_ radius: Double) {
        let blur = AnnotationBlur(radius: radius)
        blurToolSettings = blur
        updateSelectedBlur { selectedBlur in
            selectedBlur = blur
        }
    }

    mutating func updateSelectedText(_ text: String) {
        guard let selectedAnnotationID else {
            return
        }

        updateText(id: selectedAnnotationID, text)
    }

    @discardableResult
    mutating func updateText(id: UUID, _ text: String) -> Bool {
        guard let index = annotations.firstIndex(where: { $0.id == id }),
            case .text(var annotation) = annotations[index].type
        else { return false }
        annotation.content = text
        guard let rect = textLayout?.fit(annotation, in: annotations[index].rect, editing: editingTextID == id)
        else { return false }
        changeAnnotations(typingIn: id) {
            $0[index] = Annotation(id: id, type: .text(annotation), rect: rect)
        }
        return true
    }

    mutating func updateSelectedRectangleColor(_ color: AnnotationColor) {
        rectangleToolSettings.color = color
        updateSelectedRectangle { rectangle in
            rectangle.color = color
        }
    }

    mutating func updateSelectedRectangleLineWidth(_ lineWidth: CGFloat) {
        let clampedLineWidth = AnnotationRectangle.clampedLineWidth(lineWidth)
        rectangleToolSettings.lineWidth = clampedLineWidth
        updateSelectedRectangle { rectangle in
            rectangle.lineWidth = clampedLineWidth
        }
    }

    mutating func updateSelectedTextColor(_ color: AnnotationColor) {
        textToolSettings.color = color
        updateSelectedTextAnnotation { text in
            text.color = color
        }
    }

    mutating func updateSelectedTextFontSize(_ fontSize: CGFloat) {
        let clamped = AnnotationText.clampedFontSize(fontSize)
        if selectedTextAnnotation() != nil, !updateSelectedTextAnnotation({ $0.fontSize = clamped }) { return }
        textToolSettings.fontSize = clamped
        hasCustomTextSize = true
    }

    mutating func setTextAutoWidth(_ enabled: Bool) {
        updateSelectedTextAnnotation { $0.autoWidth = enabled }
    }

    func strokeStyle(for kind: AnnotationStrokeKind) -> AnnotationStrokeStyle {
        strokeToolSettings.style(for: kind)
    }

    private mutating func updateAnnotation(id: UUID, from originalAnnotation: Annotation, to rect: CGRect) {
        guard let annotationIndex = annotations.firstIndex(where: { $0.id == id }) else {
            return
        }

        changeAnnotations { marks in
            switch originalAnnotation.type {
            case .stroke(var stroke):
                stroke.transformPoints(from: originalAnnotation.rect, to: rect)
                marks[annotationIndex].type = .stroke(stroke)
                marks[annotationIndex].rect = stroke.visibleBounds
            case .arrow(var arrow):
                arrow.transformPoints(from: originalAnnotation.rect, to: rect)
                marks[annotationIndex].type = .arrow(arrow)
                marks[annotationIndex].rect = arrow.visibleBounds
            case .blur, .rectangle, .text:
                marks[annotationIndex].rect = rect
            }
        }
        selectedAnnotationID = id
    }

    private mutating func updateSelectedStroke(_ update: (inout AnnotationStroke) -> Void) {
        guard let selectedAnnotationID,
            let annotationIndex = annotations.firstIndex(where: { $0.id == selectedAnnotationID }),
            case .stroke(var stroke) = annotations[annotationIndex].type
        else {
            return
        }

        update(&stroke)
        changeAnnotations {
            $0[annotationIndex].type = .stroke(stroke)
            $0[annotationIndex].rect = stroke.visibleBounds
        }
    }

    private mutating func updateSelectedArrow(_ update: (inout AnnotationArrow) -> Void) {
        guard let selectedAnnotationID,
            let annotationIndex = annotations.firstIndex(where: { $0.id == selectedAnnotationID }),
            case .arrow(var arrow) = annotations[annotationIndex].type
        else {
            return
        }

        update(&arrow)
        changeAnnotations {
            $0[annotationIndex].type = .arrow(arrow)
            $0[annotationIndex].rect = arrow.visibleBounds
        }
    }

    private mutating func updateSelectedBlur(_ update: (inout AnnotationBlur) -> Void) {
        guard let selectedAnnotationID,
            let annotationIndex = annotations.firstIndex(where: { $0.id == selectedAnnotationID }),
            case .blur(var blur) = annotations[annotationIndex].type
        else {
            return
        }

        update(&blur)
        changeAnnotations { $0[annotationIndex].type = .blur(blur.normalized) }
    }

    private mutating func updateSelectedRectangle(_ update: (inout AnnotationRectangle) -> Void) {
        guard let selectedAnnotationID,
            let annotationIndex = annotations.firstIndex(where: { $0.id == selectedAnnotationID }),
            case .rectangle(var rectangle) = annotations[annotationIndex].type
        else {
            return
        }

        update(&rectangle)
        changeAnnotations { $0[annotationIndex].type = .rectangle(rectangle.normalized) }
    }

    @discardableResult
    private mutating func updateSelectedTextAnnotation(_ update: (inout AnnotationText) -> Void) -> Bool {
        guard let id = selectedAnnotationID,
            let index = annotations.firstIndex(where: { $0.id == id }),
            case .text(var text) = annotations[index].type
        else { return false }
        update(&text)
        guard let rect = textLayout?.fit(text, in: annotations[index].rect, editing: editingTextID == id)
        else { return false }
        changeAnnotations { $0[index] = Annotation(id: id, type: .text(text), rect: rect) }
        return true
    }

    private func selectedBlurAnnotation() -> AnnotationBlur? {
        guard let selectedAnnotationID,
            case .blur(let blur) = annotation(id: selectedAnnotationID)?.type
        else {
            return nil
        }

        return blur
    }

    private func selectedStrokeAnnotation() -> AnnotationStroke? {
        guard let selectedAnnotationID,
            case .stroke(let stroke) = annotation(id: selectedAnnotationID)?.type
        else {
            return nil
        }

        return stroke
    }

    private func selectedArrowAnnotation() -> AnnotationArrow? {
        guard let selectedAnnotationID,
            case .arrow(let arrow) = annotation(id: selectedAnnotationID)?.type
        else {
            return nil
        }

        return arrow
    }

    private func selectedRectangleAnnotation() -> AnnotationRectangle? {
        guard let selectedAnnotationID,
            case .rectangle(let rectangle) = annotation(id: selectedAnnotationID)?.type
        else {
            return nil
        }

        return rectangle
    }

    private func selectedTextAnnotation() -> AnnotationText? {
        guard let selectedAnnotationID,
            case .text(let text) = annotation(id: selectedAnnotationID)?.type
        else {
            return nil
        }

        return text
    }

    private mutating func setStrokeStyle(_ style: AnnotationStrokeStyle) {
        if settingsTool == .arrow {
            strokeToolSettings.arrow = style.normalized
        } else {
            strokeToolSettings.update(style, for: settingsTool?.strokeKind ?? .pen)
        }
    }

    private var selectedStrokeStyle: AnnotationStrokeStyle {
        if let selectedArrow = selectedArrowAnnotation() {
            return selectedArrow.style
        }

        if let selectedStroke = selectedStrokeAnnotation() {
            return selectedStroke.style
        }

        if selectedTool == .arrow { return strokeToolSettings.arrow }
        guard let strokeKind = selectedTool.strokeKind else {
            return strokeToolSettings.style(for: .pen)
        }

        return strokeToolSettings.style(for: strokeKind)
    }

}

private extension CGRect {
    func clamped(within bounds: CGRect) -> CGRect {
        let rect = standardized
        let bounds = bounds.standardized

        guard bounds.width > 0, bounds.height > 0 else {
            return rect
        }

        let clampedSize = CGSize(
            width: min(rect.width, bounds.width),
            height: min(rect.height, bounds.height)
        )
        let x = min(max(rect.minX, bounds.minX), bounds.maxX - clampedSize.width)
        let y = min(max(rect.minY, bounds.minY), bounds.maxY - clampedSize.height)

        return CGRect(origin: CGPoint(x: x, y: y), size: clampedSize)
    }

    func resized(
        by translation: CGSize,
        handle: AnnotationResizeHandle,
        within bounds: CGRect,
        minimumSideLength: CGFloat
    ) -> CGRect {
        let rect = standardized
        let bounds = bounds.standardized

        guard bounds.width > 0, bounds.height > 0 else {
            return rect
        }

        let minimumWidth = min(minimumSideLength, bounds.width)
        let minimumHeight = min(minimumSideLength, bounds.height)
        var minX = rect.minX
        var minY = rect.minY
        var maxX = rect.maxX
        var maxY = rect.maxY

        switch handle {
        case .topLeft, .left, .bottomLeft:
            minX = clamped(rect.minX + translation.width, minimum: bounds.minX, maximum: maxX - minimumWidth)
        case .top, .bottom:
            break
        case .topRight, .right, .bottomRight:
            maxX = clamped(rect.maxX + translation.width, minimum: minX + minimumWidth, maximum: bounds.maxX)
        }

        switch handle {
        case .topLeft, .top, .topRight:
            minY = clamped(rect.minY + translation.height, minimum: bounds.minY, maximum: maxY - minimumHeight)
        case .left, .right:
            break
        case .bottomLeft, .bottom, .bottomRight:
            maxY = clamped(rect.maxY + translation.height, minimum: minY + minimumHeight, maximum: bounds.maxY)
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func clamped(_ value: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        let lowerBound = min(minimum, maximum)
        let upperBound = max(minimum, maximum)

        return min(max(value, lowerBound), upperBound)
    }
}
