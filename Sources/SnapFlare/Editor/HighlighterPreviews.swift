import SwiftUI

/// The band of a highlighter as the canvas draws it (M12.7, F-005): the ink on a page of writing
/// and on a window in a dark appearance, the three preset widths, the six inks, a straight band
/// against a freehand one, two passes over one line, and a band that crosses itself. The page and
/// the writing are made up (`PreviewPage`); nothing here comes from the screen.

/// A band along the line of writing with the number `line`.
@MainActor
private func band(
    _ line: Int, from: CGFloat = 40, to: CGFloat = 420, color: AnnotationColor = .yellow,
    width: HighlightWidth = .medium
) -> PreviewEditor.Stroke {
    var style = AnnotationStyle(color: color)
    style.highlightWidth = width
    let y = PreviewPage.lineMiddle(line)
    return PreviewEditor.Stroke(
        tool: .highlight, from: CGPoint(x: from, y: y), to: CGPoint(x: to, y: y), style: style)
}

/// A band drawn by hand along a line, as the mouse wobbles.
@MainActor
private func wobblyBand(_ line: Int, color: AnnotationColor = .yellow) -> PreviewEditor.Stroke {
    let y = PreviewPage.lineMiddle(line)
    let points = stride(from: CGFloat(40), through: CGFloat(420), by: 12).map { x in
        CGPoint(x: x, y: y + 2.5 * sin(x / 17))
    }
    var style = AnnotationStyle(color: color)
    style.highlightWidth = .medium
    return PreviewEditor.Stroke(
        tool: .highlight, from: points[0], to: points[points.count - 1],
        through: Array(points.dropFirst().dropLast()), style: style)
}

@MainActor
private func highlighter(
    _ strokes: [PreviewEditor.Stroke], dark: Bool = false, scale: CGFloat = 1,
    select: CGPoint? = nil
) -> some View {
    canvas(
        scale: scale,
        state: PreviewEditor.state(
            strokes: strokes, tool: select == nil ? .highlight : .select, select: select),
        page: true, dark: dark)
}

#Preview("Highlighter: the three widths on a light page") {
    highlighter([
        band(0, width: .small), band(1, width: .medium), band(2, width: .large),
    ])
}

#Preview("Highlighter: the three widths on a dark page") {
    highlighter(
        [band(0, width: .small), band(1, width: .medium), band(2, width: .large)], dark: true)
}

#Preview("Highlighter: dark appearance") {
    highlighter([band(1), band(3, color: .green)], dark: true)
        .preferredColorScheme(.dark)
}

#Preview("Highlighter: the six inks") {
    highlighter(
        AnnotationKind.highlight.palette.enumerated().map { index, color in
            band(index, color: color)
        })
}

#Preview("Highlighter: straight along a line, and freehand around one") {
    highlighter([band(1), wobblyBand(3)])
}

#Preview("Highlighter: two passes over one line") {
    highlighter([band(1, from: 40, to: 300), band(1, from: 180, to: 420)])
}

#Preview("Highlighter: a band that crosses itself") {
    let a = CGPoint(x: 120, y: 150)
    let b = CGPoint(x: 380, y: 230)
    let c = CGPoint(x: 120, y: 230)
    let d = CGPoint(x: 380, y: 150)
    var style = AnnotationStyle(color: .yellow)
    style.highlightWidth = .medium
    return highlighter([
        PreviewEditor.Stroke(
            tool: .highlight, from: a, to: d, through: [b, c], style: style)
    ])
}

#Preview("Highlighter: selected, the frame is tight and has no handles") {
    highlighter([band(1)], select: CGPoint(x: 200, y: PreviewPage.lineMiddle(1)))
}

#Preview("Highlighter: retina") {
    highlighter([band(1), band(3, color: .orange, width: .large)], scale: 2)
}

#Preview("Highlighter: on a dark page at retina") {
    highlighter([band(1), band(3, color: .green)], dark: true, scale: 2)
}
