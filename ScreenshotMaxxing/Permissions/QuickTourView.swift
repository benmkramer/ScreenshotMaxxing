import SwiftUI

struct QuickTourView: View {
    @ObservedObject var model: PermissionOnboardingModel
    @State private var recording: HotKeyAction?
    private let store = ShortcutSettingsStore()

    var body: some View {
        VStack(spacing: 16) {
            switch model.tourStep {
            case .shortcuts:
                shortcuts
            case .practice:
                practice
            case .editor:
                editor
            }

            Button(model.tourStep == .editor ? "Done" : "Skip Tour") {
                model.primaryAction()
            }
            .buttonStyle(.link)
        }
        .buttonStyle(.borderedProminent)
    }

    private var shortcuts: some View {
        Group {
            Label("Ready to capture", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Choose your shortcuts").font(.title2.bold())
            Text("Keep these shortcuts or click one and press a new combination.")
            VStack(spacing: 10) {
                row("Capture Area", .captureArea, store.areaCaptureShortcut())
                Divider()
                row("Capture Options", .showCaptureOptions, store.captureOptionsShortcut())
                Divider()
                row("History", .openHistory, store.openHistoryShortcut())
            }
            .padding(14)
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            Text(
                recording == nil
                    ? "Changes save immediately. You can edit them later in Settings."
                    : "Press Esc to cancel or Delete to reset."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            Button("Try a Screenshot") { model.tourStep = .practice }
        }
    }

    private func row(_ title: String, _ action: HotKeyAction, _ shortcut: GlobalKeyboardShortcut) -> some View {
        HStack {
            Text(title)
            Spacer()
            ShortcutRecorderView(
                shortcut: shortcut,
                onShortcutChange: { value in
                    guard model.changeShortcut(action, value) else { return false }
                    model.refresh()
                    return true
                },
                onShortcutReset: {
                    let value = model.resetShortcut?(action) ?? shortcut
                    model.refresh()
                    return value
                },
                onRecordingChange: { recording = $0 ? action : nil }
            )
            .fixedSize()
            .accessibilityLabel("\(title) shortcut")
        }
    }

    private var practice: some View {
        Group {
            Text("Capture the card").font(.title2.bold())
            Text(
                "Press **\(store.areaCaptureShortcut().displayString)** or click Capture Area, then drag a box around the card below."
            )
            HStack(spacing: 16) {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 44))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Summit Trail").font(.title3.bold())
                    Text("3.2 miles · 850 ft climb").font(.callout)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(
                LinearGradient(
                    colors: [.indigo, Color(red: 0, green: 0.38, blue: 0.4)], startPoint: .topLeading,
                    endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14))
            Text("This screenshot goes into local History. Press Esc during selection to cancel.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Capture Area") { model.performAction(.captureArea) }
            Button("Back to Shortcuts") { model.tourStep = .shortcuts }.buttonStyle(.plain)
        }
    }

    private var editor: some View {
        Group {
            Text("Mark up your screenshot").font(.title2.bold())
            Text(
                "Click the editor, press **A**, then drag to draw an arrow. Press **H** and drag over text to highlight it."
            )
            Divider()
            Text(
                "Use **\(store.openHistoryShortcut().displayString)** to revisit captures. Press **\(store.captureOptionsShortcut().displayString)** to explore window capture, fullscreen shots and video recording."
            )
            HStack {
                Button("Open History") { finishAndOpen(.openHistory) }
                Button("Capture Options") { finishAndOpen(.showCaptureOptions) }
                    .buttonStyle(.bordered)
            }
        }
    }

    private func finishAndOpen(_ action: HotKeyAction) {
        model.performAction(action)
        model.onComplete()
    }
}
