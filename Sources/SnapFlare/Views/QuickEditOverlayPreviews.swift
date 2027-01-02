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
    /// Where the middle handle of the selected arrow is dragged to, in the points of the picture:
    /// the arrow is bent, and its dashed guide is drawn (M11.11). Nil leaves it straight.
    var bend: CGPoint?
    /// Whether a handle of the selection is being dragged: the bar and the card are away.
    var adjusting = false
    /// How far the bar was carried from where it goes by itself.
    var barMoved: CGSize?
    /// A point of the display that the mouse is on: the mark of the selection that it is on is
    /// thicker (M10.7).
    var hover: CGPoint?
    /// A handle of the annotation that is selected, that the mouse is on: it is larger.
    var hoverHandle: AnnotationHandle?
    /// A tool that is chosen once the view is shown, with a click on its button: the card goes to
    /// the button of that tool, as wide as the tool has it, and with its tip under the button.
    var thenChoose: EditorTool?
    /// Whether the lines are as they are with Increase Contrast on, which a preview cannot ask
    /// the system for.
    var increasesContrast = false
    var locale = Locale(identifier: "en_US")
    /// For the editing of a window (M10.6): where its picture is shown on the display, in the
    /// points of the display with the origin at its top left, at its own size or smaller. Nil for
    /// the picture of the display, which `region` is a part of.
    var windowFrame: CGRect?
    /// How large the picture of the window is, in points, when there is one.
    var windowSize = CGSize(width: 360, height: 230)
    /// Whether the automatic mosaic is detecting over the selection (M11.7): the veil and the
    /// capsule with the Stop.
    var autoDetecting = false
    /// Regions the automatic mosaic has put on the selection (M11.7).
    var autoRegions: [CGRect] = []
    /// Whether the smart mosaic card is open on the bar (M11.7 supplement), in custom.
    var smartCardOpen = false

    func makeNSView(context: Context) -> NSView {
        makeView()
    }

    /// The view: apart from `makeNSView` so that a test can have it without a preview.
    @MainActor
    func makeView() -> NSView {
        let size = Self.size
        let picture = PreviewDesktop.image(size: size, scale: 2, dark: dark)
        let windowPicture = windowFrame.map { _ in
            PreviewWindow.image(size: windowSize, scale: 2, dark: dark)
        }
        let editedSize = windowPicture == nil ? size : windowSize
        let state = PreviewEditor.state(
            imageSize: editedSize, viewport: editedSize, strokes: strokes,
            autoRegions: autoRegions, tool: tool, select: select, pixelScale: 2)
        if let bend, let selected = state.selectedAnnotation, selected.kind == .arrow {
            let middle = CGPoint(
                x: (selected.start.x + selected.end.x) / 2,
                y: (selected.start.y + selected.end.y) / 2)
            state.pointerDown(at: middle)
            state.pointerDragged(to: bend, constrained: false)
            state.pointerUp(at: bend, constrained: false)
        }
        let controller = QuickEditController(
            display: DisplayInfo(id: 1, frame: CGRect(origin: .zero, size: size)),
            shot: Shot(image: windowPicture ?? picture, scale: 2), region: region,
            // The menu bar is 24 points high; there is no Dock.
            visibleFrame: CGRect(x: 0, y: 24, width: size.width, height: size.height - 24),
            memory: nil, pictureFrame: windowFrame, state: state,
            auto: PreviewEditor.auto(
                for: state, detecting: autoDetecting,
                finding: smartCardOpen ? [CGRect(x: 40, y: 40, width: 120, height: 24)] : nil))

        if smartCardOpen {
            controller.state.selectSmartPreset(.custom, customFallback: [])
            controller.auto.openCard()
        }
        let container = NSView(frame: CGRect(origin: .zero, size: size))
        container.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let lit = SelectionPictureView(
            picture: picture, size: size, scale: 2, locale: locale,
            increasesContrast: increasesContrast)
        let layer = QuickEditLayerView(controller: controller, locale: locale)
        if increasesContrast {
            layer.chromeStyle = ChromePainter.Style(
                accent: NSColor.controlAccentColor.cgColor, increasesContrast: true)
        }
        let height = size.height
        layer.onLayout = { [weak lit] layout in
            lit?.scene = layout.scene(height: height)
        }
        container.addSubview(lit)
        container.addSubview(layer)
        if let windowPicture, let windowFrame {
            lit.showInset(windowPicture, in: QuickEditGeometry.flipped(windowFrame, in: height))
        }
        lit.scene = controller.layout.scene(height: height)

        if let barMoved { controller.barDragged(by: barMoved) }
        if let hover {
            controller.pointerMoved(to: hover)
        } else if let hoverHandle, let selected = state.selectedAnnotation {
            let handle = ObjectChrome(of: selected, unit: 1).handles.first {
                $0.handle == hoverHandle
            }
            if let handle { controller.pointerMoved(to: handle.center) }
        }
        if adjusting {
            let shown = controller.layout.region
            let handle = CGPoint(x: shown.maxX, y: shown.midY)
            controller.pointerDown(at: handle)
            controller.pointerDragged(to: CGPoint(x: handle.x + 24, y: handle.y))
        }
        if let thenChoose { state.pressTool(thenChoose) }
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// A made-up window for the previews of the editing of a window: rounded corners that are
/// transparent, a title bar with the three lights, and some lines of text. The picture of a
/// window is what a window is by itself, with nothing round it.
enum PreviewWindow {
    static func image(size: CGSize, scale: CGFloat, dark: Bool) -> CGImage {
        let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        let frame = CGRect(origin: .zero, size: size)
        context.addPath(
            CGPath(roundedRect: frame, cornerWidth: 10, cornerHeight: 10, transform: nil))
        context.clip()
        context.setFillColor(dark ? CGColor(gray: 0.17, alpha: 1) : CGColor(gray: 0.98, alpha: 1))
        context.fill(frame)
        context.setFillColor(dark ? CGColor(gray: 0.24, alpha: 1) : CGColor(gray: 0.88, alpha: 1))
        context.fill(CGRect(x: 0, y: size.height - 28, width: size.width, height: 28))
        let lights: [CGColor] = [
            CGColor(red: 1, green: 0.37, blue: 0.34, alpha: 1),
            CGColor(red: 1, green: 0.74, blue: 0.18, alpha: 1),
            CGColor(red: 0.16, green: 0.79, blue: 0.25, alpha: 1),
        ]
        for (index, color) in lights.enumerated() {
            context.setFillColor(color)
            context.fillEllipse(
                in: CGRect(x: 12 + CGFloat(index) * 20, y: size.height - 21, width: 12, height: 12))
        }
        context.setFillColor(dark ? CGColor(gray: 0.5, alpha: 1) : CGColor(gray: 0.65, alpha: 1))
        for line in 0..<10 {
            context.fill(
                CGRect(
                    x: 16, y: size.height - 52 - CGFloat(line) * 18,
                    width: size.width * (line.isMultiple(of: 2) ? 0.7 : 0.45), height: 7))
        }
        return context.makeImage()!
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
    var hover: CGPoint?
    var hoverHandle: AnnotationHandle?
    var thenChoose: EditorTool?
    var increasesContrast = false
    var locale = Locale(identifier: "en_US")
    var windowFrame: CGRect?
    var windowSize = CGSize(width: 360, height: 230)

    var body: some View {
        HStack(spacing: 12) {
            ForEach([false, true], id: \.self) { dark in
                QuickEditOverlayPreview(
                    dark: dark, region: region, tool: tool, strokes: strokes, select: select,
                    adjusting: adjusting, barMoved: barMoved, hover: hover,
                    hoverHandle: hoverHandle, thenChoose: thenChoose,
                    increasesContrast: increasesContrast, locale: locale,
                    windowFrame: windowFrame, windowSize: windowSize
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

#Preview("Quick edit: the spotlight is chosen after the rectangle, the card has its tip under it") {
    OverlayPair(tool: .rectangle, strokes: drawn, thenChoose: .spotlight)
}

#Preview("Quick edit: the text tool is chosen after the spotlight, a wider card, its tip moved") {
    OverlayPair(tool: .spotlight, strokes: drawn, thenChoose: .text)
}

#Preview("Quick edit: the select tool with nothing selected has no card") {
    OverlayPair(tool: .select, strokes: drawn)
}

#Preview(
    "Quick edit: an annotation selected is the one box: its frame, its card, no marks on the selection"
) {
    OverlayPair(tool: .select, strokes: drawn, select: CGPoint(x: 245, y: 185))
}

#Preview("Quick edit: the mouse on a corner, its bracket is thicker") {
    OverlayPair(strokes: drawn, hover: CGPoint(x: 150, y: 90))
}

#Preview("Quick edit: the mouse on the bar of an edge, which is thicker") {
    OverlayPair(strokes: drawn, hover: CGPoint(x: 330, y: 260))
}

#Preview("Quick edit: Increase Contrast, the brackets, the bars and the line round the selection") {
    OverlayPair(strokes: drawn, hover: CGPoint(x: 330, y: 260), increasesContrast: true)
}

