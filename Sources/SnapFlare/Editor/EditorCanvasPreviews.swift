import SwiftUI

/// The canvas as the editor shows it, for the previews: in its scroll view, which zooms it and
/// puts it in the middle of the window when it is smaller.
private struct CanvasPreview: NSViewRepresentable {
    let state: EditorState
    let shot: Shot
    /// Whether the selection is drawn as it is with Increase Contrast on, which a preview cannot
    /// ask the system for.
    var increasesContrast = false

    func makeNSView(context: Context) -> EditorScrollView {
        let canvas = EditorCanvasView(shot: shot, state: state)
        if increasesContrast {
            canvas.chromeStyle = {
                ChromePainter.Style(
                    accent: NSColor.controlAccentColor.cgColor, increasesContrast: true)
            }
        }
        return EditorScrollView(canvas: canvas, state: state)
    }

    func updateNSView(_ view: EditorScrollView, context: Context) {}
}

/// A canvas of `imageSize` points, wide enough that a normal image fits at 100%. With `page` the
/// picture is the made-up page of writing, which is 800 × 500 points whatever `imageSize` says;
/// with `blank` as well, it has nothing written on it, which is the place for a text; with `dark`
/// the page is the picture of a window in a dark appearance.
@MainActor
private func canvas(
    imageSize: CGSize = CGSize(width: 800, height: 500), scale: CGFloat = 1,
    viewport: CGSize = CGSize(width: 900, height: 560), state: EditorState? = nil,
    page: Bool = false, blank: Bool = false, dark: Bool = false, contrast: Bool = false
) -> some View {
    let shot =
        page || blank
        ? PreviewPage.shot(scale: scale, blank: blank, dark: dark)
        : PreviewShots.desktop(
            width: Int(imageSize.width * scale), height: Int(imageSize.height * scale))
    return CanvasPreview(
        state: state
            ?? PreviewEditor.state(
                imageSize: imageSize, viewport: viewport, strokes: PreviewEditor.sample),
        shot: Shot(image: shot.image, scale: scale), increasesContrast: contrast
    )
    .frame(width: viewport.width, height: viewport.height)
}

#Preview("Annotations") {
    canvas()
}

#Preview("Dark") {
    canvas().preferredColorScheme(.dark)
}

#Preview("Retina screenshot") {
    canvas(scale: 2)
}

#Preview("Arrow selected") {
    canvas(
        state: PreviewEditor.state(
            strokes: PreviewEditor.sample, select: CGPoint(x: 230, y: 335)))
}

#Preview("Rectangle selected") {
    canvas(
        state: PreviewEditor.state(
            strokes: PreviewEditor.sample, select: CGPoint(x: 400, y: 145)))
}

#Preview("Filled ellipse selected, dark") {
    canvas(
        state: PreviewEditor.state(
            strokes: PreviewEditor.sample, select: CGPoint(x: 580, y: 360))
    )
    .preferredColorScheme(.dark)
}

#Preview("Drawing, mouse down") {
    canvas(
        state: PreviewEditor.state(
            strokes: [PreviewEditor.sample[0]], tool: .rectangle,
            dragging: PreviewEditor.Stroke(
                tool: .rectangle, from: CGPoint(x: 380, y: 90), to: CGPoint(x: 620, y: 230),
                style: AnnotationStyle(color: .orange, width: .medium))))
}

#Preview("Zoomed out") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    state.zoomOut()
    state.zoomOut()
    return canvas(state: state)
}

#Preview("Zoomed in, scrolled") {
    let state = PreviewEditor.state(strokes: PreviewEditor.sample)
    state.zoomIn()
    state.zoomIn()
    state.zoomIn()
    return canvas(state: state)
}

#Preview("Small image") {
    canvas(imageSize: CGSize(width: 160, height: 100), viewport: CGSize(width: 600, height: 280))
}

#Preview("Tall image") {
    canvas(
        imageSize: CGSize(width: 600, height: 3000), viewport: CGSize(width: 600, height: 280))
}

#Preview("Wide image") {
    canvas(
        imageSize: CGSize(width: 6000, height: 400), viewport: CGSize(width: 600, height: 280))
}

// MARK: - The selection of an annotation (M10.7)

/// Where the center of `handle` of the annotation that `state` has selected is, which is where
/// the mouse is on it.
@MainActor
private func spot(of handle: AnnotationHandle, in state: EditorState) -> CGPoint {
    guard let selected = state.selectedAnnotation else { return .zero }
    return ObjectChrome(of: selected, unit: 1 / state.zoom.scale).handles
        .first { $0.handle == handle }?.center ?? .zero
}

/// The rectangle of the sample, selected.
@MainActor
private func selectedRectangle() -> EditorState {
    PreviewEditor.state(strokes: PreviewEditor.sample, select: CGPoint(x: 400, y: 145))
}

#Preview("Selected: the mouse on a corner handle, which is larger") {
    let state = selectedRectangle()
    state.pointerMoved(to: spot(of: .topLeft, in: state))
    return canvas(state: state)
}

#Preview("Selected: a corner handle pressed, filled with the accent color") {
    let state = selectedRectangle()
    state.pointerDown(at: spot(of: .bottomRight, in: state))
    return canvas(state: state)
}

#Preview("Selected, dark: the frame has a white edge, so it shows on a dark page") {
    canvas(state: selectedRectangle()).preferredColorScheme(.dark)
}

#Preview("Selected at 50%: the frame, the handles and the lines are as large as at 100%") {
    let state = selectedRectangle()
    state.userZoomed(to: 0.5)
    return canvas(state: state)
}

#Preview("Selected at 200%: the frame, the handles and the lines are as large as at 100%") {
    let state = selectedRectangle()
    state.userZoomed(to: 2)
    return canvas(state: state)
}

#Preview("Selected, retina: the lines are a point wide, which is two pixels") {
    canvas(
        scale: 2,
        state: PreviewEditor.state(
            strokes: PreviewEditor.sample, select: CGPoint(x: 400, y: 145), pixelScale: 2))
}

#Preview("Selected, Increase Contrast: the frame is two points, with a solid white edge") {
    canvas(state: selectedRectangle(), contrast: true)
}

#Preview("Selected, Increase Contrast, dark: the frame is two points, with a solid white edge") {
    canvas(state: selectedRectangle(), contrast: true).preferredColorScheme(.dark)
}

#Preview("Line, Increase Contrast: the thin line is two points wide") {
    canvas(
        state: PreviewEditor.state(strokes: lines, select: CGPoint(x: 220, y: 210)),
        contrast: true)
}

