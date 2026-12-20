import AppKit
import Carbon
import Testing

@testable import ScreenshotMaxxing

extension ScreenshotMaxxingTests {
    @MainActor
    @Test func settingsUseMacShortcutSymbolsAndKeepFullNames() {
        let history = GlobalKeyboardShortcut.defaultOpenHistory
        #expect(history.compactDisplayString == "⌃\u{2009}⌥\u{2009}⌘\u{2009}H")
        #expect(history.displayString == "Control-Option-Command-H")
        #expect(GlobalKeyboardShortcut.defaultAreaCapture.compactDisplayString == "⌃\u{2009}⇧\u{2009}4")
        #expect(GlobalKeyboardShortcut.defaultCaptureOptions.compactDisplayString == "⌃\u{2009}⇧\u{2009}5")
    }

    @MainActor
    @Test func shortcutRecorderUsesTheRegistrationReturnedByReset() throws {
        let custom = GlobalKeyboardShortcut(keyCode: UInt32(kVK_ANSI_J), carbonModifiers: UInt32(optionKey))
        var attempts = 0
        var recordingChanges: [Bool] = []
        let recorder = ShortcutRecorderButton(
            shortcut: custom,
            onShortcutChange: { _ in false },
            onShortcutReset: {
                attempts += 1
                return attempts == 1 ? custom : .defaultOpenHistory
            },
            onRecordingChange: { recordingChanges.append($0) }
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 160, height: 44),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = recorder
        defer { window.close() }
        let delete = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\u{7f}",
                charactersIgnoringModifiers: "\u{7f}", isARepeat: false, keyCode: UInt16(kVK_Delete)))

        recorder.performClick(nil)
        #expect(recorder.title == "Type shortcut")
        recorder.keyDown(with: delete)
        #expect(attempts == 1)
        #expect(recorder.title == custom.compactDisplayString)
        #expect(recorder.toolTip == custom.displayString)

        recorder.performClick(nil)
        recorder.keyDown(with: delete)
        #expect(attempts == 2)
        #expect(recorder.title == GlobalKeyboardShortcut.defaultOpenHistory.compactDisplayString)
        #expect(recorder.toolTip == GlobalKeyboardShortcut.defaultOpenHistory.displayString)
        #expect(recordingChanges == [true, false, true, false])
    }
}
