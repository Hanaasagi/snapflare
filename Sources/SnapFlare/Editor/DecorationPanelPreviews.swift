import SwiftUI

/// The panel of the decoration as the editor shows it, high enough for everything in it.
@MainActor
private func panel(
    decoration: DecorationStyle? = nil, decorated: Bool = true,
    wallpaper: WallpaperState = .ready(PreviewEditor.wallpaper(width: 756, height: 204)),
    imageSize: CGSize = CGSize(width: 800, height: 500), pixelScale: CGFloat = 1
) -> some View {
    DecorationPanel(
        state: PreviewEditor.state(
            imageSize: imageSize, pixelScale: pixelScale, decoration: decoration,
            decorated: decorated, panel: true, wallpaper: wallpaper)
    )
    .frame(height: 720)
}

#Preview("Decoration panel") {
    panel()
}

#Preview("Decoration panel, dark") {
    panel().preferredColorScheme(.dark)
}

#Preview("Decoration panel, Simplified Chinese") {
    panel().environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel, Simplified Chinese, dark") {
    panel()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

#Preview("Decoration panel: off, the controls are dimmed") {
    panel(decorated: false)
}

#Preview("Decoration panel: off, dark") {
    panel(decorated: false).preferredColorScheme(.dark)
}

#Preview("Decoration panel: a plain color") {
    panel(decoration: DecorationStyle(background: .solid(.charcoal), margin: 96, shadow: 70))
}

#Preview("Decoration panel: a color of one's own is the background") {
    panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
}

#Preview("Decoration panel: a color of one's own, dark") {
    panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
        .preferredColorScheme(.dark)
}

#Preview("Decoration panel: a color of one's own, Simplified Chinese") {
    panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel: a light color of one's own") {
    panel(decoration: DecorationStyle(background: .custom(DecorationColor(250, 240, 120))))
}

#Preview("Decoration panel: a dark color of one's own, dark") {
    panel(decoration: DecorationStyle(background: .custom(DecorationColor(10, 10, 12))))
        .preferredColorScheme(.dark)
}

#Preview("Decoration panel: a color of one's own that is kept, and another background") {
    panel(
        decoration: DecorationStyle(
            background: .solid(.green), customColor: DecorationColor(250, 190, 20)))
}

#Preview("Decoration panel: a color of one's own that is kept, dark") {
    panel(
        decoration: DecorationStyle(
            background: .gradient(.rose), customColor: DecorationColor(250, 190, 20))
    )
    .preferredColorScheme(.dark)
}

#Preview("Decoration panel: nothing behind, no corners, no shadow") {
    panel(
        decoration: DecorationStyle(
            background: .transparent, margin: 24, cornerRadius: 0, shadow: 0))
}

#Preview("Decoration panel: the wallpaper") {
    panel(decoration: DecorationStyle(background: .wallpaper))
}

#Preview("Decoration panel: the wallpaper, dark") {
    panel(decoration: DecorationStyle(background: .wallpaper))
        .preferredColorScheme(.dark)
}

#Preview("Decoration panel: getting the wallpaper") {
    panel(decoration: DecorationStyle(background: .wallpaper), wallpaper: .fetching(previous: nil))
}

#Preview("Decoration panel: the wallpaper is being got again") {
    panel(
        decoration: DecorationStyle(background: .wallpaper),
        wallpaper: .fetching(previous: PreviewEditor.wallpaper(width: 756, height: 204)))
}

#Preview("Decoration panel: no wallpaper to be had") {
    panel(decoration: DecorationStyle(background: .wallpaper), wallpaper: .unavailable)
}

#Preview("Decoration panel: no wallpaper to be had, Simplified Chinese") {
    panel(decoration: DecorationStyle(background: .wallpaper), wallpaper: .unavailable)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel: the margin was reduced, a large picture") {
    panel(
        imageSize: CGSize(width: 5200, height: 3800), pixelScale: 2)
}

#Preview("Decoration panel: the margin was reduced, Simplified Chinese") {
    panel(imageSize: CGSize(width: 5200, height: 3800), pixelScale: 2)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel: the margin is less than the shadow reaches") {
    panel(decoration: DecorationStyle(margin: 8, shadow: 80))
}

#Preview("Decoration panel: the largest numbers") {
    panel(decoration: DecorationStyle(margin: 160, cornerRadius: 32, shadow: 100))
}