#Preview("Line: the mouse on an end, whose handle is larger") {
    let state = PreviewEditor.state(strokes: lines, select: CGPoint(x: 220, y: 210))
    state.pointerMoved(to: spot(of: .start, in: state))
    return canvas(state: state)
}

#Preview("Line: an end pressed, its handle filled with the accent color") {
    let state = PreviewEditor.state(strokes: lines, select: CGPoint(x: 220, y: 210))
    state.pointerDown(at: spot(of: .end, in: state))
    return canvas(state: state)
}

/// Three small things on a canvas each, one of them selected: a box much smaller than its
/// frame needs, a line shorter than its handles, and a text of the smallest size.
private struct SmallThings: View {
    private static let size = CGSize(width: 220, height: 140)

    @MainActor
    private func small(_ stroke: PreviewEditor.Stroke, at point: CGPoint) -> some View {
        canvas(
            imageSize: Self.size, viewport: CGSize(width: 260, height: 180),
            state: PreviewEditor.state(
                imageSize: Self.size, viewport: CGSize(width: 260, height: 180),
                strokes: [stroke], select: point))
    }

    @MainActor
    var body: some View {
        HStack(spacing: 8) {
            small(
                PreviewEditor.Stroke(
                    tool: .rectangle, from: CGPoint(x: 100, y: 60), to: CGPoint(x: 110, y: 68),
                    style: AnnotationStyle(color: .red, width: .thin)),
                at: CGPoint(x: 100, y: 64))
            small(
                PreviewEditor.Stroke(
                    tool: .line, from: CGPoint(x: 100, y: 70), to: CGPoint(x: 112, y: 70),
                    style: AnnotationStyle(color: .blue, width: .medium)),
                at: CGPoint(x: 106, y: 70))
            small(
                PreviewEditor.words(
                    "Hi", at: CGPoint(x: 90, y: 60),
                    style: AnnotationStyle(color: .red, textSize: .pt12)),
                at: CGPoint(x: 95, y: 66))
        }
        .padding(8)
    }
}

#Preview("Small things selected: a box of 10 points, a line of 12, a text of 12 points") {
    SmallThings()
}

#Preview("Crop: the mouse on a corner, its bracket is thicker") {
    let region = CGRect(x: 250, y: 120, width: 320, height: 220)
    return canvas(
        state: PreviewEditor.state(
            choosing: region, hovering: CGPoint(x: region.minX, y: region.minY)))
}

#Preview("Crop: the mouse on a bar, which is thicker") {
    let region = CGRect(x: 250, y: 120, width: 320, height: 220)
    return canvas(
        state: PreviewEditor.state(
            choosing: region, hovering: CGPoint(x: region.midX, y: region.maxY)))
}

#Preview("Crop: a small selection has brackets and no bars") {
    canvas(state: PreviewEditor.state(choosing: CGRect(x: 300, y: 160, width: 90, height: 40)))
}

#Preview("Crop, Increase Contrast: the lines and the marks are stronger") {
    let region = CGRect(x: 250, y: 120, width: 320, height: 220)
    return canvas(
        state: PreviewEditor.state(
            choosing: region, hovering: CGPoint(x: region.minX, y: region.minY)),
        contrast: true)
}

// MARK: - The pen and the mosaic, on a page of writing

/// A stroke along the height `y` from `x0` to `x1`, the way a hand goes: not quite straight.
@MainActor
private func along(
    _ tool: EditorTool, at y: CGFloat, from x0: CGFloat, to x1: CGFloat, style: AnnotationStyle
) -> PreviewEditor.Stroke {
    let points = stride(from: x0, through: x1, by: 6).map {
        CGPoint(x: $0, y: wobble($0, around: y))
    }
    return PreviewEditor.Stroke(
        tool: tool, from: points[0], to: points[points.count - 1],
        through: Array(points.dropFirst().dropLast()), style: style)
}

/// Where a hand-drawn line along `y` is at `x`.
private func wobble(_ x: CGFloat, around y: CGFloat) -> CGFloat {
    y + 3 * sin(x / 14)
}

/// The pen underlining the line of text with the number `line`.
@MainActor
private func underline(_ line: Int, _ color: AnnotationColor, _ width: AnnotationWidth)
    -> PreviewEditor.Stroke
{
    along(
        .pen, at: underlineY(line), from: 40, to: 380,
        style: AnnotationStyle(color: color, width: width))
}

/// The height of the underline of a line of text, a little under its middle.
@MainActor
private func underlineY(_ line: Int) -> CGFloat {
    PreviewPage.lineMiddle(line) + 10
}

/// A ring drawn by hand with the pen around `center`, which does not quite close.
private func ring(around center: CGPoint, radius: CGSize, style: AnnotationStyle)
    -> PreviewEditor.Stroke
{
    let points = stride(from: CGFloat(0), through: .pi * 2.12, by: .pi / 18).map { angle in
        let grow = 1 + 0.04 * angle / (.pi * 2)
        return CGPoint(
            x: center.x + radius.width * grow * cos(angle),
            y: center.y + radius.height * grow * sin(angle))
    }
    return PreviewEditor.Stroke(
        tool: .pen, from: points[0], to: points[points.count - 1],
        through: Array(points.dropFirst().dropLast()), style: style)
}

/// A ring around the account number, on the second line of the page.
@MainActor
private func accountRing() -> PreviewEditor.Stroke {
    ring(
        around: CGPoint(x: 125, y: PreviewPage.lineMiddle(1)),
        radius: CGSize(width: 105, height: 17),
        style: AnnotationStyle(color: .green, width: .medium))
}

/// The mosaic going over a line of text, in `effect` and `strength`, with a brush of `brush`.
@MainActor
private func covering(
    line: Int, _ effect: MosaicEffect, _ strength: MosaicStrength,
    brush: AnnotationWidth = .medium
) -> PreviewEditor.Stroke {
    mosaic(at: PreviewPage.lineMiddle(line), effect, strength, brush: brush, to: 400)
}

/// The mosaic going across the height `y`, from the left to `x1`, in `effect` and `strength`.
@MainActor
private func mosaic(
    at y: CGFloat, _ effect: MosaicEffect, _ strength: MosaicStrength, brush: AnnotationWidth,
    from x0: CGFloat = 36, to x1: CGFloat
) -> PreviewEditor.Stroke {
    along(
        .mosaic, at: y, from: x0, to: x1,
        style: AnnotationStyle(width: brush, effect: effect, strength: strength))
}

