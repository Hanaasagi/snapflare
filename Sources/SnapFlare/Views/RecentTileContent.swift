import SwiftUI

/// The empty frame of the picture of a tile: the control background in the shape of the picture,
/// cut off at rounded corners and outlined with a hairline. Whatever is put in it is clipped to
/// it.
private struct RecentPictureFrame<Content: View>: View {
    static var cornerRadius: CGFloat { 6 }

    let style: RecentTileGeometry.Style
    var fill = Color(nsColor: .controlBackgroundColor)
    @ViewBuilder var content: Content

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
    }

    var body: some View {
        box
            .overlay { content }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    /// As wide as it is offered: the hero is a fixed height, a cell keeps its shape.
    @ViewBuilder private var box: some View {
        switch style {
        case .hero:
            fill.frame(height: RecentTileGeometry.heroPictureHeight)
        case .cell:
            fill.aspectRatio(RecentTileGeometry.cellAspectRatio, contentMode: .fit)
        }
    }
}

/// The picture of a tile alone. The hero shows the whole thumbnail, centered, with the control
/// background around it where the shapes differ; a cell fills its box from the center and cuts off
/// what sticks out, never stretching. It is what the tile shows, and the image that follows the
/// cursor when the tile is dragged.
struct RecentTilePicture: View {
    let thumbnail: CGImage
    let style: RecentTileGeometry.Style

    var body: some View {
        RecentPictureFrame(style: style) {
            let image = Image(decorative: thumbnail, scale: 1)
                .resizable()
                .interpolation(.high)
            switch style {
            case .hero: image.scaledToFit()
            case .cell: image.scaledToFill()
            }
        }
    }
}

/// What one tile of the recent screenshots looks like: the picture, the time and the size under
/// it, and on hover a highlighted background with the buttons.
///
/// It only draws. Hover, press, drag and the clicks on the buttons belong to AppKit
/// (`RecentTileEventView`), which sits on top of this view and is hit instead of it, so the
/// popover's window does not decide whether they work. The buttons are drawn where
/// `RecentTileGeometry` says they are, which is also where the clicks are taken.
struct RecentTileContent: View {
    /// How dark the buttons are. They are dark with a white symbol on every screenshot, so they
    /// read on a white one and on a black one.
    private static let buttonOpacity = 0.74

