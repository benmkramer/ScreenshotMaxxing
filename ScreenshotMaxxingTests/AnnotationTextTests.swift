import AppKit
import CoreImage
import Testing
@testable import ScreenshotMaxxing

extension ScreenshotMaxxingTests {
    @MainActor
    private func textEditor(width: CGFloat = 1200, height: CGFloat = 680) -> ScreenshotEditorState {
        var editor = ScreenshotEditorState(originalImageURL: URL(fileURLWithPath: "/tmp/text.png"), selectedTool: .text)
        editor.configureTextLayout(
            ImageCanvasGeometry(
                imageSize: CGSize(width: width, height: height), containerSize: CGSize(width: 640, height: 420),
                displayScale: 2, previewInset: 20))
        return editor
    }

    @MainActor
    @Test func textStartsAtReadableSizeAndStaysPutOnZoom() throws {
        for width: CGFloat in [600, 1200, 3000, 4800] {
            var state = textEditor(width: width)
            let mark = state.addText("Launch day", at: CGPoint(x: 10, y: 10))
            let added = try #require(mark)
            let scale = min(0.5, 600 / width)
            #expect(abs(state.selectedTextFontSize * scale - 20) <= 0.5)
            state.configureTextLayout(
                ImageCanvasGeometry(
                    imageSize: CGSize(width: width, height: 680), containerSize: CGSize(width: 900, height: 520),
                    displayScale: 2, zoomScale: 2, previewInset: 20))
            #expect(state.annotations == [added])
        }
    }

    @MainActor
    @Test func autoWidthGrowsAndShrinksWithTypingIncludingTrailingLines() throws {
        var state = textEditor()
        let added = state.addText(at: CGPoint(x: 100, y: 70))
        let draft = try #require(added)
        #expect(draft.rect.width >= 256)
        #expect(state.exportAnnotations.isEmpty)
        let phrase = "Launch day brought in 24,809 visitors"
        state.updateSelectedText(phrase)
        let wide = try #require(state.annotations.first?.rect)
        #expect(wide.width > draft.rect.width)
        state.updateSelectedText(phrase + "\n")
        let multiline = try #require(state.annotations.first?.rect)
        #expect(multiline.height > wide.height)
        state.updateSelectedText("Short")
        state.finishTextEditing()
        let small = try #require(state.annotations.first?.rect)
        #expect(small.width < wide.width && small.height < multiline.height)
        #expect(state.exportAnnotations == state.annotations)
        state.undoLastAnnotation()
        #expect(state.annotations.isEmpty && !state.canUndo)
    }

    @MainActor
    @Test func clearingANewLabelLeavesNoDraftOrRedundantUndo() {
        var state = textEditor()
        state.addBlurRect(CGRect(x: 12, y: 14, width: 80, height: 50))
        let before = state.annotations
        state.addText(at: CGPoint(x: 150, y: 150))
        state.updateSelectedText("Temporary")
        state.updateSelectedText("")
        state.finishTextEditing()
        #expect(state.annotations == before)
        state.undoLastAnnotation()
        #expect(state.annotations.isEmpty)
    }

    @MainActor
    @Test func fixedTextWidthWrapsAndAutoWidthReleasesIt() throws {
        var state = textEditor()
        let original = state.addText("An automatically sized caption", at: CGPoint(x: 160, y: 100))
        let label = try #require(original)
        let size = state.selectedTextFontSize
        state.resizeAnnotation(
            id: label.id, from: label, handle: .right,
            by: CGSize(width: 230 - label.rect.width, height: 90), within: CGSize(width: 1200, height: 680))
        let wrapped = try #require(state.annotations.first)
        #expect(wrapped.rect.width == 230 && wrapped.rect.height > label.rect.height)
        #expect(state.selectedTextUsesAutoWidth == false)
        #expect(state.selectedTextFontSize == size)
        state.updateSelectedText("A short note")
        #expect(state.annotations.first?.rect.width == 230)
        state.setTextAutoWidth(true)
        #expect(state.selectedTextUsesAutoWidth == true)
        #expect(state.annotations.first?.rect.width != 230)
        state.undoLastAnnotation()
        #expect(state.annotations.first?.rect.width == 230)
        state.undoLastAnnotation()
        #expect(state.annotations == [wrapped])
        state.undoLastAnnotation()
        #expect(state.annotations == [label])
    }