/// An arrow, a mosaic over the middle of it, and a second arrow over both.
@MainActor
private let arrowsAndMosaic: [PreviewEditor.Stroke] = [
    PreviewEditor.Stroke(
        tool: .arrow, from: CGPoint(x: 60, y: 200), to: CGPoint(x: 440, y: 200),
        style: AnnotationStyle(color: .blue, width: .thick)),
    PreviewEditor.Stroke(
        tool: .mosaic, from: CGPoint(x: 190, y: 200), to: CGPoint(x: 330, y: 200),
        style: AnnotationStyle(width: .thick, effect: .pixelate, strength: .strong)),
    PreviewEditor.Stroke(
        tool: .arrow, from: CGPoint(x: 150, y: 300), to: CGPoint(x: 370, y: 110),
        style: AnnotationStyle(color: .red, width: .thick)),
]

/// A pen underlining, a ring, and two mosaics, for the previews of the zoom.
@MainActor
private let penAndMosaic: [PreviewEditor.Stroke] = [
    underline(0, .red, .medium), accountRing(),
    covering(line: 2, .pixelate, .medium), covering(line: 3, .blur, .medium),
]

#Preview("Pen: three widths and colors") {
    canvas(
        state: PreviewEditor.state(strokes: [
            underline(0, .red, .thin), accountRing(), underline(2, .blue, .medium),
            underline(4, .purple, .thick), underline(6, .black, .medium),
            underline(8, .orange, .thick),
        ]),
        page: true)
}

#Preview("Pen, dark") {
    canvas(
        state: PreviewEditor.state(strokes: [
            underline(1, .yellow, .thick), underline(3, .red, .medium),
        ]),
        page: true
    )
    .preferredColorScheme(.dark)
}

#Preview("Mosaic: pixelate above, blur below, weak to strong") {
    canvas(
        state: PreviewEditor.state(strokes: [
            covering(line: 0, .pixelate, .weak), covering(line: 1, .pixelate, .medium),
            covering(line: 2, .pixelate, .strong), covering(line: 3, .blur, .weak),
            covering(line: 4, .blur, .medium), covering(line: 5, .blur, .strong),
        ]),
        page: true)
}

#Preview("Mosaic: three brushes, on the chart") {
    let chart = PreviewPage.chart
    return canvas(
        state: PreviewEditor.state(strokes: [
            mosaic(
                at: chart.minY + 60, .pixelate, .medium, brush: .thin, from: chart.minX - 10,
                to: chart.maxX + 10),
            mosaic(
                at: chart.minY + 150, .pixelate, .medium, brush: .medium, from: chart.minX - 10,
                to: chart.maxX + 10),
            mosaic(
                at: chart.minY + 260, .pixelate, .medium, brush: .thick, from: chart.minX - 10,
                to: chart.maxX + 10),
        ]),
        page: true)
}

#Preview("Mosaic, dark, retina") {
    canvas(
        scale: 2,
        state: PreviewEditor.state(strokes: [
            covering(line: 1, .pixelate, .strong), covering(line: 4, .blur, .strong),
        ]),
        page: true
    )
    .preferredColorScheme(.dark)
}

#Preview("Mosaic hides the arrow below it, an arrow over it stays") {
    canvas(state: PreviewEditor.state(strokes: arrowsAndMosaic, tool: .select), page: true)
}

#Preview("Pen stroke selected: a thin line along its path, no frame or handles") {
    canvas(
        state: PreviewEditor.state(
            strokes: [underline(2, .blue, .medium)],
            select: CGPoint(x: 100, y: wobble(100, around: underlineY(2)))),
        page: true)
}

#Preview("Mosaic stroke selected, dark") {
    canvas(
        state: PreviewEditor.state(
            strokes: [covering(line: 3, .pixelate, .medium)],
            select: CGPoint(x: 100, y: wobble(100, around: PreviewPage.lineMiddle(3)))),
        page: true
    )
    .preferredColorScheme(.dark)
}

#Preview("Pen and mosaic at 50%") {
    let state = PreviewEditor.state(strokes: penAndMosaic)
    state.userZoomed(to: 0.5)
    return canvas(state: state, page: true)
}

#Preview("Pen and mosaic at 200%") {
    let state = PreviewEditor.state(strokes: penAndMosaic)
    state.userZoomed(to: 2)
    return canvas(state: state, page: true)
}

// MARK: - Text, on a page of writing

/// A text saying `text`, with its top left corner at `point`.
@MainActor
private func words(
    _ text: String, at point: CGPoint, _ color: AnnotationColor = .red,
    _ size: TextSize = .standard, background: Bool = false
) -> PreviewEditor.Stroke {
    PreviewEditor.words(
        text, at: point,
        style: AnnotationStyle(
            color: color, textSize: size, textBackground: background ? .solid : .none))
}

/// Eight texts, one in each color, in two columns on the page.
@MainActor
private func eightColors(background: Bool) -> [PreviewEditor.Stroke] {
    AnnotationColor.allCases.enumerated().map { index, color in
        words(
            "Color \(color.rawValue)",
            at: CGPoint(x: 40 + 190 * CGFloat(index / 4), y: 90 + 90 * CGFloat(index % 4)),
            color, .pt24, background: background)
    }
}

/// Texts of several kinds, to see how they are set: lines, a gap, mixed and Chinese words.
@MainActor
private let manyKinds: [PreviewEditor.Stroke] = [
    words("Two lines,\nthe second longer", at: CGPoint(x: 40, y: 80), .blue),
    words("A gap\n\nbetween lines", at: CGPoint(x: 40, y: 190), .purple, .pt24, background: true),
    words("中英 mixed 文字，换行\n第二行", at: CGPoint(x: 40, y: 320), .green, .pt24, background: true),
    words("纯中文的一行字", at: CGPoint(x: 400, y: 90), .red, .pt36),
    words("纯中文的一行字", at: CGPoint(x: 400, y: 190), .black, .pt24),
    words("纯中文的一行字", at: CGPoint(x: 400, y: 260), .orange, .pt16, background: true),
    words("Emoji 🙂 and text", at: CGPoint(x: 400, y: 340), .red),
]

