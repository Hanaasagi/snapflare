import AppKit
import SwiftUI

/// The bar of the editing of a selection in place (M10.5, F-014, ADR-042): a handle to carry it
/// by, the tools of the editor, undo and redo, and the two ways to end: ✕ gives the screenshot up
/// and ✓ keeps it, copies it and saves it, as the screenshot of every other flow is.
///
/// It is the editor's bar in little: the same buttons and the same pictures, and a click on the
/// tool that is on folds and unfolds the card of its attributes, which is a view of its own over
/// the picture (`QuickEditLayerView`). There is no crop among the tools, since the selection is
/// what is cut, and no zoom: the picture is the screen, at 100%.
///
/// The handle at the left end is a picture only. What takes hold of the bar is a view that lies
/// over it (`QuickEditGripView`), which is told where the handle is: `gripFrame`.
struct QuickEditBar: View {
    @ObservedObject var state: EditorState
    let onCancel: () -> Void
    let onConfirm: () -> Void
    /// Told where the buttons of the tools are, in the coordinates of this view with the origin at
    /// its top left, when the bar is laid out and whenever they move.
    let onToolFrames: ([EditorTool: CGRect]) -> Void

    @Environment(\.colorScheme) private var colorScheme

    /// The name of the coordinate space that the frames of the buttons are in.
    static let space = "quickEdit.bar"
    /// How high the bar is, in points.
    static let height: CGFloat = 40
    private static let padding: CGFloat = 8
    private static let cornerRadius: CGFloat = 10
    /// The width of the handle.
    private static let gripWidth: CGFloat = 18

    /// Where the handle is, in the coordinates of the bar with the origin at its top left.
    static let gripFrame = CGRect(x: padding, y: 0, width: gripWidth, height: height)

    init(
        state: EditorState, onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void,
        onToolFrames: @escaping ([EditorTool: CGRect]) -> Void = { _ in }
    ) {
        self.state = state
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        self.onToolFrames = onToolFrames
    }

    /// White in the light appearance, and the color of a window in the dark one, as the card of
    /// the attributes is: the bar and the card are one family, raised above the picture.
    private var fill: Color {
        Color(nsColor: colorScheme == .dark ? .windowBackgroundColor : .controlBackgroundColor)
    }

    var body: some View {
        HStack(spacing: 4) {
            GripPicture()
                .frame(width: Self.gripWidth, height: Self.height)
            divider
            ForEach(QuickEditController.tools, id: \.self) { tool in
                BarButton(
                    icon: .tool(tool), title: "editor.tool.\(tool.rawValue)",
                    isSelected: state.tool == tool
                ) {
                    state.pressTool(tool)
                }
                .background(ToolFrameReporter(tool: tool, space: Self.space))
            }
            divider
            BarButton(
                icon: .undo, title: "editor.action.undo", help: "editor.action.undo.help",
                isEnabled: state.canUndo
            ) {
                state.undo()
            }
            BarButton(
                icon: .redo, title: "editor.action.redo", help: "editor.action.redo.help",
                isEnabled: state.canRedo
            ) {
                state.redo()
            }
            divider
            HStack(spacing: 6) {
                EndButton(
                    role: .cancel, name: "quickEdit.cancel", help: "quickEdit.cancel.help",
                    action: onCancel)
                EndButton(
                    role: .apply, name: "quickEdit.confirm", help: "quickEdit.confirm.help",
                    action: onConfirm)
            }
        }
        .padding(.horizontal, Self.padding)
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous).fill(fill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(ToolFramesKey.self, perform: onToolFrames)
        .fixedSize()
    }

    private var divider: some View {
        Divider().frame(height: 18).padding(.horizontal, 6)
    }

    /// Two columns of three dots: the handle that the bar is carried by.
    private struct GripPicture: View {
        var body: some View {
            HStack(spacing: 3) {
                column
                column
            }
            .foregroundStyle(.secondary)
        }

        private var column: some View {
            VStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3, height: 3) }
            }
        }
    }

    /// The ✕ or the ✓: the button of the crop of the editor, with the words of this bar.
    private struct EndButton: NSViewRepresentable {
        let role: EditorCropButton.Role
        /// The keys of the name, which VoiceOver says, and of the tooltip.
        let name: String
        let help: String
        let action: () -> Void

        @Environment(\.locale) private var locale

        func makeNSView(context: Context) -> EditorCropButton {
            let button = EditorCropButton(role: role, locale: locale, onClick: action)
            describe(button)
            return button
        }

        func updateNSView(_ button: EditorCropButton, context: Context) {
            describe(button)
        }

        private func describe(_ button: EditorCropButton) {
            let bundle = Bundle.snapflare(matching: locale)
            button.toolTip = String(
                localized: String.LocalizationValue(help), bundle: bundle, locale: locale)
            button.setAccessibilityLabel(
                String(localized: String.LocalizationValue(name), bundle: bundle, locale: locale))
        }
    }
}

// MARK: Previews

/// What the bar is shown on: a dimmed picture with the selection cut out of the dark, which is
/// where the bar is in use.
private struct Backdrop<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                colors: [Color(white: 0.55), Color(white: 0.35)], startPoint: .topLeading,
                endPoint: .bottomTrailing)
            content
                .padding(16)
        }
        .frame(width: 560, height: 120)
    }
}

@MainActor
private func bar(_ state: EditorState = PreviewEditor.state()) -> some View {
    Backdrop { QuickEditBar(state: state, onCancel: {}, onConfirm: {}) }
}

#Preview("Quick edit bar: arrow, nothing to undo") {
    bar()
}

#Preview("Quick edit bar: rectangle, things to undo") {
    bar(PreviewEditor.state(strokes: PreviewEditor.sample, tool: .rectangle))
}

#Preview("Quick edit bar: select, one step to redo") {
    bar(PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1, tool: .select))
}

#Preview("Quick edit bar: spotlight, the one tool of a user") {
    bar(PreviewEditor.state(tool: .spotlight))
}

#Preview("Quick edit bar: dark") {
    bar(PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1))
        .preferredColorScheme(.dark)
}

#Preview("Quick edit bar: text, Simplified Chinese") {
    bar(PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Quick edit bar: mosaic, Simplified Chinese, dark") {
    bar(PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
