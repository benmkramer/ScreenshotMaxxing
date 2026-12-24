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

    enum TourStep {
        case shortcuts, practice, editor
    }

    @Published var tourStep: TourStep = .shortcuts
    var performAction: (HotKeyAction) -> Void = { _ in }
    var changeShortcut: (HotKeyAction, GlobalKeyboardShortcut) -> Bool = { _, _ in false }
    var resetShortcut: ((HotKeyAction) -> GlobalKeyboardShortcut)?

    func didCaptureScreenshot() {
        if allGranted && tourStep == .practice {
            tourStep = .editor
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
            tourStep = .shortcuts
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
        .frame(width: 360)
    }

    private var screenRecording: some View {
        Group {
            Text("Step 1 of 2 · Screen Recording")
                .font(.headline)
            Text("Open System Settings to allow screenshots and screen recordings.")
            Button("Open System Settings") {
                model.openSettings(for: .screenCapture)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                    .resizable()
                    .frame(width: 68, height: 68)
                    .accessibilityLabel("Drag \(appName) to System Settings")
                    .onDrag {
                        NSItemProvider(object: Bundle.main.bundleURL as NSURL)
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Label("Drag this icon", systemImage: "hand.draw")
                        .font(.headline)
                    Text("Drop it in the screen recording list, then turn on \(appName).")
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.secondary.opacity(0.4), style: StrokeStyle(dash: [5, 4]))
                    .allowsHitTesting(false)
            }

            Text("Already listed? Just turn on the switch. You can also use + to add the app.")
                .foregroundStyle(.secondary)
                .font(.callout)
            if model.needsRelaunch {
                Divider()
                Text("If you’ve enabled access and macOS hasn’t restarted the app, relaunch to continue.")
                    .font(.callout)
                finishButton
            } else {
                Button("Request access with a macOS prompt") {
                    Task { await model.requestAccess(for: .screenCapture) }
                }
                .buttonStyle(.link)
            }
        }
    }

    private var captureCheck: some View {
        Group {
            Label("Screen Recording allowed", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Step 2 of 2 · First Capture Check")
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
