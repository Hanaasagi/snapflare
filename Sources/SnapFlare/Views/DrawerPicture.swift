import AppKit
import SwiftUI

/// The picture of a tile of the drawer: the screenshot, filling a box of the tile's size from its
/// center, with rounded corners and a one point outline (F-013 "外观").
///
/// The tile draws it on the drawer, and a drag out of the tile carries the same picture away with
/// the pointer, so the two cannot come to differ.
struct DrawerPicture: View {
    /// The thumbnail, or nil while it is being decoded: the box is empty then.
    let picture: CGImage?

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DrawerGeometry.pictureRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            Color(nsColor: .controlBackgroundColor)
            if let picture {
                // The picture fills the box from its center and cuts off what sticks out, and
                // never stretches.
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            }
        }
        .frame(width: DrawerGeometry.tileWidth, height: DrawerGeometry.tileHeight)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.gray.opacity(0.4), lineWidth: 1))
    }

    /// What follows the pointer when a tile is dragged away: the picture alone, with no buttons,
    /// ring, check or time, at the size it has on the drawer. `scale` is the pixels per point of
    /// the screen it is shown on.
    @MainActor
    static func dragImage(of picture: CGImage?, scale: CGFloat) -> NSImage? {
        let renderer = ImageRenderer(content: DrawerPicture(picture: picture))
        renderer.scale = scale
        return renderer.nsImage
    }
}

// MARK: - Previews

/// Pictures in a row on the drawer's material, as the tiles of the drawer draw them.
private struct DrawerPicturesPreview: View {
    let pictures: [CGImage?]

    var body: some View {
        HStack(spacing: DrawerGeometry.tileSpacing) {
            ForEach(Array(pictures.enumerated()), id: \.offset) { _, picture in
                DrawerPicture(picture: picture)
            }
        }
        .padding(14)
        .background(.regularMaterial)
    }
}

/// What the pointer carries in a drag, next to the picture it was made from, at two pixels per
/// point, over a window that is not the drawer's.
private struct DrawerDragImagePreview: View {
    let picture: CGImage?

    var body: some View {
        HStack(spacing: 24) {
            DrawerPicture(picture: picture)
            if let image = DrawerPicture.dragImage(of: picture, scale: 2) {
                Image(nsImage: image)
            }
        }
        .padding(24)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

#Preview("Picture, light") {
    DrawerPicturesPreview(pictures: Array(PreviewDrawer.pictures.prefix(3)))
        .environment(\.colorScheme, .light)
}

#Preview("Picture, dark") {
    DrawerPicturesPreview(pictures: Array(PreviewDrawer.pictures.prefix(3)))
        .environment(\.colorScheme, .dark)
}

#Preview("Picture, very bright and very dark screenshots") {
    DrawerPicturesPreview(pictures: [PreviewShots.plain(1).image, PreviewShots.plain(0).image])
}

#Preview("Picture, wide, tall and tiny pictures") {
    DrawerPicturesPreview(
        pictures: [
            PreviewShots.desktop(width: 448, height: 60).image,
            PreviewShots.desktop(width: 60, height: 448).image,
            PreviewShots.desktop(width: 24, height: 16).image,
            PreviewShots.desktop(width: 448, height: 448).image,
        ])
}

#Preview("Picture, not decoded yet") {
    DrawerPicturesPreview(pictures: [nil, PreviewDrawer.pictures[0]])
}

#Preview("Drag image, light") {
    DrawerDragImagePreview(picture: PreviewDrawer.pictures[1])
        .environment(\.colorScheme, .light)
}

#Preview("Drag image, dark") {
    DrawerDragImagePreview(picture: PreviewDrawer.pictures[1])
        .environment(\.colorScheme, .dark)
}
