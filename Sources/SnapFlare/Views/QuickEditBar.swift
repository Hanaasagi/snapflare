import AppKit
import SwiftUI

/// The bar of the editing of a selection in place (M10.5, F-014, ADR-042): a handle to carry it
/// by, the tools of the editor with the button of the QR codes (M11.3) right of the mosaic tool,
/// undo and redo, and the ways to end: the pin keeps the selection on the screen where it is, as a
/// pin (M11.4, F-020), ✕ gives the screenshot up and ✓ keeps it, copies it and saves it, as the
/// screenshot of every other flow is.
///
/// It is the editor's bar in little: the same buttons and the same pictures, and a click on the
/// tool that is on folds and unfolds the card of its attributes, which is a view of its own over
/// the picture (`QuickEditLayerView`). The pin, the ✕ and the ✓ are buttons like the tools, of
/// the same size with the same picture and room above and below; only the ✓ has its picture in
/// the accent color, and none has a fill or a frame. The pin is next to the ✕, with no divider
/// between them: the three are how the editing ends. The editor's bars have no pin: it is for a
/// selection that is still on the screen. There is no crop among the tools, since the selection
/// is what is cut, and no zoom: the picture is the screen, at 100%.
///
/// The handle at the left end is a picture only. What takes hold of the bar is a view that lies
/// over it (`QuickEditGripView`), which is told where the handle is: `gripFrame`.
struct QuickEditBar: View {
    @ObservedObject var state: EditorState
    /// The QR codes of the picture, whose button is on the bar.
    @ObservedObject var qr: QRCodeScan
    /// The automatic mosaic of the selection, whose button is right of the mosaic tool (M11.7).
    @ObservedObject var auto: AutoMosaic
    /// The pin: the selection stays on the screen where it is.
    let onPin: () -> Void
    let onCancel: () -> Void
    let onConfirm: () -> Void
    /// Told where the buttons of the tools are, in the coordinates of this view with the origin at
    /// its top left, when the bar is laid out and whenever they move.
    let onToolFrames: ([EditorTool: CGRect]) -> Void
    let onSmartFrame: (CGRect) -> Void

    @Environment(\.colorScheme) private var colorScheme

    /// The name of the coordinate space that the frames of the buttons are in.
    static let space = "quickEdit.bar"
    /// How high the bar is, in points.
    static let height: CGFloat = QuickEditGeometry.barHeight
    private static let padding: CGFloat = 8
    private static let cornerRadius: CGFloat = 10
    /// The width of the handle.
    private static let gripWidth: CGFloat = 18

    /// Where the handle is, in the coordinates of the bar with the origin at its top left.
    static let gripFrame = CGRect(x: padding, y: 0, width: gripWidth, height: height)

    init(
        state: EditorState, qr: QRCodeScan = QRCodeScan(), auto: AutoMosaic,
        onPin: @escaping () -> Void,
        onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void,
        onToolFrames: @escaping ([EditorTool: CGRect]) -> Void = { _ in },
        onSmartFrame: @escaping (CGRect) -> Void = { _ in }
    ) {
        self.state = state
        self.qr = qr
        self.auto = auto
        self.onPin = onPin
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        self.onToolFrames = onToolFrames
        self.onSmartFrame = onSmartFrame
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
                if tool == .mosaic {
                    AutoMosaicButton(state: auto.buttonState, action: { auto.buttonTapped() })
                        .background(SmartButtonFrameReporter(space: Self.space))
                    QRCodeButton(state: qr.buttonState, action: { qr.toggle() })
                }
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
            BarButton(
                icon: .pin, title: "quickEdit.pin", isEnabled: !auto.isDetecting, action: onPin)
            BarButton(
                icon: .cancel, title: "quickEdit.cancel", help: "quickEdit.cancel.help",
                action: onCancel)
            BarButton(
                icon: .confirm, title: "quickEdit.confirm", help: "quickEdit.confirm.help",
                isProminent: true, isEnabled: !auto.isDetecting, action: onConfirm)
        }
        .padding(.horizontal, Self.padding)
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous).fill(fill)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                // The line is a picture only: a click is for the button under it.
                .allowsHitTesting(false)
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(ToolFramesKey.self, perform: onToolFrames)
        .onPreferenceChange(SmartButtonFrameKey.self) { frame in
            if let frame { onSmartFrame(frame) }
        }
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
}

extension QuickEditBar {
    /// The bar of `controller`: what its buttons do is what the controller does, and it is told
    /// where the buttons of the tools are, which is where the card of a tool is put.
    init(controller: QuickEditController) {
        self.init(
            state: controller.state, qr: controller.qr, auto: controller.auto,
            onPin: { [weak controller] in controller?.pin() },
            onCancel: { [weak controller] in controller?.cancel() },
            onConfirm: { [weak controller] in controller?.confirm() },
            onToolFrames: { [weak controller] frames in controller?.setToolFrames(frames) },
            onSmartFrame: { [weak controller] frame in controller?.setSmartButtonFrame(frame) })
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
        .frame(width: 600, height: 120)
    }
}

@MainActor
private func bar(_ state: EditorState = PreviewEditor.state()) -> some View {
    Backdrop {
        QuickEditBar(
            state: state, auto: PreviewEditor.auto(for: state),
            onPin: {}, onCancel: {}, onConfirm: {})
    }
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

/// The bar in the four states of the button of the QR codes, one under the other: still
/// searching, no code, codes that can be shown, and codes that are shown.
private struct QRCodeBars: View {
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
                Backdrop {
                    QuickEditBar(
                        state: state, qr: scans[index], auto: PreviewEditor.auto(for: state),
                        onPin: {}, onCancel: {}, onConfirm: {})
                }
            }
        }
    }
}

#Preview("Quick edit bar: the QR codes, searching, none, found and shown") {
    QRCodeBars()
}

#Preview("Quick edit bar: the QR codes, dark") {
    QRCodeBars()
        .preferredColorScheme(.dark)
}

/// The bar in the three states of the automatic mosaic button (M11.7): idle, detecting (dimmed,
/// the ✓ and pin dimmed too), and regions on (pressed).
private struct AutoMosaicBars: View {
    var body: some View {
        let idle = PreviewEditor.state(strokes: PreviewEditor.sample)
        let detecting = PreviewEditor.state(strokes: PreviewEditor.sample)
        let regions = PreviewEditor.state(
            strokes: PreviewEditor.sample,
            autoRegions: [CGRect(x: 40, y: 40, width: 120, height: 24)])
        VStack(spacing: 0) {
            Backdrop {
                QuickEditBar(
                    state: idle, auto: PreviewEditor.auto(for: idle),
                    onPin: {}, onCancel: {}, onConfirm: {})
            }
            Backdrop {
                QuickEditBar(
                    state: detecting, auto: PreviewEditor.auto(for: detecting, detecting: true),
                    onPin: {}, onCancel: {}, onConfirm: {})
            }
            Backdrop {
                QuickEditBar(
                    state: regions, auto: PreviewEditor.auto(for: regions),
                    onPin: {}, onCancel: {}, onConfirm: {})
            }
        }
    }
}

#Preview("Quick edit bar: the automatic mosaic, idle, detecting and regions") {
    AutoMosaicBars()
}

#Preview("Quick edit bar: the automatic mosaic, dark") {
    AutoMosaicBars()
        .preferredColorScheme(.dark)
}

#Preview("Quick edit bar: the QR codes, Simplified Chinese") {
    QRCodeBars()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
