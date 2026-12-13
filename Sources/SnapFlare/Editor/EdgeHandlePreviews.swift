import SwiftUI

/// What stands for the canvas of an editor window behind the handle: a picture on its gray, or,
/// when the user has zoomed in, a picture that goes to the edge of the window, which is where
/// the handle is.
private struct CanvasStandIn: View {
    /// Whether the picture is larger than the window.
    var fillsTheWindow = false

    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if fillsTheWindow {
                Image(decorative: PreviewEditor.wallpaper(width: 756, height: 500), scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                Image(decorative: PreviewEditor.wallpaper(width: 756, height: 500), scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(radius: 6, y: 2)
                    .padding(24)
            }
        }
    }
}

/// The right of an editor window, under its bars, at one moment of the interaction: the handle
/// down, up, or with the pointer on it, or with the panel out, which is a rectangle with the
/// handle down under it. The handle is as tall as the window under the bars, and that is what
/// its curve is made for.
private struct WindowRight: View {
    var isShown = true
    var isHovered = false
    var isPanelOut = false
    var width: CGFloat = 848
    var height: CGFloat = 548
    /// Whether the picture goes to the edge of the window, as it does zoomed in.
    var fillsTheWindow = false
    /// The picture of the user's own that the window has, and is the background when the panel
    /// shows it so.
    var customImage: CGImage?

    var body: some View {
        ZStack(alignment: .trailing) {
            CanvasStandIn(fillsTheWindow: fillsTheWindow)
            // The handle is at the edge of the window, flush with it, and the panel is over it:
            // a handle that is down is not drawn.
            EdgeHandleArt(
                isShown: isShown && !isPanelOut, isPanelOut: isPanelOut, isHovered: isHovered
            )
            .frame(width: EdgeHandleGeometry.depth)
            if isPanelOut {
                DecorationPanel(
                    state: PreviewEditor.state(
                        decoration: customImage == nil
                            ? nil : DecorationStyle(background: .customImage),
                        decorated: true, panel: true,
                        wallpaper: .ready(PreviewEditor.wallpaper(width: 756, height: 204)),
                        customImage: customImage))
            }
        }
        .frame(width: width, height: height)
    }
}

#Preview("Edge handle: the pointer is at the right edge") {
    WindowRight()
}

#Preview("Edge handle: the pointer is at the right edge, dark") {
    WindowRight().preferredColorScheme(.dark)
}

#Preview("Edge handle: the pointer is on the handle") {
    WindowRight(isHovered: true)
}

#Preview("Edge handle: the pointer is on the handle, dark") {
    WindowRight(isHovered: true).preferredColorScheme(.dark)
}

#Preview("Edge handle: zoomed in, the picture goes to the edge, and the handle is flush with it") {
    WindowRight(fillsTheWindow: true)
}

#Preview("Edge handle: zoomed in, the pointer is on the handle, dark") {
    WindowRight(isHovered: true, fillsTheWindow: true).preferredColorScheme(.dark)
}

#Preview("Edge handle: the panel is out, a rectangle with a line and no handle at its side") {
    WindowRight(isPanelOut: true)
}

#Preview("Edge handle: the panel is out, dark") {
    WindowRight(isPanelOut: true).preferredColorScheme(.dark)
}

#Preview("Edge handle: the panel is out, Simplified Chinese") {
    WindowRight(isPanelOut: true).environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Edge handle: the panel is out, a picture of one's own is the background") {
    WindowRight(isPanelOut: true, customImage: PreviewEditor.ownPicture())
}

#Preview("Edge handle: the panel is out, a picture of one's own, dark") {
    WindowRight(isPanelOut: true, customImage: PreviewEditor.ownPicture())
        .preferredColorScheme(.dark)
}

#Preview("Edge handle: the smallest window, 736 by 360") {
    WindowRight(width: 736, height: 280)
}

#Preview("Edge handle: the smallest window, the panel out") {
    WindowRight(isPanelOut: true, width: 736, height: 280)
}

#Preview("Edge handle: a tall window") {
    WindowRight(height: 900)
}

/// The handle alone, close up, in each state it has that is drawn: down, up, and with the pointer
/// on it, side by side. There is a row for each thing that the lens may be on: the gray of the
/// canvas, white, black, and pictures. It has to be seen on every one of them, in the light
/// appearance and in the dark, which is what its color is for.
private struct Closeup: View {
    private static let states: [(title: String, isShown: Bool, isHovered: Bool)] = [
        ("Down", false, false), ("Up", true, false), ("Pointer on it", true, true),
    ]
    private static let width: CGFloat = 96
    private static let height: CGFloat = 140
    private static let label: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                Color.clear.frame(width: Self.label, height: 1)
                ForEach(Self.states, id: \.title) { state in
                    Text(state.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: Self.width)
                }
            }
            row("The gray of the canvas") { Color(nsColor: .underPageBackgroundColor) }
            row("White") { Color.white }
            row("Black") { Color.black }
            row("A picture") { picture(PreviewEditor.wallpaper(width: 192, height: 280)) }
            row("A picture of one's own") {
                picture(PreviewEditor.ownPicture(width: 192, height: 280))
            }
        }
        .padding(24)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().scaledToFill()
    }

    private func row<Backdrop: View>(
        _ title: String, @ViewBuilder backdrop makeBackdrop: () -> Backdrop
    ) -> some View {
        let backdrop = makeBackdrop()
        return HStack(spacing: 18) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: Self.label, alignment: .trailing)
            ForEach(Self.states, id: \.title) { state in
                ZStack(alignment: .trailing) {
                    backdrop
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    EdgeHandleArt(
                        isShown: state.isShown, isPanelOut: false, isHovered: state.isHovered
                    )
                    .frame(width: EdgeHandleGeometry.depth)
                }
                .frame(width: Self.width, height: Self.height)
                .overlay(Rectangle().stroke(Color.secondary.opacity(0.4), lineWidth: 0.5))
            }
        }
    }
}

#Preview("Edge handle: each state, close up, on what it may be on") {
    Closeup()
}

#Preview("Edge handle: each state, close up, dark") {
    Closeup().preferredColorScheme(.dark)
}
