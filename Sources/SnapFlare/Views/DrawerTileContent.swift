import SwiftUI

/// What one tile of the drawer looks like (F-013 "外观"): the picture, the ring around it when it
/// is selected, the buttons and the check on it, and the time under it.
///
/// The view fills a slot: the cell of the tile, `DrawerGeometry.tileWidth` by `cellHeight`, with
/// `rowInset` around it, which is the room the selection ring needs. It only draws. The pointer,
/// the keys and the clicks belong to `DrawerStripView`, which puts the slots in a row and tells
/// each what to show; the buttons are drawn where `DrawerGeometry` says they are, which is also
/// where the clicks are taken.
struct DrawerTileContent: View {
    /// How dark the buttons are. They are dark with a white symbol on every screenshot, so they
    /// read on a white one and on a black one.
    static let buttonOpacity = 0.74
    /// How large the pin on the pin button is, in points: the pin of the bars (`EditorIcon.pin`),
    /// a line of 1.3 points, which is the weight of the symbols of the system on the buttons beside
    /// it.
    static let pinGlyphSize: CGFloat = 16
    /// How much of its color the plate under the time of a tile that is not selected has.
    private static let plateOpacity = 0.6
    private static let checkColor = Color(red: 0.204, green: 0.780, blue: 0.349)
    private static let warningColor = Color(red: 1, green: 0.624, blue: 0.039)

    /// The slot of a tile: its cell and the room around it.
    static var slotSize: CGSize {
        CGSize(
            width: DrawerGeometry.tileWidth + 2 * DrawerGeometry.rowInset,
            height: DrawerGeometry.cellHeight + 2 * DrawerGeometry.rowInset)
    }

    let record: RecentRecord
    /// The thumbnail, or nil while it is being decoded.
    let picture: CGImage?
    var isSelected = false
    var buttons = DrawerGeometry.Buttons.none
    /// Copying has succeeded: the picture is dimmed and shows a check.
    var isChecked = false
    let now: Date

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme

    private var pictureShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: DrawerGeometry.pictureRadius, style: .continuous)
    }

    var body: some View {
        VStack(spacing: DrawerGeometry.captionGap) {
            pictureBox
            caption
        }
        .frame(width: DrawerGeometry.tileWidth, height: DrawerGeometry.cellHeight)
        .padding(DrawerGeometry.rowInset)
        // What VoiceOver reads is the strip, with an element for each tile.
        .accessibilityHidden(true)
    }

    // MARK: Picture

    private var pictureBox: some View {
        // The picture is the one a drag out of the tile carries away (`DrawerPicture`).
        ZStack {
            DrawerPicture(picture: record.isDamaged ? nil : picture)
            if record.isDamaged { damagedPlaceholder }
        }
        .overlay { if isChecked { checkOverlay.clipShape(pictureShape) } }
        .overlay(alignment: .topTrailing) { buttonRow }
        .overlay { if isSelected { ring } }
    }

    private var damagedPlaceholder: some View {
        VStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24))
                .foregroundStyle(Self.warningColor)
            Text("recents.damaged.title", bundle: .snapflare)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    /// The ring is outside the picture: `selectionGap` away from it, and `selectionWidth` thick.
    /// It is a border drawn inside a frame that is larger than the picture by a whole number of
    /// points on each side, so that on a display of one pixel per point it is as sharp as on
    /// any other.
    private var ring: some View {
        let reach = DrawerGeometry.selectionGap + DrawerGeometry.selectionWidth
        return RoundedRectangle(
            cornerRadius: DrawerGeometry.pictureRadius + reach, style: .continuous
        )
        .strokeBorder(Color.accentColor, lineWidth: DrawerGeometry.selectionWidth)
        .frame(
            width: DrawerGeometry.tileWidth + 2 * reach,
            height: DrawerGeometry.tileHeight + 2 * reach)
    }

    private var checkOverlay: some View {
        VStack(spacing: 2) {
            Image(systemName: "checkmark")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Self.checkColor)
            Text("recents.action.copied", bundle: .snapflare)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: DrawerGeometry.tileWidth, height: DrawerGeometry.tileHeight)
        .background(Color.black.opacity(0.45))
    }

    // MARK: Buttons

    /// What the tile shows in its corner: Copy, Pin and Delete, only Delete on a damaged tile,
    /// nothing when the mouse does not have the tile.
    private var buttonRow: some View {
        HStack(spacing: DrawerGeometry.buttonSpacing) {
            if buttons == .copyPinAndDelete {
                button(.symbol("doc.on.doc"))
                button(.icon(.pin, size: Self.pinGlyphSize))
            }
            if buttons != .none { button(.symbol("trash")) }
        }
        .padding(.top, DrawerGeometry.buttonInset)
        .padding(.trailing, DrawerGeometry.buttonInset)
    }

    /// What is drawn on a button: a symbol of the system, or a picture of the bars.
    private enum Glyph {
        case symbol(String)
        case icon(EditorIcon, size: CGFloat)
    }

    @ViewBuilder
    private func glyphView(_ glyph: Glyph) -> some View {
        switch glyph {
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 13, weight: .semibold))
        case .icon(let icon, let size):
            EditorIconView(icon: icon, size: size)
        }
    }

    private func button(_ glyph: Glyph) -> some View {
        glyphView(glyph)
            .foregroundStyle(.white)
            .frame(width: DrawerGeometry.buttonSize, height: DrawerGeometry.buttonSize)
            .background(
                RoundedRectangle(cornerRadius: DrawerGeometry.buttonRadius, style: .continuous)
                    .fill(Color.black.opacity(Self.buttonOpacity)))
    }

    // MARK: Caption

    /// The plate under the time of a tile that is not selected: white on a light drawer and black
    /// on a dark one, the color that the text is not. The glass of the strip is Clear, which is
    /// what is behind it and does not light or darken itself for the appearance, so a time that
    /// was written on the glass would be dark on a dark desktop in the light appearance and the
    /// other way round. On the plate it reads on any desktop.
    private var plate: Color {
        (scheme == .dark ? Color.black : Color.white).opacity(Self.plateOpacity)
    }

    /// The time, on a capsule that every tile has and that is the accent color on the selected
    /// one. The others have a plate (`plate`) and the text in the primary color. The capsule is
    /// as wide as its text, and cut off at the end when the text is longer than the tile.
    private var caption: some View {
        HStack(spacing: 0) {
            Text(DrawerText.caption(of: record, now: now, locale: locale))
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 8)
                .frame(height: DrawerGeometry.captionHeight)
                .background {
                    if isSelected {
                        Capsule().fill(Color.accentColor)
                    } else {
                        Capsule().fill(plate)
                    }
                }
        }
        .frame(width: DrawerGeometry.tileWidth, height: DrawerGeometry.captionHeight)
    }
}

