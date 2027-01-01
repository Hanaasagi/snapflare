import SwiftUI

/// The bar of the editor window (F-005, M10.4): the one bar there is, with the traffic lights of
/// the window at its left end. After them the zoom, the tools with the automatic mosaic and the
/// button of the QR codes among them, right of the mosaic tool (M11.7), undo and redo, and at the
/// right end the two ways to finish.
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
/// the capsule, which has the Stop. The button of the QR codes (F-019, M11.3) is right of the
/// mosaic tool, with no divider between them, as the codes are marked on the picture as a mosaic
/// is, and is dimmed while the picture has none in what is kept of it.
///
/// The layer of the attributes (M10.4) points at the button of the tool that is on, so the bar
/// tells where each of them is (`onToolFrames`).
struct EditorMainBar: View {
    @ObservedObject var state: EditorState
    @ObservedObject var auto: AutoMosaic
    /// The QR codes of the picture, whose button is on the bar.
    @ObservedObject var qr: QRCodeScan
    let chrome: EditorChrome
    let onSave: () -> Void
    let onCopy: () -> Void
    /// Told where the buttons of the tools are, in the coordinates of this view with the origin at
    /// its top left, when the bar is laid out and whenever they move.
    let onToolFrames: ([EditorTool: CGRect]) -> Void
    /// Told where the smart mosaic button is, in the same space.
    let onSmartFrame: (CGRect) -> Void

    @Environment(\.locale) private var locale

    /// The name of the coordinate space that the frames of the buttons are in.
    static let space = "editor.bar"

    init(
        state: EditorState, auto: AutoMosaic, qr: QRCodeScan = QRCodeScan(),
        chrome: EditorChrome = .standard,
        onSave: @escaping () -> Void, onCopy: @escaping () -> Void,
        onToolFrames: @escaping ([EditorTool: CGRect]) -> Void = { _ in },
        onSmartFrame: @escaping (CGRect) -> Void = { _ in }
    ) {
        self.state = state
        self.auto = auto
        self.qr = qr
        self.chrome = chrome
        self.onSave = onSave
        self.onCopy = onCopy
        self.onToolFrames = onToolFrames
        self.onSmartFrame = onSmartFrame
    }

    var body: some View {
        row
            .frame(height: chrome.barHeight)
            .disabled(state.isBusy)
            .overlay(alignment: .bottom) { Divider() }
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(ToolFramesKey.self, perform: onToolFrames)
            .onPreferenceChange(SmartButtonFrameKey.self) { frame in
                if let frame { onSmartFrame(frame) }
            }
    }

    private var row: some View {
        HStack(spacing: 4) {
            zoom
            Divider().frame(height: 18).padding(.horizontal, 6)
            ForEach(EditorTool.allCases, id: \.self) { tool in
                BarButton(
                    icon: .tool(tool), title: "editor.tool.\(tool.rawValue)",
                    isSelected: state.tool == tool
                ) {
                    state.pressTool(tool)
                }
                .background(ToolFrameReporter(tool: tool))
                if tool == .mosaic {
                    AutoMosaicButton(state: auto.buttonState, action: { auto.buttonTapped() })
                        .background(SmartButtonFrameReporter(space: Self.space))
                    QRCodeButton(state: qr.buttonState, action: { qr.toggle() })
                }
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
            Spacer(minLength: 8)
            Button(action: onSave) {
                Text("editor.action.save", bundle: .snapflare)
            }
            .disabled(auto.blocksOutput)
            .hoverTip(RecentsText.string("editor.action.save.help", locale: locale))
            Button(action: onCopy) {
                Text("editor.action.copy", bundle: .snapflare)
            }
            .buttonStyle(.borderedProminent)
            .disabled(auto.blocksOutput)
            .hoverTip(RecentsText.string("editor.action.copy.help", locale: locale))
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
            .hoverTip(RecentsText.string("editor.zoom.toggle.help", locale: locale))
            BarButton(icon: .zoomIn, title: "editor.zoom.in") { state.zoomIn() }
        }
    }
}

/// Where the buttons of the tools are, by tool, in the coordinate space of the bar. The bar of
/// the editing of a selection (F-014) reports its buttons the same way.
/// Where the smart mosaic button is, in the coordinate space of the bar.
struct SmartButtonFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

/// Reports the smart mosaic button's frame.
struct SmartButtonFrameReporter: View {
    var space = EditorMainBar.space
    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: SmartButtonFrameKey.self, value: proxy.frame(in: .named(space)))
        }
    }
}

struct ToolFramesKey: PreferenceKey {
    static let defaultValue: [EditorTool: CGRect] = [:]

    static func reduce(value: inout [EditorTool: CGRect], nextValue: () -> [EditorTool: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Reports where the view it is the background of is, in the coordinate space `space` of the
/// bar: the one of the editor's bar, unless it is told another.
struct ToolFrameReporter: View {
    let tool: EditorTool
    var space = EditorMainBar.space

    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: ToolFramesKey.self, value: [tool: proxy.frame(in: .named(space))])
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

// MARK: Previews of the button of the QR codes

/// The bar in the four states of the button of the QR codes, one under the other: still
/// searching, no code, codes that can be shown, and codes that are shown.
private struct QRCodeBars: View {
    let width: CGFloat

    var body: some View {
        let state = PreviewEditor.state(strokes: PreviewEditor.sample)
        let scans = [
            PreviewEditor.qr(searching: true),
            PreviewEditor.qr(),
            PreviewEditor.qr(PreviewEditor.sampleQRCodes),
            PreviewEditor.qr(PreviewEditor.sampleQRCodes, isOn: true),
        ]
        VStack(spacing: 0) {
            ForEach(scans.indices, id: \.self) { index in
                EditorMainBar(
                    state: state, auto: PreviewEditor.auto(for: state), qr: scans[index],
                    onSave: {}, onCopy: {}
                )
                .inWindowBar()
            }
        }
        .frame(width: width)
    }
}

#Preview("Main bar: the QR codes, searching, none, found and shown") {
    QRCodeBars(width: narrowest)
}

#Preview("Main bar: the QR codes, dark") {
    QRCodeBars(width: narrowest)
        .preferredColorScheme(.dark)
}

#Preview("Main bar: the QR codes, Simplified Chinese") {
    QRCodeBars(width: narrowest)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
