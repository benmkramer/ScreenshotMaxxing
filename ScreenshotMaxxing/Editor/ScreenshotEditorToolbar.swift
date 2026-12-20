import SwiftUI

struct ScreenshotEditorToolbar: ToolbarContent {
    let selectedTool: EditorTool
    let isReady: Bool
    let isEditingText: Bool
    let canUndo: Bool
    let select: (EditorTool) -> Void
    let undo: () -> Void
    let copy: () -> Void
    let save: () -> Void
    let copyAndTrash: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 0) {
                ForEach(EditorTool.implementedTools) { tool in
                    if tool == .pen { separator }
                    Button {
                        select(tool)
                    } label: {
                        Image(systemName: tool.systemImageName)
                            .symbolRenderingMode(tool == .blur ? .hierarchical : .monochrome)
                    }
                    .buttonStyle(EditorIconStyle(selected: tool == selectedTool))
                    .keyboardShortcut(
                        isEditingText ? nil : KeyboardShortcut(KeyEquivalent(tool.shortcut), modifiers: [])
                    )
                    .accessibilityIdentifier("editor-tool-\(tool.rawValue)")
                    .accessibilityLabel(tool.displayName)
                    .accessibilityAddTraits(tool == selectedTool ? .isSelected : [])
                    .help("\(tool.helpText) (\(tool.shortcut.uppercased()))")
                }
                separator
                Button(action: undo) {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(EditorIconStyle())
                .disabled(!canUndo)
                .keyboardShortcut(isEditingText ? nil : KeyboardShortcut("z", modifiers: .command))
                .accessibilityLabel("Undo")
                .accessibilityIdentifier("editor-undo")
                .help("Undo (⌘Z)")
            }
            .fixedSize()
            .disabled(!isReady)
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarSpacer(.flexible, placement: .primaryAction)

        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 0) {
                fileAction(.copyEdited(.image), action: copy).accessibilityIdentifier("editor-copy")
                fileAction(.saveEdited(.image), action: save).accessibilityIdentifier("editor-save")
                separator
                finishButton
            }
            .fixedSize()
            .padding(.trailing, 7)
            .disabled(!isReady)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private var separator: some View {
        Divider().frame(height: 18).padding(.horizontal, 4)
    }

    private func fileAction(_ descriptor: EditorToolbarActionDescriptor, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: descriptor.systemImageName)
        }
        .buttonStyle(EditorIconStyle())
        .accessibilityLabel(descriptor.accessibilityLabel)
        .help(descriptor.helpText)
    }

    private var finishButton: some View {
        let descriptor = EditorToolbarActionDescriptor.copyAndMoveToTrash(.image)
        return Button(role: .destructive, action: copyAndTrash) {
            HStack(spacing: 6) {
                Image(systemName: descriptor.systemImageName).foregroundStyle(.red)
                Text(descriptor.visibleTitle ?? "Copy & Trash").fontWeight(.semibold)
                Text("⌘↩").font(.callout).foregroundStyle(.secondary)
            }
            .font(.body)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .contentShape(Capsule())
        }
        .buttonStyle(FinishButtonStyle())
        .keyboardShortcut(isEditingText ? nil : KeyboardShortcut(.return, modifiers: .command))
        .accessibilityIdentifier("editor-copy-and-trash")
        .accessibilityLabel(descriptor.accessibilityLabel)
        .help(descriptor.helpText)
    }
}

private struct FinishButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Capsule()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.white)
                    .shadow(color: .black.opacity(0.14), radius: 1.5, y: 1)
            }
            .overlay {
                Capsule().strokeBorder(hovered && isEnabled ? Color.red : Color.primary.opacity(0.14))
            }
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.65 : 1)
            .onHover { hovered = $0 }
    }
}

private struct EditorIconStyle: ButtonStyle {
    var selected = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        selected
                            ? Color.accentColor.opacity(0.16) : Color.primary.opacity(hovered && isEnabled ? 0.08 : 0))
            }
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.6 : 1)
            .onHover { hovered = $0 }
    }
}

