//
//  PermissionOnboardingView.swift
//  ScreenshotMaxxing
//
//  Created by Ben Kramer on 5/27/26.
//

import AppKit
import Combine
import SwiftUI

@MainActor
final class PermissionOnboardingModel: ObservableObject {
    @Published private(set) var states: [AppPermissionState]
    @Published private(set) var setupStartedPermissions: Set<AppPermission> = []
    @Published private(set) var checkingPermissions: Set<AppPermission> = []

    @Published private(set) var tourStep: HotKeyAction = .captureArea
    @Published var optionsVisible = false
    @Published var shortcutError: String?
    var isShortcutActive: (HotKeyAction) -> Bool = { _ in true }
    var performAction: (HotKeyAction) -> Void = { _ in }
    var changeShortcut: (HotKeyAction, GlobalKeyboardShortcut) -> Bool = { _, _ in false }
    var resetShortcut: ((HotKeyAction) -> GlobalKeyboardShortcut)?

    private(set) var isEditingShortcut = false

    func editShortcut<T>(_ edit: () -> T) -> T {
        isEditingShortcut = true
        shortcutError = nil
        defer {
            isEditingShortcut = false
            refresh()
        }
        return edit()
    }

    func savedPracticeShot(_ mode: CaptureMode, fromOptions: Bool) -> Bool {
        guard allGranted else { return false }
        switch tourStep {
        case .captureArea where mode == .area && !fromOptions:
            tourStep = .showCaptureOptions
        case .showCaptureOptions where fromOptions:
            tourStep = .openHistory
        default:
            return false
        }
        shortcutError = nil
        return true
    }

    func didOpenHistory() {
        if allGranted && tourStep == .openHistory {
            onComplete()
        }
    }

    var onComplete: () -> Void = {}

    private let permissionController: AppPermissionController
    private let openURL: (URL) -> Void
    private let relaunchApp: @MainActor () -> Void

    init(
        permissionController: AppPermissionController,
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        relaunchApp: @escaping @MainActor () -> Void = PermissionOnboardingModel.relaunchCurrentApp
    ) {
        self.permissionController = permissionController
        self.openURL = openURL
        self.relaunchApp = relaunchApp
        self.states = permissionController.permissionStates()
    }

    var allGranted: Bool {
        states.allSatisfy(\.isGranted)
    }

    var needsRelaunch: Bool {
        states.contains { state in
            !state.isGranted && state.permission.requiresRelaunchAfterGrant
                && setupStartedPermissions.contains(state.permission)
        }
    }

    var needsScreenRecording: Bool {
        states.contains { $0.permission == .screenCapture && !$0.isGranted }
    }

    var primaryActionTitle: String {
        needsRelaunch ? "Relaunch" : "Done"
    }

    func refresh() {
        states = permissionController.permissionStates()

        if allGranted {
            setupStartedPermissions = []
        } else {
            tourStep = .captureArea
            shortcutError = nil
        }
    }

    func requestAccess(for permission: AppPermission) async {
        if permission == .screenCapture && setupStartedPermissions.contains(permission) {
            openSettings(for: permission)
            return
        }

        checkingPermissions.insert(permission)
        setupStartedPermissions.insert(permission)
        defer {
            checkingPermissions.remove(permission)
        }

        _ = await permissionController.requestAccessIfNeeded(for: permission)
        refresh()

        guard !permissionController.hasAccess(for: permission) else {
            return
        }

        if permission != .screenCapture {
            openSettings(for: permission)
        }
    }

    func openSettings(for permission: AppPermission) {
        guard let settingsURL = permission.settingsURL else {
            return
        }

        setupStartedPermissions.insert(permission)
        openURL(settingsURL)
    }

    func primaryAction() {
        refresh()

        if allGranted {
            onComplete()
        } else if needsRelaunch {
            relaunchApp()
        }
    }

    func actionTitle(for permission: AppPermission) -> String {
        if permission == .directScreenAccess && setupStartedPermissions.contains(permission) {
            return "Try Again"
        }

        return setupStartedPermissions.contains(permission) ? "Open Settings" : "Set Up"
    }

    func isCheckingAccess(for permission: AppPermission) -> Bool {
        checkingPermissions.contains(permission)
    }

    private static func relaunchCurrentApp() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", Bundle.main.bundlePath]

        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            NSApp.terminate(nil)
        }
    }
}

struct PermissionOnboardingView: View {
    @ObservedObject var model: PermissionOnboardingModel

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.bundleURL.deletingPathExtension().lastPathComponent
    }

    var body: some View {
        VStack(spacing: 16) {
            if model.needsScreenRecording {
                screenRecording
            } else if model.allGranted {
                QuickTourView(model: model)
            } else {
                captureCheck
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 400)
    }

    @ViewBuilder
    private var screenRecording: some View {
        if model.needsRelaunch {
            Text("Turn on Screen Recording").font(.title2.bold())
            Text(
                "Drag this icon into the recording list in System Settings. If it’s already there, just turn on the switch."
            )
            HStack(spacing: 18) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                    .resizable()
                    .frame(width: 72, height: 72)
                    .accessibilityLabel("Drag \(appName) to System Settings")
                    .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                TourCue(symbol: "arrow.right")
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(.secondary)
            }
            Text(appName).font(.headline)
            Button("Reopen System Settings") { model.openSettings(for: .screenCapture) }
                .buttonStyle(.link)
            Divider()
            Text("Once access is on, relaunch if macOS hasn’t already restarted the app.")
                .foregroundStyle(.secondary)
            finishButton
        } else {
            TourCue(symbol: "display")
            Text("Allow screen capture").font(.title2.bold())
            Text("ScreenshotMaxxing needs Screen Recording access to take screenshots and record video.")
            Button("Open System Settings") { model.openSettings(for: .screenCapture) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Button("Use the macOS prompt instead") {
                Task { await model.requestAccess(for: .screenCapture) }
            }
            .buttonStyle(.link)
        }
    }

    private var captureCheck: some View {
        Group {
            Label("Screen Recording allowed", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            TourCue(symbol: "camera.viewfinder")
            Text("Check screen access")
                .font(.headline)
            Text(
                "Take one test screenshot to check access. Allow direct screen access if macOS asks. The app removes the temporary file afterward."
            )
            if model.isCheckingAccess(for: .directScreenAccess) {
                ProgressView("Checking access…")
            } else {
                let retry = model.setupStartedPermissions.contains(.directScreenAccess)
                if retry {
                    Text("The check didn’t finish. Confirm Screen Recording is on and try again.")
                        .foregroundStyle(.secondary)
                }
                Button(retry ? "Try Again" : "Run Capture Check") {
                    Task { await model.requestAccess(for: .directScreenAccess) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var finishButton: some View {
        Button(model.primaryActionTitle) {
            model.primaryAction()
        }
        .keyboardShortcut(.defaultAction)
    }
}

#Preview {
    PermissionOnboardingView(
        model: PermissionOnboardingModel(
            permissionController: AppPermissionController(
                screenCapturePermissionController: ScreenCapturePermissionController(
                    preflightAccess: {
                        false
                    },
                    requestAccess: {
                        false
                    })
            )
        )
    )
}
