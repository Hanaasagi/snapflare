import SwiftUI

/// What stands for the canvas of an editor window behind the handle: a picture on its gray.
private struct CanvasStandIn: View {
    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            Image(decorative: PreviewEditor.wallpaper(width: 756, height: 500), scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 6, y: 2)
                .padding(24)
        }
    }
}

/// The right of an editor window, under its bars, at one moment of the interaction: the handle
/// down, up, with the pointer on it, or with the panel out and the handle at its edge. The
/// handle is as tall as the window under the bars, and that is what its curve is made for.
private struct WindowRight: View {
    var isShown = true
    var isHovered = false
    var isPanelOut = false
    var width: CGFloat = 848
    var height: CGFloat = 548
    /// The picture of the user's own that the window has, and is the background when the panel
    /// shows it so.
    var customImage: CGImage?

    var body: some View {
        ZStack(alignment: .trailing) {
            CanvasStandIn()
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                EdgeHandleArt(isShown: isShown, isPanelOut: isPanelOut, isHovered: isHovered)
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

#Preview("Edge handle: the panel is out, and the handle is at its side") {
    WindowRight(isPanelOut: true)
}

#Preview("Edge handle: the panel is out, dark") {
    WindowRight(isPanelOut: true).preferredColorScheme(.dark)
}

#Preview("Edge handle: the panel is out, the pointer is on the handle") {
    WindowRight(isHovered: true, isPanelOut: true)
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

/// The handle alone, close up, in each state it has, side by side, on the gray of the canvas
/// and on the picture, each as tall as a window that is not large.
private struct Closeup: View {
    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            labelled("Down", isShown: false, isHovered: false, isPanelOut: false)
            labelled("Up", isShown: true, isHovered: false, isPanelOut: false)
            labelled("Pointer on it", isShown: true, isHovered: true, isPanelOut: false)
            labelled("Panel out", isShown: true, isHovered: false, isPanelOut: true)
            labelled("Panel out, pointer on it", isShown: true, isHovered: true, isPanelOut: true)
        }
        .padding(24)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private func labelled(
        _ title: String, isShown: Bool, isHovered: Bool, isPanelOut: Bool
    ) -> some View {
        VStack(spacing: 10) {
            ZStack(alignment: .trailing) {
                Rectangle().fill(Color(nsColor: .controlBackgroundColor))
                EdgeHandleArt(isShown: isShown, isPanelOut: isPanelOut, isHovered: isHovered)
                    .frame(width: EdgeHandleGeometry.depth)
            }
            .frame(width: 96, height: 280)
            .overlay(Rectangle().stroke(Color.secondary.opacity(0.4), lineWidth: 0.5))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 96)
        }
    }
}

#Preview("Edge handle: each state, close up") {
    Closeup()
}

#Preview("Edge handle: each state, close up, dark") {
    Closeup().preferredColorScheme(.dark)
}