/// One line of each size, from 12 to 96 points, saying the size: the small ones in a column on
/// the left, the large ones in a column on the right, so that all fit on the page.
@MainActor
private func eightSizes(background: Bool) -> [PreviewEditor.Stroke] {
    // Where the next line of each of the two columns goes.
    var tops: [CGFloat] = [8, 8]
    return TextSize.allCases.map { size in
        let column = size.rawValue < 60 ? 0 : 1
        let point = CGPoint(x: column == 0 ? 20 : 330, y: tops[column])
        tops[column] += size.points * 1.5 + 14
        return words(
            "Aa \(size.rawValue)", at: point, background ? .blue : .red, size,
            background: background)
    }
}

#Preview("Text: the eight sizes") {
    canvas(state: PreviewEditor.state(strokes: eightSizes(background: false)), blank: true)
}

#Preview("Text: the eight sizes, on a background") {
    canvas(state: PreviewEditor.state(strokes: eightSizes(background: true)), blank: true)
}

#Preview("Text: the eight sizes, dark") {
    canvas(state: PreviewEditor.state(strokes: eightSizes(background: true)), blank: true)
        .preferredColorScheme(.dark)
}

#Preview("Text on the page of writing") {
    canvas(
        state: PreviewEditor.state(strokes: [
            words("Check this one", at: CGPoint(x: 425, y: 100), .red, .pt24),
            words("Overdue!", at: CGPoint(x: 420, y: 190), .yellow, .pt36, background: true),
            words("这一行要改", at: CGPoint(x: 60, y: 458), .blue, .pt24, background: true),
        ]),
        page: true)
}

#Preview("Text: eight colors") {
    canvas(state: PreviewEditor.state(strokes: eightColors(background: false)), blank: true)
}

#Preview("Text on a background: eight colors, black or white words") {
    canvas(state: PreviewEditor.state(strokes: eightColors(background: true)), blank: true)
}

#Preview("Text: lines, a gap, mixed, Chinese") {
    canvas(state: PreviewEditor.state(strokes: manyKinds), blank: true)
}

#Preview("Text, dark") {
    canvas(state: PreviewEditor.state(strokes: manyKinds), blank: true)
        .preferredColorScheme(.dark)
}

#Preview("Text, retina") {
    canvas(scale: 2, state: PreviewEditor.state(strokes: manyKinds), blank: true)
}

#Preview("Text selected: a frame and one handle, at its bottom right corner") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                words("Selected text", at: CGPoint(x: 60, y: 120), .red, .pt36),
                words(
                    "Another, on a background", at: CGPoint(x: 60, y: 260), .blue, .pt24,
                    background: true),
            ],
            select: CGPoint(x: 80, y: 140)),
        blank: true)
}

#Preview("Text on a background selected, dark") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                words(
                    "Selected text", at: CGPoint(x: 60, y: 120), .yellow, .pt36, background: true)
            ],
            select: CGPoint(x: 80, y: 140)),
        blank: true
    )
    .preferredColorScheme(.dark)
}

#Preview("Text: a mosaic over it, an arrow over both") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                words("Hidden words under a mosaic", at: CGPoint(x: 60, y: 150), .red, .pt36),
                mosaic(at: 172, .pixelate, .medium, brush: .thick, from: 190, to: 380),
                PreviewEditor.Stroke(
                    tool: .arrow, from: CGPoint(x: 60, y: 300), to: CGPoint(x: 330, y: 190),
                    style: AnnotationStyle(color: .blue, width: .thick)),
            ], tool: .select),
        blank: true)
}

#Preview("Text at 50%") {
    let state = PreviewEditor.state(strokes: manyKinds)
    state.userZoomed(to: 0.5)
    return canvas(state: state, blank: true)
}

#Preview("Text at 200%") {
    let state = PreviewEditor.state(strokes: manyKinds)
    state.userZoomed(to: 2)
    return canvas(state: state, blank: true)
}

// MARK: Typing

/// A text that is being typed, with the text view on the canvas, over the box that the editor
/// draws behind the words.
@MainActor
private func typing(_ stroke: PreviewEditor.Stroke, scale: CGFloat = 1, zoom: CGFloat = 1)
    -> some View
{
    let state = PreviewEditor.state(
        strokes: [words("Typed before", at: CGPoint(x: 60, y: 90), .green, .pt24)], tool: .text,
        dragging: stroke)
    if zoom != 1 { state.userZoomed(to: zoom) }
    return canvas(scale: scale, state: state, blank: true)
}

#Preview("Typing: the text view on the canvas") {
    typing(words("Typing here,\nin two lines", at: CGPoint(x: 60, y: 200), .red, .pt24))
}

#Preview("Typing on a background, large") {
    typing(
        words("Large, on a background", at: CGPoint(x: 60, y: 200), .blue, .pt36, background: true)
    )
}

#Preview("Typing at 96 points") {
    typing(words("Huge", at: CGPoint(x: 60, y: 160), .red, .pt96, background: true))
}

#Preview("Typing at 12 points") {
    typing(words("Tiny words", at: CGPoint(x: 60, y: 200), .red, .pt12))
}

#Preview("Typing in Chinese, dark") {
    typing(words("中文输入，加底色\n第二行", at: CGPoint(x: 60, y: 200), .orange, .pt24, background: true))
        .preferredColorScheme(.dark)
}

#Preview("Typing at 200%") {
    typing(
        words("Typing, zoomed in", at: CGPoint(x: 60, y: 200), .purple, .pt24, background: true),
        zoom: 2)
}

#Preview("Typing, nothing yet, with a background") {
    typing(words("", at: CGPoint(x: 60, y: 200), .red, .pt24, background: true))
}

// MARK: - The automatic mosaic, on a page of writing

/// The page with the regions of its sensitive words put on by the automatic mosaic. With
/// `selecting` the user has clicked the region with that number, with `moving` the user has
/// dragged it a little to the right, and so made it their own.
@MainActor
private func autoState(selecting selected: Int? = nil, moving moved: Int? = nil) -> EditorState {
    let regions = PreviewPage.sensitiveBoxes
    let state = PreviewEditor.state(autoRegions: regions, tool: .select)
    func middle(_ index: Int) -> CGPoint {
        CGPoint(x: regions[index].midX, y: regions[index].midY)
    }
    if let moved {
        let from = middle(moved)
        state.pointerDown(at: from)
        state.pointerDragged(to: CGPoint(x: from.x + 8, y: from.y), constrained: false)
        state.pointerDragged(to: CGPoint(x: from.x + 16, y: from.y), constrained: false)
        state.pointerUp(at: CGPoint(x: from.x + 16, y: from.y), constrained: false)
        // A click on the empty bottom of the page lets go of it.
        state.pointerDown(at: CGPoint(x: 400, y: 480))
        state.pointerUp(at: CGPoint(x: 400, y: 480), constrained: false)
    }
    if let selected {
        state.pointerDown(at: middle(selected))
        state.pointerUp(at: middle(selected), constrained: false)
    }
    return state
}

