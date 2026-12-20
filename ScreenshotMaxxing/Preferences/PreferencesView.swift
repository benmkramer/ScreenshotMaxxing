//
//  PreferencesView.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/26/26.
//

import AppKit
import SwiftUI

struct PreferencesView: View {
    static let initialSize = NSSize(width: 536, height: 492)
    static let minimumSize = NSSize(width: 500, height: 360)
    static let backgroundColor = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor(white: dark ? 0.14 : 0.955, alpha: 1)
    }

    @Environment(\.colorScheme) private var colorScheme
    @State private var recordingShortcut: String?
    @State private var preferences: PreferencesData
    private let onAreaCaptureShortcutChange: (GlobalKeyboardShortcut) -> Bool
    private let onCaptureOptionsShortcutChange: (GlobalKeyboardShortcut) -> Bool
    private let onOpenHistoryShortcutChange: (GlobalKeyboardShortcut) -> Bool
    private let onAreaCaptureShortcutReset: () -> GlobalKeyboardShortcut
    private let onCaptureOptionsShortcutReset: () -> GlobalKeyboardShortcut
    private let onOpenHistoryShortcutReset: () -> GlobalKeyboardShortcut
    private let onLaunchAtLoginChange: (Bool) -> Bool
    private let onMonoAudioExportChange: (Bool) -> Bool
    private let onOpenStorageFolder: (String) -> Void

    init(
        preferences: PreferencesData,
        onAreaCaptureShortcutChange: @escaping (GlobalKeyboardShortcut) -> Bool = { _ in true },
        onCaptureOptionsShortcutChange: @escaping (GlobalKeyboardShortcut) -> Bool = { _ in true },
        onOpenHistoryShortcutChange: @escaping (GlobalKeyboardShortcut) -> Bool = { _ in true },
        onAreaCaptureShortcutReset: @escaping () -> GlobalKeyboardShortcut = { .defaultAreaCapture },
        onCaptureOptionsShortcutReset: @escaping () -> GlobalKeyboardShortcut = { .defaultCaptureOptions },
        onOpenHistoryShortcutReset: @escaping () -> GlobalKeyboardShortcut = { .defaultOpenHistory },
        onLaunchAtLoginChange: @escaping (Bool) -> Bool = { _ in true },
        onMonoAudioExportChange: @escaping (Bool) -> Bool = { _ in true },
        onOpenStorageFolder: @escaping (String) -> Void = { path in
            NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
        }
    ) {
        _preferences = State(initialValue: preferences)
        self.onAreaCaptureShortcutChange = onAreaCaptureShortcutChange
        self.onCaptureOptionsShortcutChange = onCaptureOptionsShortcutChange
        self.onOpenHistoryShortcutChange = onOpenHistoryShortcutChange
        self.onAreaCaptureShortcutReset = onAreaCaptureShortcutReset
        self.onCaptureOptionsShortcutReset = onCaptureOptionsShortcutReset
        self.onOpenHistoryShortcutReset = onOpenHistoryShortcutReset
        self.onLaunchAtLoginChange = onLaunchAtLoginChange
        self.onMonoAudioExportChange = onMonoAudioExportChange
        self.onOpenStorageFolder = onOpenStorageFolder
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                shortcutsSection
                settingsSection("Storage", id: "storage") {
                    folderRow("Original captures", id: "originals", path: preferences.originalsFolderPath)
                    Divider()
                    folderRow("Edited captures", id: "edited", path: preferences.editedFolderPath)
                }
                generalSection
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 22)
            .padding(.top, 17)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(
            minWidth: Self.minimumSize.width, idealWidth: Self.initialSize.width,
            minHeight: Self.minimumSize.height, idealHeight: Self.initialSize.height
        )
        .background(Color(nsColor: Self.backgroundColor))
        .accessibilityIdentifier("preferences-root")
    }

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            settingsSection(
                "Keyboard shortcuts", id: "shortcuts",
                hint: recordingShortcut == nil ? "Click a shortcut to change it" : "Esc to cancel, Delete to reset"
            ) {
                shortcutRow(
                    "Capture area", symbol: "viewfinder", id: "area",
                    shortcut: preferences.areaCaptureShortcut, defaultShortcut: .defaultAreaCapture,
                    register: onAreaCaptureShortcutChange, reset: onAreaCaptureShortcutReset
                ) { preferences = preferences.updatingAreaCaptureShortcut($0) }
                Divider()
                shortcutRow(
                    "Capture options", symbol: "macwindow", id: "options",
                    shortcut: preferences.captureOptionsShortcut, defaultShortcut: .defaultCaptureOptions,
                    register: onCaptureOptionsShortcutChange, reset: onCaptureOptionsShortcutReset
                ) { preferences = preferences.updatingCaptureOptionsShortcut($0) }
                Divider()
                shortcutRow(
                    "Open history", symbol: "clock.arrow.circlepath", id: "history",
                    shortcut: preferences.openHistoryShortcut, defaultShortcut: .defaultOpenHistory,
                    register: onOpenHistoryShortcutChange, reset: onOpenHistoryShortcutReset
                ) { preferences = preferences.updatingOpenHistoryShortcut($0) }
            }

            Text("macOS uses ⇧⌘3, ⇧⌘4 and ⇧⌘5 for screenshots by default.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 3)
                .accessibilityLabel(
                    "macOS uses Shift Command 3, Shift Command 4 and Shift Command 5 for screenshots by default.")
        }
    }

    private var generalSection: some View {
        settingsSection("General", id: "general") {
            Toggle(
                isOn: Binding(
                    get: { preferences.launchAtLoginEnabled },
                    set: { enabled in
                        guard onLaunchAtLoginChange(enabled) else { return }
                        preferences = preferences.updatingLaunchAtLoginEnabled(enabled)
                    })
            ) {
                rowLabel("Open at login", symbol: "power")
            }
            .frame(minHeight: 43)
            .accessibilityIdentifier("preferences-login-toggle")
            Divider()
            Toggle(
                isOn: Binding(
                    get: { preferences.monoAudioExportEnabled },
                    set: { enabled in
                        guard onMonoAudioExportChange(enabled) else { return }
                        preferences = preferences.updatingMonoAudioExportEnabled(enabled)
                    })
            ) {
                rowLabel(
                    "Export video audio as mono", symbol: "waveform",
                    detail: "Combine recorded audio into one channel for edited videos.")
            }
            .frame(minHeight: 56)
            .accessibilityIdentifier("preferences-mono-audio-toggle")
        }
        .toggleStyle(.switch)
    }

    private func settingsSection(
        _ title: String, id: String, hint: String? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                    .fontWeight(.semibold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("preferences-\(id)-section")
                Spacer()
                if let hint {
                    Text(hint).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 3)

            VStack(spacing: 0, content: content)
                .padding(.horizontal, 13)
                .background(.white.opacity(colorScheme == .dark ? 0.06 : 1), in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(.primary.opacity(0.08), lineWidth: 0.75)
                        .allowsHitTesting(false)
                }
        }
    }

    private func rowLabel(_ title: String, symbol: String, detail: String? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
        }
    }

    private func shortcutRow(
        _ title: String, symbol: String, id: String,
        shortcut: GlobalKeyboardShortcut, defaultShortcut: GlobalKeyboardShortcut,
        register: @escaping (GlobalKeyboardShortcut) -> Bool,
        reset: @escaping () -> GlobalKeyboardShortcut, update: @escaping (GlobalKeyboardShortcut) -> Void
    ) -> some View {
        let resetShortcut = {
            // A conflicting hot key can prevent restoring the default. Keep the actual registration.
            let registered = reset()
            update(registered)
            return registered
        }

        return HStack(spacing: 10) {
            rowLabel(title, symbol: symbol)
            if shortcut != defaultShortcut {
                Button("Reset") { _ = resetShortcut() }
                    .buttonStyle(.link)
                    .font(.callout)
                    .help("Reset to \(defaultShortcut.displayString)")
                    .accessibilityLabel("Reset \(title) shortcut")
                    .accessibilityIdentifier("preferences-\(id)-reset")
            }
            ShortcutRecorderView(
                shortcut: shortcut,
                onShortcutChange: { newShortcut in
                    guard register(newShortcut) else { return false }
                    update(newShortcut)
                    return true
                },
                onShortcutReset: resetShortcut,
                onRecordingChange: { recordingShortcut = $0 ? id : nil }
            )
            .fixedSize()
            .accessibilityLabel("\(title) shortcut")
            .accessibilityValue(Text(recordingShortcut == id ? "Type shortcut" : shortcut.displayString))
            .accessibilityIdentifier("preferences-\(id)-shortcut")
        }
        .frame(minHeight: 43)
    }

    private func folderRow(_ title: String, id: String, path: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill")
                .font(.system(size: 16))
                .foregroundStyle(.cyan)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(title)
                .textSelection(.enabled)
            Spacer()
            Button("Show in Finder") { onOpenStorageFolder(path) }
                .accessibilityLabel("Show \(title) in Finder")
                .accessibilityIdentifier("preferences-\(id)-folder")
        }
        .frame(minHeight: 43)
        .help(path)
    }
}

#Preview {
    PreferencesView(
        preferences: PreferencesData(
            areaCaptureShortcut: .defaultAreaCapture,
            captureOptionsShortcut: .defaultCaptureOptions,
            openHistoryShortcut: .defaultOpenHistory,
            launchAtLoginEnabled: false,
            originalsFolderPath: "/Users/example/Library/Application Support/ScreenshotMaxxing/Captures/originals",
            editedFolderPath: "/Users/example/Library/Application Support/ScreenshotMaxxing/Captures/edited"
        )
    )
}