#Preview("Quick edit: a small selection has brackets and no bars") {
    OverlayPair(region: CGRect(x: 240, y: 120, width: 180, height: 40))
}

#Preview("Quick edit: a very small selection, the brackets are shorter") {
    OverlayPair(region: CGRect(x: 300, y: 140, width: 36, height: 24))
}

#Preview("Quick edit: the mouse on a handle of the annotation, which is larger") {
    OverlayPair(
        tool: .select, strokes: drawn, select: CGPoint(x: 340, y: 160),
        hoverHandle: .bottomRight)
}

#Preview("Quick edit: Increase Contrast, the frame and the handles of an annotation") {
    OverlayPair(
        tool: .select, strokes: drawn, select: CGPoint(x: 340, y: 160),
        hoverHandle: .bottomRight, increasesContrast: true)
}

private let drawnLine = PreviewEditor.Stroke(
    tool: .line, from: CGPoint(x: 190, y: 230), to: CGPoint(x: 330, y: 130),
    style: AnnotationStyle(color: .blue, width: .medium))

#Preview("Quick edit: a line selected, a thin line with a handle on each end") {
    OverlayPair(tool: .select, strokes: [drawnLine], select: CGPoint(x: 260, y: 180))
}

#Preview("Quick edit: a line selected, the mouse on an end") {
    OverlayPair(
        tool: .select, strokes: [drawnLine], select: CGPoint(x: 260, y: 180), hoverHandle: .end)
}