#Preview("Auto mosaic: three regions, with dashes") {
    canvas(state: autoState(), page: true)
}

#Preview("Auto mosaic: on a dark page") {
    canvas(state: autoState(), page: true, dark: true)
        .preferredColorScheme(.dark)
}

#Preview("Auto mosaic: one region selected") {
    canvas(state: autoState(selecting: 1), page: true)
}

#Preview("Auto mosaic: one region moved, so it is the user's and has no dashes") {
    canvas(state: autoState(moving: 1), page: true)
}

#Preview("Auto mosaic at 50%") {
    let state = autoState()
    state.userZoomed(to: 0.5)
    return canvas(state: state, page: true)
}

#Preview("Auto mosaic at 200%") {
    let state = autoState()
    state.userZoomed(to: 2)
    return canvas(state: state, page: true)
}

#Preview("Auto mosaic: retina, dark") {
    canvas(scale: 2, state: autoState(), page: true, dark: true)
        .preferredColorScheme(.dark)
}

// MARK: - The line and the spotlight

/// A line from `from` to `to`.
@MainActor
private func line(
    _ from: CGPoint, _ to: CGPoint, _ color: AnnotationColor, _ width: AnnotationWidth
) -> PreviewEditor.Stroke {
    PreviewEditor.Stroke(
        tool: .line, from: from, to: to, style: AnnotationStyle(color: color, width: width))
}

/// A spotlight over the box between `from` and `to`, darkening by `dim`.
@MainActor
private func spotlight(
    _ from: CGPoint, _ to: CGPoint, _ dim: SpotlightDim = .medium
) -> PreviewEditor.Stroke {
    PreviewEditor.Stroke(tool: .spotlight, from: from, to: to, style: AnnotationStyle(dim: dim))
}

/// A box round the account number and the line under it, on the second and third lines of the
/// page.
@MainActor
private func accountBox(_ dim: SpotlightDim = .medium) -> PreviewEditor.Stroke {
    spotlight(
        CGPoint(x: 28, y: PreviewPage.lineMiddle(1) - 20),
        CGPoint(x: 420, y: PreviewPage.lineMiddle(2) + 20), dim)
}

/// Lines of every width and several colors, one of them across the others.
@MainActor
private let lines: [PreviewEditor.Stroke] = [
    line(CGPoint(x: 60, y: 90), CGPoint(x: 380, y: 130), .red, .thin),
    line(CGPoint(x: 60, y: 170), CGPoint(x: 380, y: 250), .blue, .medium),
    line(CGPoint(x: 60, y: 320), CGPoint(x: 380, y: 320), .green, .thick),
    line(CGPoint(x: 430, y: 80), CGPoint(x: 740, y: 420), .black, .medium),
    line(CGPoint(x: 740, y: 90), CGPoint(x: 430, y: 410), .orange, .thick),
]

#Preview("Line: three widths and five colors, drawn across each other") {
    canvas(state: PreviewEditor.state(strokes: lines, tool: .select))
}

#Preview("Line: one selected, a thin line with a handle on each end") {
    canvas(
        state: PreviewEditor.state(
            strokes: lines, select: CGPoint(x: 220, y: 210)))
}

#Preview("Line, dark, retina") {
    canvas(scale: 2, state: PreviewEditor.state(strokes: lines, tool: .select))
        .preferredColorScheme(.dark)
}

#Preview("Spotlight: weak") {
    canvas(state: PreviewEditor.state(strokes: [accountBox(.weak)], tool: .select), page: true)
}

#Preview("Spotlight: medium") {
    canvas(state: PreviewEditor.state(strokes: [accountBox(.medium)], tool: .select), page: true)
}

#Preview("Spotlight: strong") {
    canvas(state: PreviewEditor.state(strokes: [accountBox(.strong)], tool: .select), page: true)
}

#Preview("Spotlight: selected, with a handle on each corner") {
    canvas(
        state: PreviewEditor.state(strokes: [accountBox()], tool: .spotlight), page: true)
}

#Preview("Spotlight: two, one over the other, lit together") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                accountBox(),
                spotlight(
                    CGPoint(x: 200, y: PreviewPage.lineMiddle(2)),
                    CGPoint(x: 460, y: PreviewPage.lineMiddle(4) + 20)),
            ], tool: .select),
        page: true)
}

#Preview("Spotlight: an arrow before it is darkened, an arrow after it is not") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                PreviewEditor.Stroke(
                    tool: .arrow, from: CGPoint(x: 60, y: 420), to: CGPoint(x: 330, y: 340),
                    style: AnnotationStyle(color: .red, width: .thick)),
                accountBox(.strong),
                PreviewEditor.Stroke(
                    tool: .arrow, from: CGPoint(x: 60, y: 300), to: CGPoint(x: 330, y: 220),
                    style: AnnotationStyle(color: .blue, width: .thick)),
            ], tool: .select),
        page: true)
}

#Preview("Spotlight: drawing, mouse down") {
    canvas(
        state: PreviewEditor.state(
            tool: .spotlight,
            dragging: spotlight(
                CGPoint(x: 28, y: PreviewPage.lineMiddle(3) - 20),
                CGPoint(x: 420, y: PreviewPage.lineMiddle(4) + 20), .medium)),
        page: true)
}

#Preview("Spotlight: dark page, retina") {
    canvas(
        scale: 2, state: PreviewEditor.state(strokes: [accountBox()], tool: .select),
        page: true, dark: true
    )
    .preferredColorScheme(.dark)
}

#Preview("Spotlight at 50%") {
    let state = PreviewEditor.state(strokes: [accountBox()], tool: .select)
    state.userZoomed(to: 0.5)
    return canvas(state: state, page: true)
}

#Preview("Spotlight at 200%") {
    let state = PreviewEditor.state(strokes: [accountBox()], tool: .spotlight)
    state.userZoomed(to: 2)
    return canvas(state: state, page: true)
}

// MARK: - The crop

/// The canvas in its scroll view with the two buttons of the crop over it, as the content of the
/// editor has them.
private struct CropCanvasPreview: NSViewRepresentable {
    let state: EditorState
    let shot: Shot
    let size: CGSize

