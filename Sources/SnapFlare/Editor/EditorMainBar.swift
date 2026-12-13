import SwiftUI

/// The bar of the editor window (F-005, M10.4): the one bar there is, with the traffic lights of
/// the window at its left end. After them the zoom, the tools, undo and redo, the automatic
/// mosaic, and at the right end the two ways to finish.
///
/// The system draws the traffic lights in the middle of the bar, and the window has no title bar
/// besides it, so the bar leaves them room: `EditorChrome.leadingInset`. Its height is fixed, so
/// nothing the user does, a new tool or another percentage, moves the canvas under it. While a
/// copy or a save is going on none of the buttons works.
///
/// The bar has no background of its own: it is the window's. What is not a button is where the
/// window is taken hold of (`EditorBarDragView`, behind this view).
///
/// The button of the automatic mosaic (F-103) is a picture, as the other buttons are: the room on
/// the bar is for the buttons, and the name of the button is in its tooltip. While it detects,
/// that button, Save and Copy are dimmed: what the user can do meanwhile is on the picture, in
/// the capsule, which has the Stop.
///
/// The layer of the attributes (M10.4) points at the button of the tool that is on, so the bar
/// tells where each of them is (`onToolFrames`).
struct EditorMainBar: View {
    @ObservedObject var state: EditorState
    @ObservedObject var auto: AutoMosaic
    let chrome: EditorChrome
    let onSave: () -> Void
    let onCopy: () -> Void
    /// Told where the buttons of the tools are, in the coordinates of this view with the origin at
    /// its top left, when the bar is laid out and whenever they move.
    let onToolFrames: ([EditorTool: CGRect]) -> Void

    @Environment(\.locale) private var locale

    /// The name of the coordinate space that the frames of the buttons are in.
    fileprivate static let space = "editor.bar"

    /// What the button of a tool says when it is hovered, if that is more than its name: the
    /// select tool has no layer to explain it while nothing is selected, so its button does.
    static func help(for tool: EditorTool) -> String? {
        tool == .select ? "editor.tool.select.help" : nil
    }

    init(
        state: EditorState, auto: AutoMosaic, chrome: EditorChrome = .standard,
        onSave: @escaping () -> Void, onCopy: @escaping () -> Void,
        onToolFrames: @escaping ([EditorTool: CGRect]) -> Void = { _ in }
    ) {
        self.state = state
        self.auto = auto
        self.chrome = chrome
        self.onSave = onSave
        self.onCopy = onCopy
        self.onToolFrames = onToolFrames
    }

    var body: some View {
        row
            .frame(height: chrome.barHeight)
            .disabled(state.isBusy)
            .overlay(alignment: .bottom) { Divider() }
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(ToolFramesKey.self, perform: onToolFrames)
    }

    private var row: some View {
        HStack(spacing: 4) {
            zoom
            Divider().frame(height: 18).padding(.horizontal, 6)
            ForEach(EditorTool.allCases, id: \.self) { tool in
                BarButton(
                    icon: .tool(tool), title: "editor.tool.\(tool.rawValue)",
                    help: Self.help(for: tool),
                    isSelected: state.tool == tool
                ) {
                    state.pressTool(tool)
                }
                .background(ToolFrameReporter(tool: tool))
            }
            Divider().frame(height: 18).padding(.horizontal, 6)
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
            Divider().frame(height: 18).padding(.horizontal, 6)
            AutoMosaicButton(state: auto.buttonState, action: { auto.buttonTapped() })
            Spacer(minLength: 8)
            Button(action: onSave) {
                Text("editor.action.save", bundle: .snapflare)
            }
            .disabled(auto.isDetecting)
            .help(Text("editor.action.save.help", bundle: .snapflare))
            Button(action: onCopy) {
                Text("editor.action.copy", bundle: .snapflare)
            }
            .buttonStyle(.borderedProminent)
            .disabled(auto.isDetecting)
            .help(Text("editor.action.copy.help", bundle: .snapflare))
        }
        .padding(.leading, chrome.leadingInset)
        .padding(.trailing, 12)
    }

    /// Smaller, the percentage, bigger. A click on the percentage switches between fit and 100%.
    private var zoom: some View {
        HStack(spacing: 0) {
            BarButton(icon: .zoomOut, title: "editor.zoom.out") { state.zoomOut() }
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
            BarButton(icon: .zoomIn, title: "editor.zoom.in") { state.zoomIn() }
        }
    }
}

/// Where the buttons of the tools are, by tool, in the coordinate space of the bar.
private struct ToolFramesKey: PreferenceKey {
    static let defaultValue: [EditorTool: CGRect] = [:]

    static func reduce(value: inout [EditorTool: CGRect], nextValue: () -> [EditorTool: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Reports where the view it is the background of is, in the coordinate space of the bar.
private struct ToolFrameReporter: View {
    let tool: EditorTool

    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: ToolFramesKey.self,
                value: [tool: proxy.frame(in: .named(EditorMainBar.space))])
        }
    }
}

// MARK: Previews

/// The width of the narrowest window: the previews at this width show the bar as tight as it gets.
private let narrowest = EditorGeometry.minimumContentSize.width

#Preview("Main bar: arrow, nothing to undo") {
    let state = PreviewEditor.state()
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: rectangle, three things to undo") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .rectangle)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: pen") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: text") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: mosaic") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: select, one step to redo") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1, tool: .select)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
}

#Preview("Main bar: 1600% and 5%") {
    let large = PreviewEditor.state()
    large.userZoomed(to: 16)
    let small = PreviewEditor.state()
    small.userZoomed(to: 0.05)
    return VStack(spacing: 0) {
        EditorMainBar(state: large, auto: PreviewEditor.auto(for: large), onSave: {}, onCopy: {})
            .inWindowBar()
        EditorMainBar(state: small, auto: PreviewEditor.auto(for: small), onSave: {}, onCopy: {})
            .inWindowBar()
    }
    .frame(width: narrowest)
}

#Preview("Main bar: a copy or save is going on") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    state.beginExport()
    return EditorMainBar(
        state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {}
    )
    .inWindowBar()
    .frame(width: narrowest)
}

#Preview("Main bar: wide window") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: 1100)
}

#Preview("Main bar: dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, undone: 1)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: pen, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .pen)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: mosaic, Simplified Chinese") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .mosaic)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: text, Simplified Chinese, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .text)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

#Preview("Main bar: Simplified Chinese") {
    let state = PreviewEditor.state(
        strokes: PreviewEditor.sample, undone: 1, tool: .rectangle)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
        .frame(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: Simplified Chinese, dark") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: .select)
    EditorMainBar(state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
        .inWindowBar()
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
                state: idle, auto: PreviewEditor.auto(for: idle), onSave: {}, onCopy: {}
            )
            .inWindowBar()
            EditorMainBar(
                state: detecting, auto: PreviewEditor.auto(for: detecting, detecting: true),
                onSave: {}, onCopy: {}
            )
            .inWindowBar()
            EditorMainBar(
                state: regions, auto: PreviewEditor.auto(for: regions), onSave: {}, onCopy: {}
            )
            .inWindowBar()
        }
        .frame(width: width)
    }
}

#Preview("Main bar: the automatic mosaic, idle, detecting and with regions") {
    AutoMosaicBars(width: narrowest)
}

#Preview("Main bar: the automatic mosaic, idle, detecting and with regions, dark") {
    AutoMosaicBars(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: the automatic mosaic, Simplified Chinese") {
    AutoMosaicBars(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: the automatic mosaic, Simplified Chinese, dark") {
    AutoMosaicBars(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
