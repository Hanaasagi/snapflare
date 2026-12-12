import SwiftUI

/// The canvas as the editor shows it, in its scroll view, for the previews of the decoration.
private struct DecoratedCanvas: NSViewRepresentable {
    let state: EditorState
    let shot: Shot

    func makeNSView(context: Context) -> EditorScrollView {
        EditorScrollView(canvas: EditorCanvasView(shot: shot, state: state), state: state)
    }

    func updateNSView(_ view: EditorScrollView, context: Context) {}
}

/// `shot` with its four corners cut away, as the picture of a window has them: what is outside
/// the round corners is transparent.
@MainActor
private func windowShaped(_ shot: Shot, radius: CGFloat = 24) -> Shot {
    let width = shot.image.width
    let height = shot.image.height
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    let corner = radius * shot.scale
    context.addPath(
        CGPath(roundedRect: bounds, cornerWidth: corner, cornerHeight: corner, transform: nil))
    context.clip()
    context.draw(shot.image, in: bounds)
    return Shot(image: context.makeImage()!, scale: shot.scale)
}

/// The made-up page of writing of 800 × 500 points with the sample annotations on it, in
/// `decoration`, in a window large enough to show the whole of it at 100%. As the picture of a
/// window when `window` is on: with transparent corners.
@MainActor
private func decorated(
    _ decoration: DecorationStyle = .standard, scale: CGFloat = 1, dark: Bool = false,
    wallpaper: WallpaperState = .ready(PreviewEditor.wallpaper()), decorating: Bool = true,
    crop: CGRect? = nil, tool: EditorTool = .arrow, window: Bool = false,
    customImage: CGImage? = nil
) -> some View {
    let viewport = CGSize(width: 1000, height: 720)
    let page = PreviewPage.shot(scale: scale, blank: false, dark: dark)
    let shot = window ? windowShaped(page) : page
    let state = PreviewEditor.state(
        viewport: viewport, strokes: PreviewEditor.sample, crop: crop, tool: tool,
        pixelScale: scale, decoration: decoration, decorated: decorating, wallpaper: wallpaper,
        customImage: customImage)
    return DecoratedCanvas(state: state, shot: Shot(image: shot.image, scale: scale))
        .frame(width: viewport.width, height: viewport.height)
}

#Preview("Decorated: the standard gradient") {
    decorated()
}

#Preview("Decorated: the standard gradient, dark") {
    decorated(dark: true).preferredColorScheme(.dark)
}

#Preview("Decorated: nothing behind, the squares show") {
    decorated(DecorationStyle(background: .transparent))
}

#Preview("Decorated: nothing behind, dark") {
    decorated(DecorationStyle(background: .transparent), dark: true)
        .preferredColorScheme(.dark)
}

#Preview("Decorated: a plain color, square corners, no shadow") {
    decorated(DecorationStyle(background: .solid(.silver), cornerRadius: 0, shadow: 0))
}

#Preview("Decorated: a dark color, the largest shadow") {
    decorated(DecorationStyle(background: .solid(.charcoal), margin: 72, shadow: 100))
}

#Preview("Decorated: the wallpaper") {
    decorated(DecorationStyle(background: .wallpaper))
}

#Preview("Decorated: the wallpaper was chosen and is gone, the standard gradient") {
    decorated(DecorationStyle(background: .wallpaper), wallpaper: .unavailable)
}

#Preview("Decorated: a picture of one's own") {
    decorated(DecorationStyle(background: .customImage), customImage: PreviewEditor.ownPicture())
}

#Preview("Decorated: a picture of one's own, dark") {
    decorated(
        DecorationStyle(background: .customImage), dark: true,
        customImage: PreviewEditor.ownPicture()
    )
    .preferredColorScheme(.dark)
}

#Preview("Decorated: a tall picture of one's own, cut to the shape") {
    decorated(
        DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture(width: 500, height: 1400))
}

#Preview("Decorated: a small picture of one's own, enlarged and blurred") {
    decorated(
        DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture(width: 160, height: 100))
}

#Preview("Decorated: a picture of one's own, a Retina screenshot") {
    decorated(
        DecorationStyle(background: .customImage), scale: 2,
        customImage: PreviewEditor.ownPicture())
}

#Preview("Decorated: a picture of one's own, the window with transparent corners") {
    decorated(
        DecorationStyle(background: .customImage), window: true,
        customImage: PreviewEditor.ownPicture())
}

#Preview("Decorated: a picture that is see-through in places is on white, as it is saved") {
    decorated(
        DecorationStyle(background: .customImage),
        customImage: PreviewEditor.seeThroughPicture())
}

#Preview("Decorated: a picture of one's own was chosen and is gone, the standard gradient") {
    decorated(DecorationStyle(background: .customImage))
}

#Preview("Decorated: no margin") {
    decorated(DecorationStyle(margin: 0, cornerRadius: 16, shadow: 60))
}

#Preview("Decorated: the largest margin") {
    decorated(DecorationStyle(margin: 160))
}

#Preview("Decorated: the largest corners") {
    decorated(DecorationStyle(cornerRadius: 32))
}

#Preview("Decorated: corners larger than half of a small picture") {
    decorated(
        DecorationStyle(cornerRadius: 32), crop: CGRect(x: 100, y: 60, width: 50, height: 36))
}

#Preview("Decorated: the picture of a window, with transparent corners") {
    decorated(window: true)
}

#Preview("Decorated: the picture of a window, with nothing behind") {
    decorated(DecorationStyle(background: .transparent), window: true)
}

#Preview("Decorated: a margin smaller than the shadow reaches") {
    decorated(DecorationStyle(background: .solid(.white), margin: 10, shadow: 90))
}

#Preview("Decorated: a Retina screenshot") {
    decorated(scale: 2)
}

#Preview("Decorated: after a crop") {
    decorated(crop: CGRect(x: 100, y: 60, width: 520, height: 330))
}

#Preview("The crop tool shows the picture without the decoration") {
    decorated(tool: .crop)
}

#Preview("The decoration is off") {
    decorated(decorating: false)
}
