import SwiftUI

/// The main bar of the editor window (F-005): the tools, undo and redo, the automatic mosaic,
/// the zoom, and the two ways to finish.
///
/// Its height is fixed, so nothing the user does, a new tool or another percentage, moves the
/// canvas under it. While a copy or a save is going on none of the buttons works.
///
/// The button of the automatic mosaic (F-103) has its words when the window has room for the
/// bar with them, and only its picture when it has not. The room is what decides; a preview or a
/// test can say it with `autoMosaicWords`.
struct EditorMainBar: View {
    @ObservedObject var state: EditorState
    @ObservedObject var auto: AutoMosaic
    /// Whether the button of the automatic mosaic has its words: nil lets the room decide, which
    /// is what the editor does.
    var autoMosaicWords: Bool?
    let onSave: () -> Void
    let onCopy: () -> Void

    @Environment(\.locale) private var locale

    init(
        state: EditorState, auto: AutoMosaic, autoMosaicWords: Bool? = nil,
        onSave: @escaping () -> Void, onCopy: @escaping () -> Void
    ) {
        self.state = state
        self.auto = auto
        self.autoMosaicWords = autoMosaicWords
        self.onSave = onSave
        self.onCopy = onCopy
    }

    var body: some View {
        bar
            .frame(height: EditorGeometry.mainBarHeight)
            .disabled(state.isBusy)
            .background(.bar)
            .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var bar: some View {
        if let autoMosaicWords {
            row(words: autoMosaicWords)
        } else {
            // The first row that fits the width is the one that is shown: the words go before
            // anything else is squeezed.
            ViewThatFits(in: .horizontal) {
                row(words: true)
                row(words: false)
            }
        }
    }

    private func row(words: Bool) -> some View {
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
            Divider().frame(height: 18).padding(.horizontal, 6)
            AutoMosaicButton(
                state: auto.buttonState, showsWords: words, action: { auto.buttonTapped() })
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

// MARK: Previews

/// The width of the narrowest window, where the button of the automatic mosaic has no words. In
/// English the bar is a little wider than that, and "Save" and "Copy" are cut short: the known
/// problem `toolbar-width`, which the previews at this width show.
private let narrowest = EditorGeometry.minimumContentSize.width

/// The width at which the button has its words, with some to spare.
private let wide: CGFloat = 900

#Preview("Main bar: arrow, nothing to undo") {
    let state = PreviewEditor.state()
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: rectangle, three things to undo") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .rectangle)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: pen") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: text") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: mosaic") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: select, one step to redo") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1, tool: .select)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
}

#Preview("Main bar: 1600% and 5%") {
    let large = PreviewEditor.state()
    large.userZoomed(to: 16)
    let small = PreviewEditor.state()
    small.userZoomed(to: 0.05)
    return VStack(spacing: 0) {
        EditorMainBar(state: large, auto: PreviewEditor.auto(for: large), onSave: {}, onCopy: {})
        EditorMainBar(state: small, auto: PreviewEditor.auto(for: small), onSave: {}, onCopy: {})
    }
    .frame(width: narrowest)
}

#Preview("Main bar: a copy or save is going on") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    state.beginExport()
    return EditorMainBar(
        state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {}
    )
    .frame(width: narrowest)
}

#Preview("Main bar: wide window") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: 1100)
}

#Preview("Main bar: dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: pen, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: mosaic, Simplified Chinese") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: text, Simplified Chinese, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

#Preview("Main bar: Simplified Chinese") {
    let state = PreviewEditor.state(
        strokes: PreviewEditor.sample, undone: 1, tool: .rectangle)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: Simplified Chinese, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .select)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

// MARK: Previews of the button of the automatic mosaic

/// The bar in the three states of the button, one under the other: nothing yet, detecting, and
/// five regions on the picture.
private struct AutoMosaicBars: View {
    let width: CGFloat

    var body: some View {
        let idle = PreviewEditor.state(strokes: PreviewEditor.sample)
        let detecting = PreviewEditor.state(strokes: PreviewEditor.sample)
        let regions = PreviewEditor.state(
            strokes: PreviewEditor.sample, autoRegions: PreviewEditor.sampleRegions)
        VStack(spacing: 0) {
            EditorMainBar(
                state: idle, auto: PreviewEditor.auto(for: idle), onSave: {}, onCopy: {})
            EditorMainBar(
                state: detecting, auto: PreviewEditor.auto(for: detecting, detecting: true),
                onSave: {}, onCopy: {})
            EditorMainBar(
                state: regions, auto: PreviewEditor.auto(for: regions), onSave: {}, onCopy: {})
        }
        .frame(width: width)
    }
}

#Preview("Main bar: the automatic mosaic, narrowest window") {
    AutoMosaicBars(width: narrowest)
}

#Preview("Main bar: the automatic mosaic, with its words") {
    AutoMosaicBars(width: wide)
}

#Preview("Main bar: the automatic mosaic, narrowest window, dark") {
    AutoMosaicBars(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: the automatic mosaic, with its words, dark") {
    AutoMosaicBars(width: wide)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: the automatic mosaic, narrowest window, Simplified Chinese") {
    AutoMosaicBars(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: the automatic mosaic, with its words, Simplified Chinese, dark") {
    AutoMosaicBars(width: wide)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