#Preview("Quick edit: a text selected, a frame and one handle at its corner") {
    OverlayPair(
        tool: .select,
        strokes: [
            PreviewEditor.words(
                "Look here", at: CGPoint(x: 190, y: 150),
                style: AnnotationStyle(color: .red, textSize: .pt24))
        ], select: CGPoint(x: 210, y: 165))
}

#Preview("Quick edit: near the top, the bar goes under the size label") {
    OverlayPair(region: CGRect(x: 150, y: 14, width: 360, height: 110))
}

#Preview("Quick edit: at the bottom, the bar goes above") {
    OverlayPair(region: CGRect(x: 150, y: 250, width: 360, height: 120))
}

#Preview("Quick edit: the whole display, the bar inside, and the marks too") {
    OverlayPair(region: CGRect(x: 0, y: 0, width: 640, height: 380))
}

#Preview("Quick edit: narrow, the bar is wider than the selection") {
    OverlayPair(region: CGRect(x: 300, y: 110, width: 40, height: 150))
}

#Preview("Quick edit: at the left edge, the bar stays on the screen and the marks go inside") {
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

// MARK: The picture of a window

/// What is drawn on the picture of a window, in its points: an arrow and a box.
private let drawnOnWindow: [PreviewEditor.Stroke] = [
    PreviewEditor.Stroke(
        tool: .arrow, from: CGPoint(x: 60, y: 190), to: CGPoint(x: 170, y: 100),
        style: AnnotationStyle(color: .red, width: .medium)),
    PreviewEditor.Stroke(
        tool: .rectangle, from: CGPoint(x: 200, y: 80), to: CGPoint(x: 320, y: 160),
        style: AnnotationStyle(color: .blue, width: .thick)),
]

private let wholeWindow = CGRect(x: 0, y: 0, width: 360, height: 230)

#Preview("Quick edit, a window: shown where it is, whole, over the window in front of it") {
    // The made-up desktop has a window in front of this one, on its right.
    OverlayPair(
        region: wholeWindow, strokes: drawnOnWindow,
        windowFrame: CGRect(x: 40, y: 76, width: 360, height: 230))
}

#Preview("Quick edit, a window: a part of it selected, the rest dimmed and still whole") {
    OverlayPair(
        region: CGRect(x: 40, y: 60, width: 250, height: 130), strokes: drawnOnWindow,
        windowFrame: CGRect(x: 40, y: 76, width: 360, height: 230))
}

#Preview("Quick edit, a window: moved onto the display from beyond its right edge") {
    OverlayPair(
        region: wholeWindow, strokes: drawnOnWindow,
        windowFrame: CGRect(x: 272, y: 70, width: 360, height: 230))
}

#Preview("Quick edit, a window: larger than the room, made smaller and put in the middle") {
    OverlayPair(
        region: CGRect(x: 0, y: 0, width: 720, height: 440),
        strokes: drawnOnWindow.map { stroke in
            PreviewEditor.Stroke(
                tool: stroke.tool,
                from: CGPoint(x: stroke.from.x * 2, y: stroke.from.y * 2),
                to: CGPoint(x: stroke.to.x * 2, y: stroke.to.y * 2), style: stroke.style)
        },
        windowFrame: CGRect(x: 120, y: 30, width: 400, height: 244.4),
        windowSize: CGSize(width: 720, height: 440))
}

