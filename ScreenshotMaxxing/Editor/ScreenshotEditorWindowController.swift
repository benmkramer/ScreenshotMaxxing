//
//  ScreenshotEditorWindowController.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import AppKit
import SwiftUI

@MainActor
final class ScreenshotEditorWindowController: NSObject, NSWindowDelegate {
    private let imageURL: URL
    private let capture: Capture?
    private let presentWindow: @MainActor (NSWindow) -> Void
    let imageLoad: Task<ScreenshotImage, Error>
    private var isCopyingAndTrashing = false
    private(set) var window: NSWindow?
    var onHide: (() -> Void)?
    var onClose: ((ScreenshotEditorWindowController) -> Void)?

    init(
        imageURL: URL,
        capture: Capture? = nil,
        presentWindow: @escaping @MainActor (NSWindow) -> Void = AppWindowPresenter.activateAndOrderFront
    ) {
        self.imageURL = imageURL
        self.capture = capture
        self.presentWindow = presentWindow
        // Decode in parallel with building and presenting the window.
        self.imageLoad = Task.detached(priority: .userInitiated) {
            try ScreenshotImage(contentsOf: imageURL)
        }
        super.init()
        self.window = makeWindow(imageURL: imageURL, capture: capture)
        self.window?.delegate = self
    }

    nonisolated static func windowTitle(for imageURL: URL) -> String {
        "\(imageURL.lastPathComponent) - ScreenshotMaxxing"
    }

    func isEditingImage(at candidateURL: URL) -> Bool {
        imageURL.canonicalFileIdentityURL == candidateURL.canonicalFileIdentityURL
    }

    func show() {
        guard let window, !isCopyingAndTrashing else {
            return
        }

        presentWindow(window)
    }

    @discardableResult
    func copyAndTrash(
        annotations: [Annotation],
        pasteboard: NSPasteboard = .general,
        deleteCapture: @escaping @MainActor (Capture) async throws -> Void = {
            try await CaptureMetadataStore().deleteCaptureFromHistoryAndDisk($0)
        },
        reportFailure: @escaping (String) -> Void
    ) -> Task<Void, Never>? {
        guard let window, !isCopyingAndTrashing else { return nil }

        // Keep the existing editor and its unsaved edits available for retry.
        isCopyingAndTrashing = true
        window.orderOut(nil)
        onHide?()
        let changeCount = pasteboard.changeCount

        return Task(priority: .userInitiated) {
            @MainActor func restoreEditor(_ message: String) {
                isCopyingAndTrashing = false
                reportFailure(message)
                show()
            }

            do {
                let png = try await imageLoad.value.clipboardPNG(annotations: annotations)
                guard pasteboard.changeCount == changeCount else {
                    return restoreEditor("Clipboard changed. Copy again to replace it.")
                }
                guard EditorClipboard.copyPNGData(png, to: pasteboard) else {
                    return restoreEditor("Copy failed")
                }
            } catch {
                return restoreEditor(error.localizedDescription)
            }

            if let capture {
                do {
                    try await deleteCapture(capture)
                } catch {
                    return restoreEditor(
                        EditorCopyAndTrashStatus.copiedButMoveToTrashFailedMessage(
                            for: .image, errorDescription: error.localizedDescription
                        ))
                }
            }
            window.close()
        }
    }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
        window = nil
    }

    private func makeWindow(imageURL: URL, capture: Capture?) -> NSWindow {
        let rootView = ScreenshotEditorView(
            imageURL: imageURL,
            imageLoad: imageLoad,
            capture: capture,
            copyAndTrashAction: { [weak self] annotations, reportFailure in
                self?.copyAndTrash(annotations: annotations, reportFailure: reportFailure)
            },
            closeAction: { [weak self] in
                guard let self, !isCopyingAndTrashing else { return }
                self.window?.close()
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.animationBehavior = .none
        window.title = ScreenshotEditorWindowController.windowTitle(for: imageURL)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .line
        window.setContentSize(NSSize(width: 900, height: 620))
        window.contentMinSize = NSSize(width: 640, height: 420)
        window.isReleasedWhenClosed = false
        return window
    }
}
