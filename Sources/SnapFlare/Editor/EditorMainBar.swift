import SwiftUI

/// The main bar of the editor window (F-005): the tools, undo and redo, the zoom, and the two
/// ways to finish.
///
/// Its height is fixed, so nothing the user does, a new tool or another percentage, moves the
/// canvas under it. While a copy or a save is going on none of the buttons works.
struct EditorMainBar: View {
    @ObservedObject var state: EditorState
    let onSave: () -> Void
    let onCopy: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 4) {
            ForEach(EditorTool.allCases, id: \.self) { tool in
                // The text tool is the letter T: `textformat` draws as「格式」in Chinese.
                if tool == .text {
                    BarButton(
                        glyph: "T", title: "editor.tool.\(tool.rawValue)",
                        isSelected: state.tool == tool
                    ) {
                        state.selectTool(tool)
                    }
                } else {
                    BarButton(
                        symbol: tool.symbol, title: "editor.tool.\(tool.rawValue)",
                        isSelected: state.tool == tool
                    ) {
                        state.selectTool(tool)
                    }
                }
            }
            Divider().frame(height: 18).padding(.horizontal, 6)
            BarButton(
                symbol: "arrow.uturn.backward", title: "editor.action.undo",
                help: "editor.action.undo.help", isEnabled: state.canUndo
            ) {
                state.undo()
            }
            BarButton(
                symbol: "arrow.uturn.forward", title: "editor.action.redo",
                help: "editor.action.redo.help", isEnabled: state.canRedo
            ) {
                state.redo()
            }
            Spacer(minLength: 8)
            zoom
            Spacer(minLength: 8)
            Button(action: onSave) {
                Text("editor.action.save", bundle: .snapflare)
            }
            .help(Text("editor.action.save.help", bundle: .snapflare))
            Button(action: onCopy) {
                Text("editor.action.copy", bundle: .snapflare)
            }
            .buttonStyle(.borderedProminent)
            .help(Text("editor.action.copy.help", bundle: .snapflare))
        }
        .padding(.horizontal, 12)
        .frame(height: EditorGeometry.mainBarHeight)
        .disabled(state.isBusy)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Smaller, the percentage, bigger. A click on the percentage switches between fit and 100%.
    private var zoom: some View {
        HStack(spacing: 0) {
            BarButton(symbol: "minus", title: "editor.zoom.out") { state.zoomOut() }
            Button {
                state.toggleFit()
            } label: {
                Text(EditorText.zoomPercent(for: state.zoom.scale, locale: locale))
                    .monospacedDigit()
                    // Wide enough for 1600%, so that the buttons around it never move.
                    .frame(minWidth: 48, minHeight: 24)
            }
            .buttonStyle(BarButtonStyle(isSelected: false))
            .help(Text("editor.zoom.toggle.help", bundle: .snapflare))
            BarButton(symbol: "plus", title: "editor.zoom.in") { state.zoomIn() }
        }
    }
}

extension EditorTool {
    /// The picture of the tool on its button.
    fileprivate var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .pen: "pencil.tip"
        case .text: "T"
        case .mosaic: "squareshape.split.3x3"
        }
    }
}

#Preview("Main bar: arrow, nothing to undo") {
    EditorMainBar(state: PreviewEditor.state(), onSave: {}, onCopy: {})
        .frame(width: 600)
}

#Preview("Main bar: rectangle, three things to undo") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .rectangle),
        onSave: {}, onCopy: {}
    )
    .frame(width: 600)
}

#Preview("Main bar: pen") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
}

#Preview("Main bar: text") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
}

#Preview("Main bar: mosaic") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
}

#Preview("Main bar: select, one step to redo") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1, tool: .select),
        onSave: {}, onCopy: {}
    )
    .frame(width: 600)
}

#Preview("Main bar: 1600% and 5%") {
    let large = PreviewEditor.state()
    large.userZoomed(to: 16)
    let small = PreviewEditor.state()
    small.userZoomed(to: 0.05)
    return VStack(spacing: 0) {
        EditorMainBar(state: large, onSave: {}, onCopy: {})
        EditorMainBar(state: small, onSave: {}, onCopy: {})
    }
    .frame(width: 600)
}

#Preview("Main bar: a copy or save is going on") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    state.beginExport()
    return EditorMainBar(state: state, onSave: {}, onCopy: {})
        .frame(width: 600)
}

#Preview("Main bar: wide window") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample), onSave: {}, onCopy: {}
    )
    .frame(width: 1100)
}

#Preview("Main bar: dark") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Main bar: pen, dark") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Main bar: mosaic, Simplified Chinese") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: text, Simplified Chinese, dark") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
    .preferredColorScheme(.dark)
}

#Preview("Main bar: Simplified Chinese") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1, tool: .rectangle),
        onSave: {}, onCopy: {}
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: Simplified Chinese, dark") {
    EditorMainBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, tool: .select), onSave: {},
        onCopy: {}
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
    .preferredColorScheme(.dark)
}
