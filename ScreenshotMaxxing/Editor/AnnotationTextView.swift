import SwiftUI

// The view's frame follows zoom while the text system always lays out at the original image size.
struct AnnotationTextView: NSViewRepresentable {
    let text: AnnotationText
    let sourceSize: CGSize
    let editing: Bool
    let update: (String) -> Bool
    let finish: () -> Void

    func makeNSView(context: Context) -> TextBoxView { TextBoxView() }

    func updateNSView(_ view: TextBoxView, context: Context) {
        view.configure(self)
    }

    final class TextBoxView: NSView {
        override var isFlipped: Bool { true }
        private var sourceSize: CGSize = .zero
        private var text: AnnotationText?
        private var editor: InlineTextView?

        func configure(_ model: AnnotationTextView) {
            let styleChanged = text?.fontSize != model.text.fontSize || text?.color != model.text.color
            text = model.text
            sourceSize = model.sourceSize
            needsLayout = true
            needsDisplay = true
            guard model.editing else {
                editor?.removeFromSuperview()
                editor = nil
                return
            }

            let field = editor ?? InlineTextView(size: sourceSize)
            field.update = model.update
            field.finish = model.finish
            if field.string != model.text.content && !field.hasMarkedText() {
                field.string = model.text.content
                field.accepted = model.text.content
            }
            if editor == nil || styleChanged {
                let attributes = AnnotationTextLayout.attributes(for: model.text)
                field.textStorage?.setAttributes(
                    attributes, range: NSRange(location: 0, length: field.string.utf16.count))
                field.typingAttributes = attributes
                field.insertionPointColor = .controlAccentColor
            }
            if editor == nil {
                editor = field
                addSubview(field)
                DispatchQueue.main.async { [weak field] in
                    guard let field, let window = field.window else { return }
                    window.makeFirstResponder(field)
                    field.selectAll(nil)
                }
            }
        }

        override func layout() {
            super.layout()
            guard let editor, sourceSize.width > 0, sourceSize.height > 0 else { return }
            editor.frame = bounds
            editor.bounds = CGRect(origin: .zero, size: sourceSize)
            editor.textContainer?.size = CGSize(width: sourceSize.width, height: CGFloat.greatestFiniteMagnitude)
        }

        override func draw(_ dirtyRect: NSRect) {
            guard var text, sourceSize.width > 0, sourceSize.height > 0,
                let context = NSGraphicsContext.current?.cgContext
            else { return }
            if editor != nil && !text.content.isEmpty { return }
            context.saveGState()
            if editor != nil {
                text.content = AnnotationText.placeholder
                context.setAlpha(0.48)
            }
            context.scaleBy(x: bounds.width / sourceSize.width, y: bounds.height / sourceSize.height)
            context.clip(to: CGRect(origin: .zero, size: sourceSize))
            AnnotationTextLayout(text, width: sourceSize.width).draw(at: .zero)
            context.restoreGState()
        }
    }

    private final class InlineTextView: NSTextView {
        var update: ((String) -> Bool)?
        var finish: (() -> Void)?
        var accepted = ""
        private let storage = NSTextStorage()

        init(size: CGSize) {
            let container = NSTextContainer(size: size)
            let manager = NSLayoutManager()
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            super.init(frame: CGRect(origin: .zero, size: size), textContainer: container)
            drawsBackground = false
            isRichText = false
            allowsUndo = true
            isAutomaticQuoteSubstitutionEnabled = false
            isAutomaticDashSubstitutionEnabled = false
            usesAdaptiveColorMappingForDarkAppearance = false
            isHorizontallyResizable = false
            isVerticallyResizable = false
            textContainerInset = .zero
            self.textContainer?.lineFragmentPadding = 0
            self.textContainer?.widthTracksTextView = false
            self.textContainer?.heightTracksTextView = false
            setAccessibilityLabel("Text annotation")
            setAccessibilityIdentifier("editor-inline-text")
        }

        required init?(coder: NSCoder) { nil }

        override func cancelOperation(_ sender: Any?) {
            if hasMarkedText() {
                super.cancelOperation(sender)
            } else {
                finish?()
            }
        }

        override func didChangeText() {
            super.didChangeText()
            guard !hasMarkedText() else { return }
            if update?(string) == false {
                string = accepted
                setSelectedRange(NSRange(location: accepted.utf16.count, length: 0))
            } else {
                accepted = string
            }
        }
    }
}