    @MainActor
    @Test func textCornersPreserveOppositeCornerAndUndoAsOneDrag() throws {
        for handle in [AnnotationResizeHandle.topLeft, .bottomLeft, .topRight, .bottomRight] {
            var state = textEditor()
            let original = state.addText("New", at: CGPoint(x: 530, y: 284))
            let label = try #require(original)
            let left = handle == .topLeft || handle == .bottomLeft
            let top = handle == .topLeft || handle == .topRight
            let size = state.selectedTextFontSize
            state.setContinuousEditing(true)
            for delta: CGFloat in [25, 50, 90] {
                state.resizeAnnotation(
                    id: label.id, from: label, handle: handle,
                    by: CGSize(width: left ? -delta : delta, height: top ? -delta : delta),
                    within: CGSize(width: 1200, height: 680))
            }
            state.setContinuousEditing(false)
            let grown = try #require(state.annotations.first?.rect)
            #expect(grown.width > label.rect.width && grown.height > label.rect.height)
            #expect(state.selectedTextFontSize > size)
            #expect(left ? grown.maxX == label.rect.maxX : grown.minX == label.rect.minX)
            #expect(top ? grown.maxY == label.rect.maxY : grown.minY == label.rect.minY)
            state.undoLastAnnotation()
            #expect(state.annotations == [label])
        }
    }

    @MainActor
    @Test func textAtImageEdgeWrapsThenRejectsImpossibleEditsWithoutLosingText() throws {
        var state = textEditor()
        let added = state.addText(at: CGPoint(x: 1199, y: 679))
        let draft = try #require(added)
        let value = "A note at the bottom right"
        state.updateSelectedText(value)
        let wrapped = try #require(state.annotations.first)
        #expect(wrapped.rect.height > draft.rect.height)
        #expect(wrapped.rect.maxX <= 1200 && wrapped.rect.maxY <= 680)
        let accepted = state.updateText(id: draft.id, String(repeating: "row\n", count: 80))
        #expect(!accepted)
        #expect(state.annotations == [wrapped])
        state.finishTextEditing()
        let saved = state.annotations
        state.beginTextEditing(id: draft.id)
        state.updateSelectedText("  \n")
        state.selectTool(.arrow)
        #expect(state.annotations.isEmpty && state.editingTextID == nil)
        state.undoLastAnnotation()
        #expect(state.annotations == saved)
    }

    @MainActor
    @Test func wrappedTextExportsAllLinesInsideSelectedArea() throws {
        var state = textEditor(width: 500, height: 350)
        state.updateSelectedTextColor(.blue)
        state.updateSelectedTextFontSize(32)
        let added = state.addText("Shipping today\nNext week", at: CGPoint(x: 45, y: 22), wrappingAt: 180)
        let label = try #require(added)
        let source = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 500, height: 350))
        let png = try ImageRenderer().renderPNG(sourceImage: source, annotations: state.exportAnnotations)
        let bitmap = try #require(NSBitmapImageRep(data: png))
        var painted = Set<Int>()
        var outside = false
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                    color.blueComponent > 0.5, color.redComponent < 0.4
                else { continue }
                painted.insert(y)
                if !label.rect.contains(CGPoint(x: x, y: y)) { outside = true }
            }
        }
        #expect(!outside)
        #expect(painted.contains { CGFloat($0) < label.rect.minY + 32 })
        #expect(painted.contains { CGFloat($0) > label.rect.maxY - 24 })
        #expect(label.rect.height > 80)
    }
}