    func makeNSView(context: Context) -> NSView {
        let scroll = EditorScrollView(
            canvas: EditorCanvasView(shot: shot, state: state), state: state)
        let overlay = EditorCropOverlayView(state: state)
        let container = NSView(frame: CGRect(origin: .zero, size: size))
        for view in [scroll, overlay] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        overlay.follow(scroll)
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// The size of the window that the previews of the crop are in.
private let cropViewport = CGSize(width: 900, height: 560)

/// A state with the three marks of the sample drawn, with a cut and a selection of the crop tool
/// if they are asked for. `dragging` is a selection with the mouse still down.
@MainActor
private func cropState(
    crop: CGRect? = nil, choosing: CGRect? = nil, dragging: PreviewEditor.Stroke? = nil
) -> EditorState {
    PreviewEditor.state(
        viewport: cropViewport, strokes: PreviewEditor.sample, crop: crop,
        tool: dragging == nil ? .arrow : .crop, dragging: dragging, choosing: choosing)
}

/// The canvas of `state` with the buttons of the crop. The picture is the made-up desktop, whose
/// red circle at the top left and green square at the bottom right show what a cut takes off; with
/// `page`, the page of writing.
@MainActor
private func cropCanvas(state: EditorState, scale: CGFloat = 1, page: Bool = false) -> some View {
    let picture =
        page
        ? PreviewPage.shot(scale: scale)
        : PreviewShots.desktop(width: Int(800 * scale), height: Int(500 * scale))
    return CropCanvasPreview(
        state: state, shot: Shot(image: picture.image, scale: scale), size: cropViewport
    )
    .frame(width: cropViewport.width, height: cropViewport.height)
}

#Preview("Crop: a selection being dragged, mouse down") {
    cropCanvas(
        state: cropState(
            dragging: PreviewEditor.Stroke(
                tool: .crop, from: CGPoint(x: 120, y: 70), to: CGPoint(x: 560, y: 300))))
}

#Preview("Crop: a selection, with the two buttons under it") {
    cropCanvas(state: cropState(choosing: CGRect(x: 120, y: 70, width: 440, height: 230)))
}

#Preview("Crop: a selection, dark") {
    cropCanvas(state: cropState(choosing: CGRect(x: 120, y: 70, width: 440, height: 230)))
        .preferredColorScheme(.dark)
}

#Preview("Crop: a selection near the bottom, the buttons above it") {
    cropCanvas(state: cropState(choosing: CGRect(x: 140, y: 350, width: 420, height: 150)))
}

#Preview("Crop: the whole picture, the buttons inside it") {
    cropCanvas(state: cropState(choosing: CGRect(x: 0, y: 0, width: 800, height: 500)))
}

#Preview("Crop: a selection on the page of writing, retina") {
    cropCanvas(
        state: PreviewEditor.state(
            viewport: cropViewport,
            choosing: CGRect(x: 28, y: PreviewPage.lineMiddle(1) - 20, width: 392, height: 100)),
        scale: 2, page: true)
}

#Preview("Crop: cut, the marks go on past the edges and are cut with it") {
    cropCanvas(state: cropState(crop: CGRect(x: 100, y: 60, width: 520, height: 330)))
}

#Preview("Crop: cut, dark, retina") {
    cropCanvas(state: cropState(crop: CGRect(x: 100, y: 60, width: 520, height: 330)), scale: 2)
        .preferredColorScheme(.dark)
}

#Preview("Recrop: previous selection over the original") {
    let state = cropState(crop: CGRect(x: 100, y: 60, width: 520, height: 330))
    state.selectTool(.crop)
    return cropCanvas(state: state)
}

#Preview("Recrop: watermarked selection, dark, retina") {
    let state = cropState(crop: CGRect(x: 165, y: 120, width: 360, height: 260))
    state.watermarkTextLive("Review")
    state.selectTool(.crop)
    return cropCanvas(state: state, scale: 2).preferredColorScheme(.dark)
}

#Preview("Crop: zoomed out, the buttons are as large as ever") {
    let state = cropState(choosing: CGRect(x: 120, y: 70, width: 440, height: 230))
    state.zoomOut()
    state.zoomOut()
    return cropCanvas(state: state)
}

#Preview("Crop: zoomed in, the selection is larger than the window") {
    let state = cropState(choosing: CGRect(x: 60, y: 40, width: 700, height: 440))
    state.zoomIn()
    state.zoomIn()
    state.zoomIn()
    return cropCanvas(state: state)
}

/// The two buttons at rest, pressed and dimmed, one row of each on a screenshot, which is the
/// reason that they are opaque and have a hairline.
private struct CropButtons: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let rows = NSStackView()
        rows.orientation = .vertical
        rows.spacing = 10
        for role in EditorCropButton.Role.allCases {
            let row = NSStackView()
            row.spacing = 10
            let rest = EditorCropButton(role: role, onClick: {})
            let pressed = EditorCropButton(role: role, onClick: {})
            pressed.isHighlighted = true
            let dimmed = EditorCropButton(role: role, onClick: {})
            dimmed.isEnabled = false
            for button in [rest, pressed, dimmed] { row.addArrangedSubview(button) }
            rows.addArrangedSubview(row)
        }
        return rows
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

private struct CropButtonsOnPicture: View {
    var body: some View {
        let picture = PreviewShots.desktop(width: 300, height: 200)
        ZStack {
            Image(decorative: picture.image, scale: 1)
            CropButtons()
        }
        .frame(width: 300, height: 200)
        .clipped()
    }
}

#Preview("Crop buttons: at rest, pressed, dimmed") {
    CropButtonsOnPicture()
}

#Preview("Crop buttons: at rest, pressed, dimmed, dark") {
    CropButtonsOnPicture()
        .preferredColorScheme(.dark)
}

/// The two buttons at rest, in a row.
private struct CropButtonsAtRest: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let row = NSStackView()
        row.spacing = EditorCropOverlayView.buttonSpacing
        for role in EditorCropButton.Role.allCases {
            row.addArrangedSubview(EditorCropButton(role: role, onClick: {}))
        }
        return row
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// The crop buttons next to the Save and Copy of the bar, which they are meant to be of one
/// family with: the ✕ gray as Save is, the ✓ in the accent color as Copy is.
private struct CropButtonsBesideTheBar: View {
    var body: some View {
        HStack(spacing: 8) {
            Button(action: {}) { Text("editor.action.save", bundle: .snapflare) }
            Button(action: {}) { Text("editor.action.copy", bundle: .snapflare) }
                .buttonStyle(.borderedProminent)
            Divider().frame(height: 18).padding(.horizontal, 6)
            CropButtonsAtRest()
        }
        .padding(.horizontal, 12)
        .frame(width: 300, height: EditorChrome.standard.barHeight)
        .background(.bar)
    }
}