// MARK: - Previews

/// Tiles in a row on the drawer's material, each in the state its entry says.
private struct DrawerTilesPreview: View {
    struct Entry {
        var secondsAgo: TimeInterval = 120
        /// Nil is a picture that is not decoded yet.
        var picture: CGImage?
        var isDamaged = false
        var buttons = DrawerGeometry.Buttons.none
        var isChecked = false
    }

    /// The states of a tile, one after the other: plain, hovered, copied, an age that is a date,
    /// not decoded yet, damaged, and one more plain.
    static let states: [Entry] = [
        Entry(picture: PreviewDrawer.pictures[0]),
        Entry(secondsAgo: 150, picture: PreviewDrawer.pictures[1], buttons: .copyPinAndDelete),
        Entry(secondsAgo: 7200, picture: PreviewDrawer.pictures[0], isChecked: true),
        Entry(secondsAgo: 3 * 86400, picture: PreviewDrawer.pictures[3]),
        Entry(secondsAgo: 600, picture: nil),
        Entry(secondsAgo: 900, isDamaged: true, buttons: .deleteOnly),
        Entry(secondsAgo: 1200, picture: PreviewDrawer.pictures[2]),
    ]

    let entries: [Entry]
    var selectedIndex: Int?
    /// Whether the tiles are on the material. Without it they are on nothing, for a desktop to be
    /// put behind them, as Clear glass has whatever is on the desktop behind the tiles.
    var onMaterial = true

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                DrawerTileContent(
                    record: PreviewDrawer.record(
                        secondsAgo: entry.secondsAgo, damaged: entry.isDamaged),
                    picture: entry.picture, isSelected: index == selectedIndex,
                    buttons: entry.buttons, isChecked: entry.isChecked, now: Date())
            }
        }
        .padding(14)
        .background { if onMaterial { Rectangle().fill(.regularMaterial) } }
    }
}

/// The tiles over a white desktop, a gray one and a black one, as they are on glass that is Clear:
/// the time is on a plate that holds it up over each of them.
private struct DrawerTilesOnDesktops: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([Color.white, Color(white: 0.5), Color.black], id: \.self) { desktop in
                DrawerTilesPreview(
                    entries: Array(DrawerTilesPreview.states.prefix(4)), selectedIndex: 1,
                    onMaterial: false
                )
                .background(desktop)
            }
        }
    }
}

#Preview("Tiles, light") {
    DrawerTilesPreview(entries: DrawerTilesPreview.states, selectedIndex: 0)
        .environment(\.colorScheme, .light)
}

#Preview("Tiles, dark") {
    DrawerTilesPreview(entries: DrawerTilesPreview.states, selectedIndex: 3)
        .environment(\.colorScheme, .dark)
}

#Preview("Tiles, over a white, a gray and a black desktop") {
    DrawerTilesOnDesktops().environment(\.colorScheme, .light)
}

#Preview("Tiles, over a white, a gray and a black desktop, dark") {
    DrawerTilesOnDesktops().environment(\.colorScheme, .dark)
}

#Preview("Tiles, 简体中文") {
    DrawerTilesPreview(entries: DrawerTilesPreview.states, selectedIndex: 6)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Tiles, very bright and very dark screenshots") {
    let white = PreviewShots.plain(1).image
    let black = PreviewShots.plain(0).image
    DrawerTilesPreview(
        entries: [
            .init(picture: white, buttons: .copyPinAndDelete),
            .init(picture: black, buttons: .copyPinAndDelete),
            .init(picture: white), .init(picture: black),
        ], selectedIndex: 1)
}

#Preview("Tiles, wide, tall and tiny pictures") {
    DrawerTilesPreview(
        entries: [
            .init(picture: PreviewShots.desktop(width: 448, height: 60).image),
            .init(picture: PreviewShots.desktop(width: 60, height: 448).image),
            .init(picture: PreviewShots.desktop(width: 24, height: 16).image),
            .init(picture: PreviewShots.desktop(width: 448, height: 448).image),
        ], selectedIndex: 2)
}

#Preview("Tiles, long English time texts") {
    DrawerTilesPreview(
        entries: [
            .init(secondsAgo: 6 * 86400 + 3600, picture: PreviewDrawer.pictures[0]),
            .init(secondsAgo: 6 * 86400 + 7200, picture: PreviewDrawer.pictures[1]),
            .init(secondsAgo: 5 * 86400, picture: PreviewDrawer.pictures[0]),
        ], selectedIndex: 0
    )
    .environment(\.locale, Locale(identifier: "en_US"))
}
