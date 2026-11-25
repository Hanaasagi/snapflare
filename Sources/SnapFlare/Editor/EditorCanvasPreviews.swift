import SwiftUI

/// The canvas as the editor shows it, for the previews: in its scroll view, which zooms it and
/// puts it in the middle of the window when it is smaller.
private struct CanvasPreview: NSViewRepresentable {
    let state: EditorState
    let shot: Shot

    func makeNSView(context: Context) -> EditorScrollView {
        EditorScrollView(canvas: EditorCanvasView(shot: shot, state: state), state: state)
    }

    func updateNSView(_ view: EditorScrollView, context: Context) {}
}

/// A canvas of `imageSize` points, wide enough that a normal image fits at 100%. With `page` the
/// picture is the made-up page of writing, which is 800 × 500 points whatever `imageSize` says.
@MainActor
private func canvas(
    imageSize: CGSize = CGSize(width: 800, height: 500), scale: CGFloat = 1,
    viewport: CGSize = CGSize(width: 900, height: 560), state: EditorState? = nil,
    page: Bool = false
) -> some View {
    let shot =
        page
        ? PreviewPage.shot(scale: scale)
        : PreviewShots.desktop(
            width: Int(imageSize.width * scale), height: Int(imageSize.height * scale))
    return CanvasPreview(
        state: state
            ?? PreviewEditor.state(
                imageSize: imageSize, viewport: viewport, strokes: PreviewEditor.sample),
        shot: Shot(image: shot.image, scale: scale)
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
    canvas(imageSize: CGSize(width: 160, height: 100), viewport: CGSize(width: 560, height: 280))
}

#Preview("Tall image") {
    canvas(
        imageSize: CGSize(width: 600, height: 3000), viewport: CGSize(width: 560, height: 280))
}

#Preview("Wide image") {
    canvas(
        imageSize: CGSize(width: 6000, height: 400), viewport: CGSize(width: 560, height: 280))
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

#Preview("Pen stroke selected: an outline, no handles") {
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
