import SwiftUI

struct TourCue: View {
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 34, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            .accessibilityHidden(true)
    }
}

struct QuickTourView: View {
    @ObservedObject var model: PermissionOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recording = false
    private let store = ShortcutSettingsStore()
    private var step: HotKeyAction { model.tourStep }

    private var shortcut: GlobalKeyboardShortcut {
        switch step {
        case .captureArea: store.areaCaptureShortcut()
        case .showCaptureOptions: store.captureOptionsShortcut()
        case .openHistory: store.openHistoryShortcut()
        }
    }

    private var actionTitle: String {
        switch step {
        case .captureArea: "Capture Area"
        case .showCaptureOptions: "Open Capture Options"
        case .openHistory: "Open History"
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Quick Tour · \(Int(step.rawValue)) of 3")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            ProgressView(value: Double(step.rawValue), total: 3)
                .frame(width: 110)
            guidance
            if step != .showCaptureOptions || !model.optionsVisible {
                shortcutControl
                Button(actionTitle) { model.performAction(step) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            Button("Skip Tour") { model.primaryAction() }
                .buttonStyle(.link)
        }
        .id(step)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
    }

    @ViewBuilder
    private var guidance: some View {
        switch step {
        case .captureArea:
            Text("Capture the card").font(.title2.bold())
            Text("Use the shortcut or button below, then drag a box around the trail card.")
            practiceCard
            Text("Practice shots save to local History. Press Esc during selection to cancel.")
                .font(.callout).foregroundStyle(.secondary)
        case .showCaptureOptions:
            if model.optionsVisible {
                TourCue(symbol: "arrow.down.circle.fill")
                Text("Choose a screenshot").font(.title2.bold())
                Text("In the Screenshot tab below, choose Window and click a window. Area and Fullscreen work too.")
            } else {
                TourCue(symbol: "rectangle.3.group")
                Text("Try Capture Options").font(.title2.bold())
                Text(
                    "Your first shot is saved. Open the toolbar to take a second screenshot using Area, Window or Fullscreen."
                )
            }
        case .openHistory:
            TourCue(symbol: "photo.stack")
            Text("Find your two shots").font(.title2.bold())
            Text("Open History to finish. Open either screenshot and press A to draw an arrow or H to highlight text.")
        }
    }

    private var shortcutControl: some View {
        VStack(spacing: 8) {
            HStack {
                Text(recording ? "Press new keys" : "Shortcut").font(.headline)
                Spacer()
                ShortcutRecorderView(
                    shortcut: shortcut,
                    onShortcutChange: { value in
                        model.editShortcut { model.changeShortcut(step, value) }
                    },
                    onShortcutReset: {
                        model.editShortcut { model.resetShortcut?(step) ?? shortcut }
                    },
                    onRecordingChange: { recording = $0 }
                )
                .fixedSize()
                .accessibilityLabel("\(actionTitle) shortcut")
                .accessibilityValue(Text(shortcut.displayString))
            }
            if let error = model.shortcutError {
                Text(error).foregroundStyle(.orange)
            } else if !model.isShortcutActive(step) {
                Label(
                    "Shortcut unavailable. Choose new keys or use the button below.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
            Text(recording ? "Esc cancels · Delete restores the default" : "Click the keys to change them.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
    }

    private var practiceCard: some View {
        HStack(spacing: 16) {
            Image(systemName: "mountain.2.fill").font(.system(size: 40))
            VStack(alignment: .leading, spacing: 4) {
                Text("Summit Trail").font(.title3.bold())
                Text("3.2 miles · 850 ft climb").font(.callout)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 98)
        .background(
            LinearGradient(
                colors: [.indigo, Color(red: 0, green: 0.38, blue: 0.4)], startPoint: .topLeading,
                endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay {
            GeometryReader { proxy in
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                    let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3)
                    let scale = reduceMotion ? 1.0 : min(1, 0.12 + time / 1.6)
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(.white, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .frame(width: proxy.size.width * scale, height: proxy.size.height * scale)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "cursorarrow").foregroundStyle(.white).shadow(radius: 2).offset(
                                x: 6, y: 10)
                        }
                }
            }
            .padding(8)
            .accessibilityHidden(true)
        }
    }
}
