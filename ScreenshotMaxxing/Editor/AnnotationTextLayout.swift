import AppKit

// All layout and drawing use source pixels. Each renderer owns its TextKit stack, including
// when an edited PNG is being prepared off the main actor.
nonisolated struct AnnotationTextLayout {
    let storage: NSTextStorage
    let manager: NSLayoutManager
    let container: NSTextContainer

    static func attributes(for text: AnnotationText) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byWordWrapping
        return [
            .font: NSFont.systemFont(ofSize: text.fontSize, weight: .semibold),
            .foregroundColor: NSColor(
                calibratedRed: text.color.red, green: text.color.green, blue: text.color.blue, alpha: 1),
            .paragraphStyle: paragraph,
        ]
    }

    init(_ text: AnnotationText, width: CGFloat) {
        // Include the insertion line after a trailing return, even before the next keystroke.
        var content = text.content
        if content.isEmpty || content.last?.isNewline == true { content += "\u{200B}" }
        storage = NSTextStorage(string: content, attributes: Self.attributes(for: text))
        manager = NSLayoutManager()
        container = NSTextContainer(size: CGSize(width: max(1, width), height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        manager.ensureLayout(for: container)
    }

    var size: CGSize {
        let used = manager.usedRect(for: container)
        return CGSize(width: ceil(used.maxX) + 2, height: ceil(used.maxY) + 1)
    }

    func draw(at origin: CGPoint) {
        manager.drawGlyphs(forGlyphRange: manager.glyphRange(for: container), at: origin)
    }
}

struct TextBoxLayout: Equatable {
    let imageSize: CGSize
    let pixelsPerPoint: CGFloat

    init(_ geometry: ImageCanvasGeometry) {
        imageSize = geometry.imageSize
        pixelsPerPoint = geometry.imageSize.width / max(1, geometry.imageRect.width)
    }

    var startingFontSize: CGFloat {
        let target = (20 * pixelsPerPoint).rounded()
        return AnnotationText.clampedFontSize(min(target, floor(imageSize.height / 1.5), floor(imageSize.width / 2)))
    }

    func fit(_ text: AnnotationText, in proposed: CGRect, editing: Bool) -> CGRect? {
        guard imageSize.width > 0, imageSize.height > 0 else { return nil }
        let minimum = min(imageSize.width, ceil(max(text.fontSize * 1.4, 26 * pixelsPerPoint)))
        let editingWidth = min(imageSize.width, max(minimum, ceil(128 * pixelsPerPoint)))
        let requestedWidth = text.autoWidth ? (editing ? editingWidth : minimum) : max(minimum, proposed.width)
        let width = min(imageSize.width, requestedWidth)
        let x = min(max(0, proposed.minX), imageSize.width - width)
        let available = text.autoWidth ? imageSize.width - x : width
        let measured = AnnotationTextLayout(text, width: available).size
        guard measured.height <= imageSize.height else { return nil }
        let fittedWidth = text.autoWidth ? min(available, max(width, measured.width)) : width
        let y = min(max(0, proposed.minY), imageSize.height - measured.height)
        return CGRect(x: x, y: y, width: fittedWidth, height: measured.height)
    }

    func resize(
        _ text: AnnotationText, rect: CGRect, handle: AnnotationResizeHandle, by delta: CGSize
    ) -> (AnnotationText, CGRect)? {
        let left = handle == .left || handle == .topLeft || handle == .bottomLeft
        let top = handle == .topLeft || handle == .topRight
        let dx = left ? -delta.width : delta.width
        let dy = top ? -delta.height : delta.height
        let availableWidth = left ? rect.maxX : imageSize.width - rect.minX
        var result = text
        if handle == .left || handle == .right {
            result.autoWidth = false
            let minWidth = max(text.fontSize * 1.4, 26 * pixelsPerPoint)
            let width = min(availableWidth, max(rect.width + dx, ceil(minWidth)))
            let proposed = CGRect(
                x: left ? rect.maxX - width : rect.minX, y: rect.minY, width: width, height: rect.height)
            guard let fitted = fit(result, in: proposed, editing: false) else { return nil }
            return (result, fitted)
        }

        guard handle != .top, handle != .bottom, rect.width > 0, rect.height > 0 else { return nil }
        // Project the pointer onto the diagonal to keep type proportional and the opposite corner fixed.
        let change = (rect.width * dx + rect.height * dy) / (rect.width * rect.width + rect.height * rect.height)
        let availableHeight = top ? rect.maxY : imageSize.height - rect.minY
        let scale = min(1 + change, availableWidth / rect.width, availableHeight / rect.height)
        result.fontSize = AnnotationText.clampedFontSize((text.fontSize * scale).rounded())
        let width = min(availableWidth, ceil(rect.width * result.fontSize / text.fontSize))
        let measured = AnnotationTextLayout(result, width: width).size
        guard measured.height <= availableHeight else { return nil }
        let height = measured.height
        return (
            result,
            CGRect(
                x: left ? rect.maxX - width : rect.minX, y: top ? rect.maxY - height : rect.minY,
                width: width, height: height)
        )
    }
}
