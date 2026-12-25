import SwiftUI

/// The three round buttons that the system draws at the left end of the bar (M10.4). A preview has
/// no window, so the ones that the bar leaves room for are made up: they are not buttons, and they
/// are where the system puts them in the bar of a window of the editor.
struct PreviewTrafficLights: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34))
            Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.18))
            Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25))
        }
        .frame(width: 14 * 3 + 6 * 2, height: 14)
        .padding(.leading, 19)
        .frame(height: EditorChrome.standard.barHeight)
    }
}

/// A view put where the bar is in the window: on the background of the window, which is what the
/// bar has no background of its own for, and with the traffic lights at its left end.
struct PreviewWindowBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(alignment: .topLeading) {
                Color(nsColor: .windowBackgroundColor)
            }
            .overlay(alignment: .topLeading) { PreviewTrafficLights() }
    }
}

extension View {
    /// This view where the bar is in the window, for a preview of the bar (`PreviewWindowBar`).
    func inWindowBar() -> some View {
        PreviewWindowBar { self }
    }
}

/// The canvas as the editor shows it, in its scroll view.
private struct ShellCanvas: NSViewRepresentable {
    let state: EditorState
    let shot: Shot

    func makeNSView(context: Context) -> EditorScrollView {
        EditorScrollView(canvas: EditorCanvasView(shot: shot, state: state), state: state)
    }

    func updateNSView(_ view: EditorScrollView, context: Context) {}
}

/// The window of the editor with its layer of the attributes (M10.4), as the user sees them
/// together: the bar with the traffic lights, the canvas under it, and the layer on the desktop
/// above the bar, with its caret on the button of the tool that is on; or, when the window is at
/// the top of the screen, under the button, on the canvas.
///
/// In the app the layer is a window of its own, and `AttributeLayerGeometry` says where it goes;
/// here the card is drawn on top of the window, at the place that the same arithmetic gives. The
/// traffic lights, the menu bar and the desktop are made up; the desktop is the made-up wallpaper.
struct EditorShellPreview: View {
    @ObservedObject var state: EditorState
    let auto: AutoMosaic
    /// The content of the window: the bar and the canvas, with no title bar above them.
    var contentSize = CGSize(width: 900, height: 470)
    /// Whether the window is right under the menu bar, with no room above it for the layer.
    var atTheTop = false

    @State private var toolFrames: [EditorTool: CGRect] = [:]
    @State private var smartFrame: CGRect?
    @State private var desktop = PreviewEditor.wallpaper(width: 800, height: 520)

    /// What the canvas is given, as the viewport of the state that the previews make.
    static func canvasSize(of contentSize: CGSize) -> CGSize {
        CGSize(
            width: contentSize.width,
            height: contentSize.height - EditorChrome.standard.barHeight)
    }

    private static let menuBar: CGFloat = 24
    private static let side: CGFloat = 40
    private static let underneath: CGFloat = 40
    private static let windowRadius: CGFloat = 16

    /// The room between the menu bar and the window.
    private var roomAbove: CGFloat { atTheTop ? 0 : 64 }

