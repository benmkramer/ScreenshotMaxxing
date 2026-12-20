//
//  ShortcutsModule.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import AppKit
import Carbon
import SwiftUI

struct ShortcutRecorderView: NSViewRepresentable {
    let shortcut: GlobalKeyboardShortcut
    let onShortcutChange: (GlobalKeyboardShortcut) -> Bool
    let onShortcutReset: () -> GlobalKeyboardShortcut
    let onRecordingChange: (Bool) -> Void

    init(
        shortcut: GlobalKeyboardShortcut,
        onShortcutChange: @escaping (GlobalKeyboardShortcut) -> Bool,
        onShortcutReset: (() -> GlobalKeyboardShortcut)? = nil,
        onRecordingChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.shortcut = shortcut
        self.onShortcutChange = onShortcutChange
        self.onShortcutReset = onShortcutReset ?? { shortcut }
        self.onRecordingChange = onRecordingChange
    }

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        ShortcutRecorderButton(
            shortcut: shortcut,
            onShortcutChange: onShortcutChange,
            onShortcutReset: onShortcutReset,
            onRecordingChange: onRecordingChange
        )
    }

    func updateNSView(_ nsView: ShortcutRecorderButton, context: Context) {
        nsView.setShortcut(shortcut)
        nsView.onShortcutChange = onShortcutChange
        nsView.onShortcutReset = onShortcutReset
        nsView.onRecordingChange = onRecordingChange
    }
}

final class ShortcutRecorderButton: NSButton {
    var onShortcutChange: (GlobalKeyboardShortcut) -> Bool
    var onShortcutReset: () -> GlobalKeyboardShortcut
    var onRecordingChange: (Bool) -> Void

    private var shortcut: GlobalKeyboardShortcut
    private var isRecording = false

    init(
        shortcut: GlobalKeyboardShortcut,
        onShortcutChange: @escaping (GlobalKeyboardShortcut) -> Bool,
        onShortcutReset: @escaping () -> GlobalKeyboardShortcut,
        onRecordingChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.shortcut = shortcut
        self.onShortcutChange = onShortcutChange
        self.onShortcutReset = onShortcutReset
        self.onRecordingChange = onRecordingChange
        super.init(frame: .zero)

        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(startRecording)
        focusRingType = .default
        refreshTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        size.width = max(size.width, 110)
        return size
    }

    func setShortcut(_ shortcut: GlobalKeyboardShortcut) {
        self.shortcut = shortcut

        if !isRecording {
            refreshTitle()
        }
    }

    @objc private func startRecording() {
        guard window?.makeFirstResponder(self) == true else { return }
        isRecording = true
        title = "Type shortcut"
        toolTip = "Press Escape to cancel or Delete to reset."
        onRecordingChange(true)
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        if Int(event.keyCode) == kVK_Escape {
            stopRecording()
            return
        }

        let isUnmodifiedDelete =
            (Int(event.keyCode) == kVK_Delete || Int(event.keyCode) == kVK_ForwardDelete)
            && GlobalKeyboardShortcut.carbonModifiers(from: event.modifierFlags) == 0

        if isUnmodifiedDelete {
            shortcut = onShortcutReset()
            stopRecording()
            return
        }

        guard let newShortcut = GlobalKeyboardShortcut(event: event) else {
            NSSound.beep()
            return
        }

        if onShortcutChange(newShortcut) {
            shortcut = newShortcut
        }

        stopRecording()
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        finishRecording()
        return true
    }

    private func stopRecording() {
        finishRecording()
        if window?.firstResponder === self {
            window?.makeFirstResponder(nil)
        }
    }

    private func finishRecording() {
        if isRecording {
            isRecording = false
            onRecordingChange(false)
        }
        refreshTitle()
    }

    private func refreshTitle() {
        title = shortcut.compactDisplayString
        toolTip = shortcut.displayString
    }
}
