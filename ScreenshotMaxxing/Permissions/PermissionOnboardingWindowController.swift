//
//  PermissionOnboardingWindowController.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/27/26.
//

import AppKit
import SwiftUI

@MainActor
final class PermissionOnboardingWindowController: NSWindowController, NSWindowDelegate {
    var onClose: ((PermissionOnboardingWindowController) -> Void)?

    let model: PermissionOnboardingModel

    init(permissionController: AppPermissionController) {
        self.model = PermissionOnboardingModel(permissionController: permissionController)

        let hostingController = NSHostingController(rootView: PermissionOnboardingView(model: model))
        hostingController.sizingOptions = .standardBounds

        let window = NSWindow(contentViewController: hostingController)
        window.title = "Set Up ScreenshotMaxxing"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(hostingController.view.fittingSize)
        window.level = .floating
        window.isReleasedWhenClosed = false

        super.init(window: window)

        window.delegate = self
        model.onComplete = { [weak self] in
            self?.close()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        // Leave the center of the screen clear for System Settings.
        if let window, !window.isVisible, let frame = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(
                NSPoint(x: frame.minX + 16, y: frame.midY + window.frame.height / 2)
            )
        }
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func refresh() {
        model.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }
}