    let item: RecentItem
    let style: RecentTileGeometry.Style
    let now: Date
    /// The cursor is over the tile: it is highlighted and shows its buttons.
    var isHovering = false
    /// Copy shows a check mark, as it does for a moment after a copy.
    var isCopied = false

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture
            caption
        }
        .padding(RecentTileGeometry.pictureInset(for: style))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(isHovering ? 0.08 : 0))
        )
        .overlay(alignment: .topTrailing) { buttons }
        // What VoiceOver reads is the AppKit view on top, with the buttons as its children.
        .accessibilityHidden(true)
    }

    // MARK: Picture

    @ViewBuilder private var picture: some View {
        if let details = item.details {
            RecentTilePicture(thumbnail: details.thumbnail, style: style)
        } else {
            RecentPictureFrame(style: style, fill: Color.secondary.opacity(0.12)) {
                damagedPlaceholder
            }
        }
    }

    private var damagedPlaceholder: some View {
        VStack(spacing: style == .hero ? 6 : 3) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: style == .hero ? 22 : 14))
            Text("recents.damaged.title", bundle: .snapflare)
                .font(.system(size: style == .hero ? 12.5 : 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if style == .hero {
                Text("recents.damaged.message", bundle: .snapflare)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    // MARK: Caption

    private var time: String {
        RecentTimeText.text(for: item.capturedAt, now: now, locale: locale)
    }

    private var size: String? {
        RecentsText.size(of: item, locale: locale)
    }

    @ViewBuilder private var caption: some View {
        switch style {
        case .hero:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(time)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let size {
                    Text(size)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 7)
        case .cell:
            // Smaller text first, a cut-off one only when that does not fit either. The whole
            // text is in the tooltip and the label for VoiceOver.
            VStack(alignment: .leading, spacing: 0) {
                Text(time)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let size {
                    Text(size)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
    }

    // MARK: Buttons

    /// What the tile shows in its corner: nothing at rest, Edit, Copy and Delete on hover, and
    /// only Delete on a damaged one, always.
    @ViewBuilder private var buttons: some View {
        let inset = RecentTileGeometry.buttonInset(for: style)
        HStack(spacing: RecentTileGeometry.buttonSpacing(for: style)) {
            if !item.isDamaged && isHovering {
                button("pencil")
                button(isCopied ? "checkmark" : "doc.on.doc")
            }
            if item.isDamaged || isHovering {
                button("trash")
            }
        }
        .padding(.top, inset)
        .padding(.trailing, inset)
    }

    private func button(_ symbol: String) -> some View {
        let diameter = RecentTileGeometry.buttonDiameter(for: style)
        return Image(systemName: symbol)
            .font(.system(size: style == .hero ? 12 : 10, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(
                RoundedRectangle(cornerRadius: style == .hero ? 6 : 5, style: .continuous)
                    .fill(Color.black.opacity(Self.buttonOpacity))
            )
    }
}

// MARK: - Previews

/// What a tile sits on in the previews: the background of the popover.
private struct TileStage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(10)
            .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// A hero tile and a cell tile for the previews, in the widths they have in the popover.
private func hero(
    _ item: RecentItem = PreviewRecents.item(secondsAgo: 30), isHovering: Bool = false,
    isCopied: Bool = false
) -> some View {
    RecentTileContent(
        item: item, style: .hero, now: Date(), isHovering: isHovering, isCopied: isCopied
    )
    .frame(width: 340)
}

private func cell(
    _ item: RecentItem = PreviewRecents.item(secondsAgo: 30), isHovering: Bool = false,
    isCopied: Bool = false
) -> some View {
    RecentTileContent(
        item: item, style: .cell, now: Date(), isHovering: isHovering, isCopied: isCopied
    )
    .frame(width: 82)
}

#Preview("Hero: at rest, hovering, and after a copy") {
    TileStage {
        VStack(spacing: 8) {
            hero()
            hero(isHovering: true)
            hero(isHovering: true, isCopied: true)
        }
    }
}

#Preview("Cell: at rest, hovering, and after a copy") {
    TileStage {
        HStack(alignment: .top, spacing: 4) {
            cell()
            cell(isHovering: true)
            cell(isHovering: true, isCopied: true)
        }
    }
}

#Preview("Hero: 16:10, wide 3.6:1, portrait, tiny") {
    TileStage {
        VStack(spacing: 8) {
            hero(PreviewRecents.item(secondsAgo: 30, width: 1512, height: 982))
            hero(PreviewRecents.item(secondsAgo: 30, width: 5120, height: 1440))
            hero(PreviewRecents.item(secondsAgo: 30, width: 956, height: 1470))
            hero(PreviewRecents.item(secondsAgo: 30, width: 40, height: 30))
        }
    }
}

#Preview("Cell: 16:10, wide 3.6:1, portrait, tiny") {
    TileStage {
        HStack(alignment: .top, spacing: 4) {
            cell(PreviewRecents.item(secondsAgo: 30, width: 1512, height: 982))
            cell(PreviewRecents.item(secondsAgo: 30, width: 5120, height: 1440))
            cell(PreviewRecents.item(secondsAgo: 30, width: 956, height: 1470))
            cell(PreviewRecents.item(secondsAgo: 30, width: 40, height: 30))
        }
    }
}

#Preview("Cell: times that do not fit") {
    TileStage {
        HStack(alignment: .top, spacing: 4) {
            cell(PreviewRecents.item(secondsAgo: 10 * 60 + 30))
            cell(PreviewRecents.item(secondsAgo: 3 * 3600))
            cell(PreviewRecents.item(secondsAgo: 30 * 86400, width: 12345, height: 12345))
        }
    }
}

#Preview("Damaged: hero and cell, Delete always shown") {
    TileStage {
        VStack(alignment: .leading, spacing: 8) {
            hero(PreviewRecents.item(secondsAgo: 30, damaged: true))
            HStack(alignment: .top, spacing: 4) {
                cell(PreviewRecents.item(secondsAgo: 30, damaged: true))
                cell()
            }
        }
    }
}

#Preview("Buttons on a white and on a black screenshot") {
    TileStage {
        VStack(spacing: 8) {
            hero(PreviewRecents.item(secondsAgo: 30, shot: PreviewShots.plain(1)), isHovering: true)
            hero(PreviewRecents.item(secondsAgo: 30, shot: PreviewShots.plain(0)), isHovering: true)
            HStack(alignment: .top, spacing: 4) {
                cell(
                    PreviewRecents.item(secondsAgo: 30, shot: PreviewShots.plain(1)),
                    isHovering: true)
                cell(
                    PreviewRecents.item(secondsAgo: 30, shot: PreviewShots.plain(0)),
                    isHovering: true)
            }
        }
    }
}

#Preview("Dark appearance") {
    TileStage {
        VStack(alignment: .leading, spacing: 8) {
            hero(isHovering: true)
            HStack(alignment: .top, spacing: 4) {
                cell()
                cell(isHovering: true, isCopied: true)
                cell(PreviewRecents.item(secondsAgo: 30, damaged: true))
            }
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Simplified Chinese") {
    TileStage {
        VStack(alignment: .leading, spacing: 8) {
            hero(isHovering: true)
            HStack(alignment: .top, spacing: 4) {
                cell()
                cell(PreviewRecents.item(secondsAgo: 10 * 60 + 30))
                cell(PreviewRecents.item(secondsAgo: 30, damaged: true))
            }
        }
    }
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
