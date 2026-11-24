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

/// A canvas of `imageSize` points, wide enough that a normal image fits at 100%.
@MainActor
private func canvas(
    imageSize: CGSize = CGSize(width: 800, height: 500), scale: CGFloat = 1,
    viewport: CGSize = CGSize(width: 900, height: 560), state: EditorState? = nil
) -> some View {
    let shot = PreviewShots.desktop(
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