#Preview("Crop buttons: beside Save and Copy") {
    CropButtonsBesideTheBar()
}

#Preview("Crop buttons: beside Save and Copy, dark") {
    CropButtonsBesideTheBar()
        .preferredColorScheme(.dark)
}

// MARK: Watermark (M11.9)

@MainActor
private func watermarkState(
    _ text: String, opacity: Int, color: AnnotationColor, imageSize: CGSize
) -> EditorState {
    let state = PreviewEditor.state(
        imageSize: imageSize,
        viewport: CGSize(width: imageSize.width + 48, height: imageSize.height + 48),
        tool: .watermark)
    state.watermarkTextLive(text)
    state.endWatermarkText()
    state.setWatermarkOpacity(opacity)
    state.setWatermarkColor(color)
    return state
}

#Preview("Watermark: a small selection (702 × 386), subtle") {
    canvas(
        imageSize: CGSize(width: 702, height: 386),
        viewport: CGSize(width: 750, height: 434),
        state: watermarkState(
            "test", opacity: 20, color: .red, imageSize: CGSize(width: 702, height: 386)))
}

#Preview("Watermark: a regular screenshot (1440 × 900)") {
    canvas(
        imageSize: CGSize(width: 1440, height: 900),
        viewport: CGSize(width: 900, height: 620),
        state: watermarkState(
            "仅供内部使用", opacity: 20, color: .black,
            imageSize: CGSize(width: 1440, height: 900)))
}

#Preview("Watermark: a long picture, only the visible part") {
    canvas(
        imageSize: CGSize(width: 400, height: 4000),
        viewport: CGSize(width: 450, height: 600),
        state: watermarkState(
            "INTERNAL", opacity: 35, color: .blue, imageSize: CGSize(width: 400, height: 4000)))
}

#Preview("Watermark: a small selection, dark") {
    canvas(
        imageSize: CGSize(width: 702, height: 386),
        viewport: CGSize(width: 750, height: 434),
        state: watermarkState(
            "test", opacity: 35, color: .white, imageSize: CGSize(width: 702, height: 386)),
        page: true, blank: true, dark: true
    )
    .preferredColorScheme(.dark)
}

// MARK: The bend of an arrow (M11.11)

/// An arrow across the canvas, selected, with its middle handle dragged to `bend`; nil leaves it
/// straight. It is bent the way the mouse does it, so what is shown is what the app makes.
@MainActor
private func bentArrow(
    to bend: CGPoint?, from start: CGPoint = CGPoint(x: 120, y: 200),
    to end: CGPoint = CGPoint(x: 620, y: 200),
    style: AnnotationStyle = AnnotationStyle(color: .red, width: .medium)
) -> EditorState {
    let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    let state = PreviewEditor.state(
        strokes: [PreviewEditor.Stroke(tool: .arrow, from: start, to: end, style: style)],
        tool: .select, select: middle)
    guard let bend else { return state }
    state.pointerDown(at: middle)
    state.pointerDragged(to: bend, constrained: false)
    state.pointerUp(at: bend, constrained: false)
    return state
}

#Preview("Arrow bent: the middle handle off the curve, with a dashed guide to it") {
    canvas(state: bentArrow(to: CGPoint(x: 370, y: 340)))
}

#Preview("Arrow bent, dark: the guide is the accent color, so it shows on a dark page") {
    canvas(state: bentArrow(to: CGPoint(x: 370, y: 340))).preferredColorScheme(.dark)
}

#Preview("Arrow bent: the mouse on the middle handle, which is larger") {
    let state = bentArrow(to: CGPoint(x: 370, y: 340))
    state.pointerMoved(to: spot(of: .bend, in: state))
    return canvas(state: state)
}

#Preview("Arrow bent: the middle handle pressed, filled with the accent color") {
    let state = bentArrow(to: CGPoint(x: 370, y: 340))
    state.pointerDown(at: spot(of: .bend, in: state))
    return canvas(state: state)
}

#Preview("Arrow straight: the middle handle is on the line, and there is no guide") {
    canvas(state: bentArrow(to: nil))
}

#Preview("Arrow bent at 50%: the handles, the guide and the thin line are as large as at 100%") {
    let state = bentArrow(to: CGPoint(x: 370, y: 340))
    state.userZoomed(to: 0.5)
    return canvas(state: state)
}

#Preview("Arrow bent at 200%: the handles, the guide and the thin line are as large as at 100%") {
    let state = bentArrow(to: CGPoint(x: 370, y: 340))
    state.userZoomed(to: 2)
    return canvas(state: state)
}

#Preview("Arrow bent, Increase Contrast: the thin line and the guide are two points wide") {
    canvas(state: bentArrow(to: CGPoint(x: 370, y: 340)), contrast: true)
}

#Preview("Arrow bent, retina: the lines are a point wide, which is two pixels") {
    canvas(scale: 2, state: bentArrow(to: CGPoint(x: 370, y: 340)))
}

#Preview("Arrow too short to bend: 30 points, so only its two ends have handles") {
    canvas(state: bentArrow(to: nil, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 330, y: 200)))
}

/// Three arrows bent different ways, one of them selected: the arc reaches half as far as the
/// handle, and the head points the way the curve arrives.
@MainActor
private func bentArrows() -> EditorState {
    let strokes = [
        PreviewEditor.Stroke(
            tool: .arrow, from: CGPoint(x: 80, y: 90), to: CGPoint(x: 700, y: 90),
            style: AnnotationStyle(color: .red, width: .thin)),
        PreviewEditor.Stroke(
            tool: .arrow, from: CGPoint(x: 80, y: 230), to: CGPoint(x: 700, y: 230),
            style: AnnotationStyle(color: .blue, width: .medium)),
        PreviewEditor.Stroke(
            tool: .arrow, from: CGPoint(x: 80, y: 420), to: CGPoint(x: 700, y: 420),
            style: AnnotationStyle(color: .green, width: .thick)),
    ]
    let bends = [CGPoint(x: 390, y: 180), CGPoint(x: 250, y: 140), CGPoint(x: 520, y: 300)]
    let state = PreviewEditor.state(strokes: strokes, tool: .select)
    for (index, stroke) in strokes.enumerated() {
        let middle = CGPoint(x: (stroke.from.x + stroke.to.x) / 2, y: stroke.from.y)
        // A click selects it, then the middle handle is there to take hold of.
        state.pointerDown(at: middle)
        state.pointerUp(at: middle, constrained: false)
        state.pointerDown(at: middle)
        state.pointerDragged(to: bends[index], constrained: false)
        state.pointerUp(at: bends[index], constrained: false)
    }
    return state
}