struct EditorToolOptions: View {
    let tool: EditorTool
    @Binding var state: ScreenshotEditorState
    let isEditingText: Bool
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(tool.displayName).fontWeight(.semibold)
            Divider().frame(height: 18)
            switch tool {
            case .select:
                EmptyView()
            case .blur:
                sizeControl(
                    "Pixel size",
                    value: Binding(
                        get: { state.selectedBlurRadius }, set: { state.updateSelectedBlurRadius($0) }
                    ), range: AnnotationBlur.minimumRadius...AnnotationBlur.maximumRadius)
            case .pen, .highlighter, .arrow:
                swatches(Binding(get: { state.selectedStrokeColor }, set: { state.updateSelectedStrokeColor($0) }))
                sizeControl(
                    "Width",
                    value: Binding(
                        get: { Double(state.selectedStrokeLineWidth) }, set: { state.updateSelectedStrokeLineWidth($0) }
                    ),
                    range: Double(
                        AnnotationStrokeStyle.minimumLineWidth)...Double(AnnotationStrokeStyle.maximumLineWidth))
            case .rectangle:
                swatches(
                    Binding(get: { state.selectedRectangleColor }, set: { state.updateSelectedRectangleColor($0) }))
                sizeControl(
                    "Width",
                    value: Binding(
                        get: { Double(state.selectedRectangleLineWidth) },
                        set: { state.updateSelectedRectangleLineWidth($0) }
                    ),
                    range: Double(AnnotationRectangle.minimumLineWidth)...Double(AnnotationRectangle.maximumLineWidth))
            case .text:
                swatches(Binding(get: { state.selectedTextColor }, set: { state.updateSelectedTextColor($0) }))
                sizeControl(
                    "Size",
                    value: Binding(
                        get: { Double(state.selectedTextFontSize) }, set: { state.updateSelectedTextFontSize($0) }
                    ), range: Double(AnnotationText.minimumFontSize)...Double(AnnotationText.maximumFontSize))
                Button {
                    state.setTextAutoWidth(state.selectedTextUsesAutoWidth != true)
                } label: {
                    Text("Auto width")
                        .padding(.horizontal, 8)
                        .frame(height: 25)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(state.selectedTextUsesAutoWidth == true ? Color.accentColor : Color.primary)
                .background(
                    state.selectedTextUsesAutoWidth == true
                        ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .disabled(state.selectedTextUsesAutoWidth == nil)
                .accessibilityIdentifier("editor-text-auto-width")
                .accessibilityValue(state.selectedTextUsesAutoWidth == true ? "On" : "Off")
                .help("Fit the box to the text. Drag a side to wrap at a fixed width.")
            }

            if state.selectedAnnotationID != nil {
                Divider().frame(height: 18)
                Button(action: remove) { Image(systemName: "minus.circle") }
                    .buttonStyle(EditorIconStyle())
                    .keyboardShortcut(isEditingText ? nil : KeyboardShortcut(.delete, modifiers: []))
                    .accessibilityLabel("Remove selected annotation")
                    .accessibilityIdentifier("editor-remove-annotation")
                    .help("Remove selected annotation (Delete)")
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func sizeControl(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(Color.primary.opacity(0.72)).fixedSize()
            Slider(value: value, in: range, step: 1, onEditingChanged: { state.setContinuousEditing($0) })
                .frame(width: 104)
                .accessibilityLabel("\(tool.displayName) \(label.lowercased())")
                .accessibilityIdentifier("editor-\(tool.rawValue)-slider")
            Text("\(Int(value.wrappedValue.rounded()))")
                .monospacedDigit()
                .frame(width: tool == .text ? 26 : 20, alignment: .trailing)
                .accessibilityIdentifier("editor-\(tool.rawValue)-size")
        }
        .help(sizeHelp(label))
    }

    private func sizeHelp(_ label: String) -> String {
        switch tool {
        case .blur: "Larger values make bigger color blocks"
        case .text: "Font size in image pixels. Drag a corner to scale the text."
        default: "\(tool.displayName) \(label.lowercased())"
        }
    }

    @ViewBuilder private func swatches(_ selection: Binding<AnnotationColor>) -> some View {
        HStack(spacing: 0) {
            ForEach(AnnotationColor.palette, id: \.self) { color in
                let selected = selection.wrappedValue == color
                Button {
                    selection.wrappedValue = color
                } label: {
                    Circle()
                        .fill(Color(annotationColor: color))
                        .overlay { Circle().strokeBorder(Color.primary.opacity(0.18)) }
                        .frame(width: 16, height: 16)
                        .overlay {
                            if selected {
                                Circle().strokeBorder(Color.accentColor, lineWidth: 2).padding(-3)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(color == .white || color == .yellow ? Color.black : .white)
                            }
                        }
                        .frame(width: 25, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tool.displayName) color, \(color.displayName)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(color.displayName)
            }
        }
        Divider().frame(height: 18)
    }
}

private extension AnnotationColor {
    var displayName: String {
        switch self {
        case .red: "Red"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .black: "Black"
        case .white: "White"
        default: "Custom"
        }
    }
}
