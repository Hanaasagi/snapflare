import AppKit
import SwiftUI

/// One display with the editing of a selection in place on it, as the screen shows it (F-014): the
/// picture of the desktop, dimmed outside the selection, with its outline and its size, and over
/// it the layer with the bar and the card. The desktop is made up; nothing of it comes from the
/// screen.
struct QuickEditOverlayPreview: NSViewRepresentable {
    static let size = CGSize(width: 640, height: 380)

    let dark: Bool
    var region = CGRect(x: 150, y: 90, width: 360, height: 170)
    var tool: EditorTool = .arrow
    var strokes: [PreviewEditor.Stroke] = []
    /// A point to click with the select tool, to select what is there.
    var select: CGPoint?
    /// Whether a handle of the selection is being dragged: the bar and the card are away.
    var adjusting = false
    /// How far the bar was carried from where it goes by itself.
    var barMoved: CGSize?
    var locale = Locale(identifier: "en_US")

    func makeNSView(context: Context) -> NSView {
        makeView()
    }

    /// The view: apart from `makeNSView` so that a test can have it without a preview.
    @MainActor
    func makeView() -> NSView {
        let size = Self.size
        let picture = PreviewDesktop.image(size: size, scale: 2, dark: dark)
        let state = PreviewEditor.state(
            imageSize: size, viewport: size, strokes: strokes, tool: tool, select: select,
            pixelScale: 2)
        let controller = QuickEditController(
            display: DisplayInfo(id: 1, frame: CGRect(origin: .zero, size: size)),
            shot: Shot(image: picture, scale: 2), region: region,
            // The menu bar is 24 points high; there is no Dock.
            visibleFrame: CGRect(x: 0, y: 24, width: size.width, height: size.height - 24),
            memory: nil, state: state)

        let container = NSView(frame: CGRect(origin: .zero, size: size))
        container.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let lit = SelectionPictureView(picture: picture, size: size, scale: 2, locale: locale)
        let layer = QuickEditLayerView(controller: controller, locale: locale)
        let height = size.height
        layer.onLayout = { [weak lit] layout in
            lit?.scene = Self.scene(of: layout.region, height: height)
        }
        container.addSubview(lit)
        container.addSubview(layer)
        lit.scene = Self.scene(of: controller.layout.region, height: height)

        if let barMoved { controller.barDragged(by: barMoved) }
        if adjusting {
            let handle = CGPoint(x: controller.region.maxX, y: controller.region.midY)
            controller.pointerDown(at: handle)
            controller.pointerDragged(to: CGPoint(x: handle.x + 24, y: handle.y))
        }
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {}

    /// What the picture shows for a selection that is edited, as the overlay shows it.
    private static func scene(of region: CGRect, height: CGFloat) -> SelectionScene {
        SelectionScene(
            highlight: .init(
                kind: .region, rect: QuickEditGeometry.flipped(region, in: height),
                label: .size(region.size)))
    }
}

/// The same display with a light and with a dark desktop and bar.
private struct OverlayPair: View {
    var region = CGRect(x: 150, y: 90, width: 360, height: 170)
    var tool: EditorTool = .arrow
    var strokes: [PreviewEditor.Stroke] = []
    var select: CGPoint?
    var adjusting = false
    var barMoved: CGSize?
    var locale = Locale(identifier: "en_US")

    var body: some View {
        HStack(spacing: 12) {
            ForEach([false, true], id: \.self) { dark in
                QuickEditOverlayPreview(
                    dark: dark, region: region, tool: tool, strokes: strokes, select: select,
                    adjusting: adjusting, barMoved: barMoved, locale: locale
                )
                .frame(
                    width: QuickEditOverlayPreview.size.width,
                    height: QuickEditOverlayPreview.size.height)
            }
        }
        .padding(12)
        .environment(\.locale, locale)
    }
}

/// What is drawn on the picture in most of the previews: an arrow and a box, in the selection.
private let drawn: [PreviewEditor.Stroke] = [
    PreviewEditor.Stroke(
        tool: .arrow, from: CGPoint(x: 190, y: 230), to: CGPoint(x: 300, y: 140),
        style: AnnotationStyle(color: .red, width: .medium)),
    PreviewEditor.Stroke(
        tool: .rectangle, from: CGPoint(x: 340, y: 120), to: CGPoint(x: 460, y: 200),
        style: AnnotationStyle(color: .blue, width: .thick)),
]

#Preview("Quick edit: the arrow tool, the bar below and its card under the arrow") {
    OverlayPair(strokes: drawn)
}

#Preview("Quick edit: nothing drawn yet") {
    OverlayPair()
}

#Preview("Quick edit: the rectangle tool") {
    OverlayPair(tool: .rectangle, strokes: drawn)
}

#Preview("Quick edit: the spotlight, the tool that was used last") {
    OverlayPair(
        tool: .spotlight,
        strokes: [
            PreviewEditor.Stroke(
                tool: .spotlight, from: CGPoint(x: 200, y: 120), to: CGPoint(x: 380, y: 230),
                style: AnnotationStyle(dim: .medium))
        ])
}

#Preview("Quick edit: the text tool, with a text typed") {
    OverlayPair(
        tool: .text,
        strokes: drawn + [
            PreviewEditor.words(
                "Look here", at: CGPoint(x: 190, y: 150),
                style: AnnotationStyle(color: .red, textSize: .pt24))
        ])
}

#Preview("Quick edit: the select tool with nothing selected has no card") {
    OverlayPair(tool: .select, strokes: drawn)
}

#Preview("Quick edit: the select tool on an annotation shows its card") {
    OverlayPair(tool: .select, strokes: drawn, select: CGPoint(x: 245, y: 185))
}

#Preview("Quick edit: near the top, the bar goes under the size label") {
    OverlayPair(region: CGRect(x: 150, y: 14, width: 360, height: 110))
}

#Preview("Quick edit: at the bottom, the bar goes above") {
    OverlayPair(region: CGRect(x: 150, y: 250, width: 360, height: 120))
}

#Preview("Quick edit: the whole display, the bar inside") {
    OverlayPair(region: CGRect(x: 0, y: 0, width: 640, height: 380))
}

#Preview("Quick edit: narrow, the bar is wider than the selection") {
    OverlayPair(region: CGRect(x: 300, y: 110, width: 40, height: 150))
}

#Preview("Quick edit: at the left edge, the bar stays on the screen") {
    OverlayPair(region: CGRect(x: 0, y: 140, width: 150, height: 110))
}

#Preview("Quick edit: a handle of the selection is dragged, the bar and the card are away") {
    OverlayPair(strokes: drawn, adjusting: true)
}

#Preview("Quick edit: the bar carried away from the selection") {
    OverlayPair(strokes: drawn, barMoved: CGSize(width: 60, height: -230))
}

#Preview("Quick edit: the bar carried down the screen, its card is still under it") {
    OverlayPair(
        region: CGRect(x: 150, y: 40, width: 360, height: 120),
        barMoved: CGSize(width: -120, height: 90))
}

#Preview("Quick edit: the bar carried to the foot of the screen, its card is above it") {
    OverlayPair(strokes: drawn, barMoved: CGSize(width: 0, height: 400))
}

#Preview("Quick edit: the bar just above the selection, its card is above it too") {
    OverlayPair(
        region: CGRect(x: 150, y: 150, width: 360, height: 140),
        barMoved: CGSize(width: 0, height: -198))
}

#Preview("Quick edit: Simplified Chinese") {
    OverlayPair(strokes: drawn, locale: Locale(identifier: "zh-Hans"))
}