#Preview("Arrows bent: three widths, up and down, the last one selected") {
    canvas(state: bentArrows())
}

#Preview("Arrows bent, dark") {
    canvas(state: bentArrows()).preferredColorScheme(.dark)
}

/// An arrow bent by its middle handle and then reshaped by dragging its tip to `tip`: the control
/// point stays where it was, so the arc changes with the chord (M11.11).
@MainActor
private func reshapedArrow(tip: CGPoint) -> EditorState {
    let state = bentArrow(to: CGPoint(x: 370, y: 340))
    state.pointerDown(at: CGPoint(x: 620, y: 200))
    state.pointerDragged(to: tip, constrained: false)
    state.pointerUp(at: tip, constrained: false)
    return state
}

#Preview("Arrow bent, then its tip dragged up: the control point stays, so the arc deepens") {
    canvas(state: reshapedArrow(tip: CGPoint(x: 620, y: 120)))
}

#Preview("Arrow bent, then its tip dragged past the control point: a hook, the head follows") {
    canvas(state: reshapedArrow(tip: CGPoint(x: 300, y: 260)))
}

#Preview(
    "Arrow bent, its tip dragged right in: a short chord keeps the middle handle and the guide"
) {
    canvas(state: reshapedArrow(tip: CGPoint(x: 150, y: 230)))
}

#Preview("Arrow bent far: the handle is out of the picture, so the arc is cut at its edge") {
    canvas(state: bentArrow(to: CGPoint(x: 370, y: 900)))
}

#Preview("Arrow bent into a hook with the middle handle: nothing is clamped along the line") {
    canvas(state: bentArrow(to: CGPoint(x: 900, y: 330)))
}

// MARK: The two styles of an arrow (M11.12)

/// Three arrows of the three widths in one style, bent when asked; the last one is selected.
@MainActor
private func styledArrows(_ style: ArrowStyle, bent: Bool) -> EditorState {
    let widths: [AnnotationWidth] = [.thin, .medium, .thick]
    let colors: [AnnotationColor] = [.red, .blue, .green]
    let strokes = widths.enumerated().map { index, width in
        PreviewEditor.Stroke(
            tool: .arrow, from: CGPoint(x: 80, y: CGFloat(90 + index * 160)),
            to: CGPoint(x: 700, y: CGFloat(90 + index * 160)),
            style: AnnotationStyle(color: colors[index], width: width, arrowStyle: style))
    }
    let state = PreviewEditor.state(strokes: strokes, tool: .select)
    for (index, stroke) in strokes.enumerated() {
        let middle = CGPoint(x: (stroke.from.x + stroke.to.x) / 2, y: stroke.from.y)
        state.pointerDown(at: middle)
        state.pointerUp(at: middle, constrained: false)
        if bent {
            let handle = CGPoint(x: middle.x + CGFloat(index * 60 - 60), y: middle.y + 110)
            state.pointerDown(at: middle)
            state.pointerDragged(to: handle, constrained: false)
            state.pointerUp(at: handle, constrained: false)
        }
    }
    return state
}

#Preview("Arrow styles: stroked, the three widths") {
    canvas(state: styledArrows(.stroked, bent: false))
}

#Preview("Arrow styles: tapered, the three widths") {
    canvas(state: styledArrows(.tapered, bent: false))
}

#Preview("Arrow styles: tapered, the three widths, bent") {
    canvas(state: styledArrows(.tapered, bent: true))
}

#Preview("Arrow styles: tapered, dark") {
    canvas(state: styledArrows(.tapered, bent: false)).preferredColorScheme(.dark)
}

#Preview("Arrow styles: tapered and bent, selected, with its handles and guide") {
    canvas(state: styledArrows(.tapered, bent: true), contrast: true)
}

// MARK: Step counter (M12.3)

#Preview("Step counter") {
    canvas(state: PreviewEditor.state(strokes: PreviewEditor.steps, tool: .step))
}

#Preview("Step counter, dark") {
    canvas(state: PreviewEditor.state(strokes: PreviewEditor.steps, tool: .step))
        .preferredColorScheme(.dark)
}

#Preview("Step counter: three sizes") {
    canvas(
        state: PreviewEditor.state(
            strokes: [
                PreviewEditor.Stroke(
                    tool: .step, from: CGPoint(x: 150, y: 250), to: CGPoint(x: 150, y: 250),
                    style: AnnotationStyle(color: .red, stepSize: .small)),
                PreviewEditor.Stroke(
                    tool: .step, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 350, y: 250),
                    style: AnnotationStyle(color: .red, stepSize: .medium)),
                PreviewEditor.Stroke(
                    tool: .step, from: CGPoint(x: 580, y: 250), to: CGPoint(x: 580, y: 250),
                    style: AnnotationStyle(color: .red, stepSize: .large)),
            ], tool: .step))
}

#Preview("Step counter: selected with arrow") {
    canvas(state: PreviewEditor.state(strokes: [PreviewEditor.steps[1]], tool: .step))
}

#Preview("Step counter: bent arrow") {
    canvas(state: PreviewEditor.bentStep())
}

#Preview("Step counter: Simplified Chinese") {
    canvas(state: PreviewEditor.state(strokes: PreviewEditor.steps, tool: .step))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Callout: selected, two lines") {
    let state = PreviewEditor.state(tool: .text)
    state.setTextBackground(.callout)
    state.pointerDown(at: CGPoint(x: 310, y: 75))
    state.textChanged(to: "Start here\n从这里开始")
    state.endTextEditing()
    if let point = state.selectedAnnotation?.callout?.point {
        state.pointerDown(at: point)
        state.pointerUp(at: CGPoint(x: 180, y: 240), constrained: false)
    }
    return canvas(state: state, page: true)
}

#Preview("Callout: typing, dark") {
    let note = PreviewEditor.words(
        "看这里", at: CGPoint(x: 330, y: 160),
        style: AnnotationStyle(color: .yellow, textBackground: .callout))
    return canvas(state: PreviewEditor.state(dragging: note), page: true, dark: true)
        .preferredColorScheme(.dark)
}