    private var screen: CGSize {
        CGSize(
            width: contentSize.width + 2 * Self.side,
            height: Self.menuBar + roomAbove + contentSize.height + Self.underneath)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: desktop, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: screen.width, height: screen.height)
                .clipped()
            Color.black.opacity(0.3).frame(width: screen.width, height: Self.menuBar)
            window
                .offset(x: Self.side, y: Self.menuBar + roomAbove)
            if let placement {
                Group {
                    if case .smartMosaic = state.attributes {
                        SmartMosaicCard(
                            auto: auto, state: state, edge: placement.edge,
                            caretX: placement.caretX)
                    } else {
                        AttributeLayerCard(
                            state: state, edge: placement.edge, caretX: placement.caretX)
                    }
                }
                .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                .offset(x: placement.frame.minX, y: screen.height - placement.frame.maxY)
            }
        }
        .frame(width: screen.width, height: screen.height, alignment: .topLeading)
    }

    private var window: some View {
        VStack(spacing: 0) {
            PreviewWindowBar {
                EditorMainBar(
                    state: state, auto: auto, onSave: {}, onCopy: {},
                    onToolFrames: { toolFrames = $0 },
                    onSmartFrame: { smartFrame = $0 })
            }
            ShellCanvas(
                state: state,
                shot: Shot(image: PreviewPage.shot().image, scale: 1)
            )
        }
        .frame(width: contentSize.width, height: contentSize.height)
        .clipShape(RoundedRectangle(cornerRadius: Self.windowRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Self.windowRadius)
                .stroke(Color.primary.opacity(0.15), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    /// Where the layer goes: the arithmetic of the app on a screen of this preview, in the
    /// coordinates of a screen, y up.
    private var placement: AttributeLayerGeometry.Placement? {
        guard state.isAttributeLayerShown else { return nil }
        let button: CGRect?
        if case .smartMosaic = state.attributes {
            button = smartFrame
        } else {
            button = toolFrames[state.tool]
        }
        guard let button else { return nil }
        let window = CGRect(
            x: Self.side, y: Self.underneath, width: contentSize.width,
            height: contentSize.height)
        let visible = CGRect(
            x: 0, y: 0, width: screen.width, height: screen.height - Self.menuBar)
        let anchor = CGRect(
            x: window.minX + button.minX, y: window.maxY - button.maxY, width: button.width,
            height: button.height)
        let card: AnyView =
            if case .smartMosaic = state.attributes {
                AnyView(SmartMosaicCard(auto: auto, state: state))
            } else {
                AnyView(AttributeLayerCard(state: state))
            }
        let fitting = NSHostingView(rootView: card).fittingSize
        let size = CGSize(width: fitting.width.rounded(.up), height: fitting.height.rounded(.up))
        return AttributeLayerGeometry.place(
            anchor: anchor, window: window, visible: visible, size: size)
    }
}

// MARK: Previews

/// The state of a window of the editor of `contentSize`, with the sample drawn and `tool` on.
@MainActor
private func shellState(
    tool: EditorTool, contentSize: CGSize = CGSize(width: 900, height: 470),
    strokes: [PreviewEditor.Stroke] = PreviewEditor.sample, select: CGPoint? = nil,
    dragging: PreviewEditor.Stroke? = nil
) -> EditorState {
    PreviewEditor.state(
        viewport: EditorShellPreview.canvasSize(of: contentSize), strokes: strokes, tool: tool,
        select: select, dragging: dragging)
}

@MainActor
private func shell(
    _ state: EditorState, contentSize: CGSize = CGSize(width: 900, height: 470),
    atTheTop: Bool = false
) -> some View {
    EditorShellPreview(
        state: state, auto: PreviewEditor.auto(for: state), contentSize: contentSize,
        atTheTop: atTheTop)
}

private let zhHans = Locale(identifier: "zh-Hans")

#Preview("Shell: arrow") {
    shell(shellState(tool: .arrow))
}

#Preview("Shell: line") {
    shell(shellState(tool: .line))
}

#Preview("Shell: rectangle") {
    shell(shellState(tool: .rectangle))
}

#Preview("Shell: ellipse") {
    shell(shellState(tool: .ellipse))
}

#Preview("Shell: pen") {
    shell(shellState(tool: .pen))
}

#Preview("Shell: spotlight") {
    shell(shellState(tool: .spotlight))
}

#Preview("Shell: text being typed") {
    shell(
        shellState(
            tool: .text,
            dragging: PreviewEditor.words("Look here", at: CGPoint(x: 300, y: 330))))
}

#Preview("Shell: mosaic") {
    shell(shellState(tool: .mosaic))
}

#Preview("Shell: crop, no layer") {
    shell(shellState(tool: .crop))
}

