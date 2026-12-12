import SwiftUI

/// The panel of the decoration as the editor shows it, high enough for everything in it.
@MainActor
private func panel(
    decoration: DecorationStyle? = nil, decorated: Bool = true,
    wallpaper: WallpaperState = .ready(PreviewEditor.wallpaper(width: 756, height: 204)),
    customImage: CGImage? = nil, customImageStatus: CustomImageStatus = .idle,
    imageSize: CGSize = CGSize(width: 800, height: 500), pixelScale: CGFloat = 1
) -> some View {
    DecorationPanel(
        state: PreviewEditor.state(
            imageSize: imageSize, pixelScale: pixelScale, decoration: decoration,
            decorated: decorated, panel: true, wallpaper: wallpaper, customImage: customImage,
            customImageStatus: customImageStatus)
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

// PARKED (custom color entry): the previews of the color of the user's own, which the custom
// swatch showed before it asked for a picture. The panel draws no such color now, so they would
// show a background that no swatch is for. They come back with the entry; see
// `EditorState.pressCustomColorBackground`.
//
// #Preview("Decoration panel: a color of one's own is the background") {
//     panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
// }
//
// #Preview("Decoration panel: a color of one's own, dark") {
//     panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
//         .preferredColorScheme(.dark)
// }
//
// #Preview("Decoration panel: a color of one's own, Simplified Chinese") {
//     panel(decoration: DecorationStyle(background: .custom(DecorationColor(120, 40, 140))))
//         .environment(\.locale, Locale(identifier: "zh-Hans"))
// }
//
// #Preview("Decoration panel: a light color of one's own") {
//     panel(decoration: DecorationStyle(background: .custom(DecorationColor(250, 240, 120))))
// }
//
// #Preview("Decoration panel: a dark color of one's own, dark") {
//     panel(decoration: DecorationStyle(background: .custom(DecorationColor(10, 10, 12))))
//         .preferredColorScheme(.dark)
// }
//
// #Preview("Decoration panel: a color of one's own that is kept, and another background") {
//     panel(
//         decoration: DecorationStyle(
//             background: .solid(.green), customColor: DecorationColor(250, 190, 20)))
// }
//
// #Preview("Decoration panel: a color of one's own that is kept, dark") {
//     panel(
//         decoration: DecorationStyle(
//             background: .gradient(.rose), customColor: DecorationColor(250, 190, 20))
//     )
//     .preferredColorScheme(.dark)
// }

#Preview("Decoration panel: a picture of one's own is the background") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture())
}

#Preview("Decoration panel: a picture of one's own, dark") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture()
    )
    .preferredColorScheme(.dark)
}

#Preview("Decoration panel: a picture of one's own, Simplified Chinese") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture()
    )
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel: a picture that is see-through in places is on white") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.seeThroughPicture())
}

#Preview("Decoration panel: a picture that is see-through in places is on white, dark") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.seeThroughPicture()
    )
    .preferredColorScheme(.dark)
}

#Preview("Decoration panel: a picture of one's own that is kept, and another background") {
    panel(
        decoration: DecorationStyle(background: .gradient(.rose)),
        customImage: PreviewEditor.ownPicture())
}

#Preview("Decoration panel: a picture of one's own that is kept, dark") {
    panel(
        decoration: DecorationStyle(background: .solid(.charcoal)),
        customImage: PreviewEditor.ownPicture()
    )
    .preferredColorScheme(.dark)
}

#Preview("Decoration panel: a picture of one's own that is kept, and the decoration is off") {
    panel(
        decoration: DecorationStyle(background: .customImage), decorated: false,
        customImage: PreviewEditor.ownPicture())
}

#Preview("Decoration panel: a tall picture of one's own") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture(width: 500, height: 1400))
}

#Preview("Decoration panel: a wide picture of one's own") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture(width: 2100, height: 600))
}

#Preview("Decoration panel: a picture of a few pixels") {
    panel(
        decoration: DecorationStyle(background: .customImage),
        customImage: PreviewEditor.ownPicture(width: 3, height: 2))
}

#Preview("Decoration panel: the file was not a picture") {
    panel(customImageStatus: .failed)
}

#Preview("Decoration panel: the file was not a picture, dark") {
    panel(customImageStatus: .failed).preferredColorScheme(.dark)
}

#Preview("Decoration panel: the file was not a picture, Simplified Chinese") {
    panel(customImageStatus: .failed)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Decoration panel: the file was not a picture, and the one before is kept") {
    panel(
        decoration: DecorationStyle(background: .solid(.green)),
        customImage: PreviewEditor.ownPicture(), customImageStatus: .failed)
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