#Preview("Quick edit, a window: a handle is dragged, the bar and the card are away") {
    OverlayPair(
        region: CGRect(x: 40, y: 60, width: 250, height: 130), strokes: drawnOnWindow,
        adjusting: true, windowFrame: CGRect(x: 40, y: 76, width: 360, height: 230))
}

#Preview("Quick edit, a window: Simplified Chinese") {
    OverlayPair(
        region: wholeWindow, strokes: drawnOnWindow, locale: Locale(identifier: "zh-Hans"),
        windowFrame: CGRect(x: 40, y: 76, width: 360, height: 230))
}

#Preview("Quick edit: the automatic mosaic detecting over the selection (M11.7)") {
    QuickEditOverlayPreview(dark: false, autoDetecting: true)
        .frame(
            width: QuickEditOverlayPreview.size.width, height: QuickEditOverlayPreview.size.height)
}

#Preview("Quick edit: the automatic mosaic regions on the selection (M11.7)") {
    QuickEditOverlayPreview(
        dark: false,
        autoRegions: [
            CGRect(x: 180, y: 120, width: 140, height: 24),
            CGRect(x: 200, y: 170, width: 120, height: 24),
        ]
    )
    .frame(width: QuickEditOverlayPreview.size.width, height: QuickEditOverlayPreview.size.height)
}

#Preview("Quick edit: the smart mosaic card open, custom (M11.7 supplement)") {
    QuickEditOverlayPreview(dark: false, smartCardOpen: true)
}

#Preview("Quick edit: the smart mosaic card open, custom, Simplified Chinese") {
    QuickEditOverlayPreview(
        dark: false, locale: Locale(identifier: "zh_Hans_CN"), smartCardOpen: true)
}

#Preview("Bent arrow: the middle handle off the curve, its dashed guide, the card of the arrow") {
    QuickEditOverlayPreview(
        dark: false,
        strokes: [
            PreviewEditor.Stroke(
                tool: .arrow, from: CGPoint(x: 200, y: 140), to: CGPoint(x: 440, y: 140),
                style: AnnotationStyle(color: .red, width: .medium))
        ],
        select: CGPoint(x: 320, y: 140),
        bend: CGPoint(x: 320, y: 215))
}

#Preview("Bent arrow, dark: the mouse on the middle handle, which is larger") {
    QuickEditOverlayPreview(
        dark: true,
        strokes: [
            PreviewEditor.Stroke(
                tool: .arrow, from: CGPoint(x: 200, y: 140), to: CGPoint(x: 440, y: 140),
                style: AnnotationStyle(color: .blue, width: .thick))
        ],
        select: CGPoint(x: 320, y: 140),
        bend: CGPoint(x: 320, y: 215),
        hoverHandle: .bend)
}

#Preview("Tapered arrow: the card has the two styles first") {
    QuickEditOverlayPreview(
        dark: false,
        strokes: [
            PreviewEditor.Stroke(
                tool: .arrow, from: CGPoint(x: 200, y: 140), to: CGPoint(x: 440, y: 140),
                style: AnnotationStyle(color: .red, width: .medium, arrowStyle: .tapered))
        ],
        select: CGPoint(x: 320, y: 140),
        bend: CGPoint(x: 320, y: 215))
}

#Preview("Quick edit: the step counter, a marker selected and its number card") {
    OverlayPair(
        tool: .step,
        strokes: [
            PreviewEditor.Stroke(
                tool: .step, from: CGPoint(x: 210, y: 150), to: CGPoint(x: 210, y: 150),
                style: AnnotationStyle(color: .red, width: .medium)),
            PreviewEditor.Stroke(
                tool: .step, from: CGPoint(x: 300, y: 190), to: CGPoint(x: 430, y: 140),
                style: AnnotationStyle(color: .red, width: .medium)),
        ])
}

#Preview("Quick edit: callout") {
    let note = PreviewEditor.words(
        "入口", at: CGPoint(x: 280, y: 130),
        style: AnnotationStyle(textBackground: .callout))
    QuickEditOverlayPreview(dark: false, strokes: [note], select: CGPoint(x: 293, y: 146))
        .frame(width: 640, height: 380)
}

#Preview("Quick edit: callout near the edge, dark") {
    let note = PreviewEditor.words(
        "Read this", at: CGPoint(x: 302, y: 192),
        style: AnnotationStyle(color: .blue, textBackground: .callout))
    QuickEditOverlayPreview(dark: true, strokes: [note], select: CGPoint(x: 312, y: 205))
        .frame(width: 640, height: 380)
        .preferredColorScheme(.dark)
}