#Preview("Shell: select, nothing selected, so no layer") {
    shell(shellState(tool: .select))
}

#Preview("Shell: select, a rectangle selected") {
    shell(shellState(tool: .select, select: CGPoint(x: 400, y: 145)))
}

#Preview("Shell: the layer folded by a second click on the tool") {
    let state = shellState(tool: .rectangle)
    state.pressTool(.rectangle)
    return shell(state)
}

// MARK: At the top of the screen

#Preview("Shell: at the top of the screen, the layer under the arrow") {
    shell(shellState(tool: .arrow), atTheTop: true)
}

#Preview("Shell: at the top of the screen, text") {
    shell(
        shellState(
            tool: .text,
            dragging: PreviewEditor.words("Look here", at: CGPoint(x: 300, y: 330))),
        atTheTop: true)
}

#Preview("Shell: at the top of the screen, crop, no layer") {
    shell(shellState(tool: .crop), atTheTop: true)
}

// MARK: The narrowest window

private let narrowShell = CGSize(
    width: EditorGeometry.minimumContentSize.width,
    height: EditorGeometry.minimumContentSize.height + 80)

#Preview("Shell: the narrowest window, rectangle, the widest layer") {
    shell(shellState(tool: .rectangle, contentSize: narrowShell), contentSize: narrowShell)
}

#Preview("Shell: the narrowest window, select, a rectangle selected") {
    shell(
        shellState(tool: .select, contentSize: narrowShell, select: CGPoint(x: 400, y: 145)),
        contentSize: narrowShell)
}

#Preview("Shell: the narrowest window, at the top of the screen") {
    shell(
        shellState(tool: .rectangle, contentSize: narrowShell), contentSize: narrowShell,
        atTheTop: true)
}

// MARK: Dark

#Preview("Shell: dark, arrow") {
    shell(shellState(tool: .arrow))
        .preferredColorScheme(.dark)
}

#Preview("Shell: dark, text being typed") {
    shell(
        shellState(
            tool: .text,
            dragging: PreviewEditor.words("Look here", at: CGPoint(x: 300, y: 330)))
    )
    .preferredColorScheme(.dark)
}

#Preview("Shell: dark, mosaic") {
    shell(shellState(tool: .mosaic))
        .preferredColorScheme(.dark)
}

#Preview("Shell: dark, at the top of the screen, rectangle") {
    shell(shellState(tool: .rectangle), atTheTop: true)
        .preferredColorScheme(.dark)
}

// MARK: Simplified Chinese

#Preview("Shell: Simplified Chinese, rectangle") {
    shell(shellState(tool: .rectangle))
        .environment(\.locale, zhHans)
}

#Preview("Shell: Simplified Chinese, mosaic") {
    shell(shellState(tool: .mosaic))
        .environment(\.locale, zhHans)
}

#Preview("Shell: Simplified Chinese, crop, no layer") {
    shell(shellState(tool: .crop))
        .environment(\.locale, zhHans)
}

#Preview("Shell: Simplified Chinese, dark, text at the top of the screen") {
    shell(
        shellState(
            tool: .text,
            dragging: PreviewEditor.words("Look here", at: CGPoint(x: 300, y: 330))),
        atTheTop: true
    )
    .environment(\.locale, zhHans)
    .preferredColorScheme(.dark)
}

#Preview("Shell: Simplified Chinese, the narrowest window, rectangle") {
    shell(shellState(tool: .rectangle, contentSize: narrowShell), contentSize: narrowShell)
        .environment(\.locale, zhHans)
}

#Preview("Shell: the smart mosaic card open, custom (M11.7 supplement)") {
    let state = PreviewEditor.state(tool: .mosaic)
    state.setSmartCardOpen(true)
    state.selectSmartPreset(.custom, customFallback: [])
    return EditorShellPreview(state: state, auto: PreviewEditor.auto(for: state))
}
