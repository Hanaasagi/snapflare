import SwiftUI

/// What the list shows when there is no screenshot yet.
struct RecentsEmptyView: View {
    /// The shortcut that takes a screenshot, as it is written for the user: "⌃⌥D". Nil when the
    /// user has removed it.
    let shortcut: String?

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text("recents.empty.title", bundle: .snapflare)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(RecentsText.emptyMessage(shortcut: shortcut, locale: locale))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.top, 22)
        .padding(.bottom, 24)
    }
}

/// The list of recent screenshots when there are some: the title row with Clear, the newest
/// screenshot as a large tile, the others as a strip of small ones, and the hint.
///
/// What a tile is, is up to `tile`, so that the previews and the tests can draw something that
/// takes no part in the mouse handling.
struct RecentShotsList<Tile: View>: View {
    /// The columns of the strip: the limit without the hero.
    private static var stripColumns: Int { RecentStore.limit - 1 }

    let items: [RecentItem]
    let clear: () -> Void
    @ViewBuilder let tile: (_ item: RecentItem, _ style: RecentTileGeometry.Style) -> Tile

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 2) {
                if let hero = items.first {
                    tile(hero, .hero)
                }
                if items.count > 1 {
                    // Four columns even when there are fewer cells, so that a cell is as wide as
                    // in a full strip.
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(
                                .flexible(), spacing: RecentTileGeometry.stripSpacing,
                                alignment: .top),
                            count: Self.stripColumns),
                        alignment: .leading, spacing: RecentTileGeometry.stripSpacing
                    ) {
                        ForEach(items.dropFirst()) { item in
                            tile(item, .cell)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
            Text(RecentsText.hint(limit: RecentStore.limit, locale: locale))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 6)
        }
    }

    private var header: some View {
        HStack {
            Text("recents.title", bundle: .snapflare)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: clear) {
                Text("recents.clear", bundle: .snapflare)
                    .font(.system(size: 12))
            }
            .buttonStyle(.link)
            .help(Text("recents.clear.help", bundle: .snapflare))
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

/// The recent screenshots in the popover: the list, or the empty state. See F-010.
struct RecentShotsView: View {
    @ObservedObject var state: RecentShotsState
    /// How the shortcut that takes a screenshot is written, for the empty state. Nil when the
    /// user has removed it.
    let shortcut: String?
    /// The moment the times are counted from. Nil for the real one, which the times follow while
    /// the popover stays open; a fixed moment is for previews.
    var now: Date?

    /// Closes the popover, which has done its job once a screenshot is opened in the editor.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if state.items.isEmpty {
            RecentsEmptyView(shortcut: shortcut)
        } else if let now {
            list(now: now)
        } else {
            TimelineView(.periodic(from: .now, by: RecentTimeText.refreshInterval)) { context in
                list(now: context.date)
            }
        }
    }

    private func list(now: Date) -> some View {
        RecentShotsList(
            items: state.items,
            clear: { state.clear() },
            tile: { item, style in
                RecentTile(
                    item: item, style: style, now: now, isCopied: state.copiedID == item.id,
                    actions: RecentTile.Actions(
                        edit: {
                            // The editor opens when the original is read, in a moment; the
                            // popover does not wait for it.
                            dismiss()
                            state.edit(item.id)
                        },
                        copy: { state.copy(item.id) },
                        delete: { state.delete(item.id) },
                        makePromise: { state.dragPromise(for: item.id) })
                )
                // The tile under the cursor is another one once an item goes: its hover starts
                // over.
                .id(item.id)
            })
    }
}

// MARK: - Previews

/// The list as it is in the popover: 348 points wide, which is the popover without its padding.
@MainActor private func list(_ items: [RecentItem], shortcut: String? = "⌃⌥D") -> some View {
    RecentShotsView(state: .preview(items: items), shortcut: shortcut)
        .frame(width: 348)
        .background(Color(nsColor: .windowBackgroundColor))
}

#Preview("Empty") { list([]) }

#Preview("Empty, no shortcut set") { list([], shortcut: nil) }

#Preview("1 screenshot") { list(PreviewRecents.items(1)) }

#Preview("2 screenshots") { list(PreviewRecents.items(2)) }

#Preview("5 screenshots") { list(PreviewRecents.items(5)) }

#Preview("A copy was just made: the check mark") {
    let items = PreviewRecents.items(5)
    return RecentShotsView(
        state: .preview(items: items, copiedID: items[0].id), shortcut: "⌃⌥D"
    )
    .frame(width: 348)
    .background(Color(nsColor: .windowBackgroundColor))
}

#Preview("Damaged: the newest, and one in the strip") {
    list([
        PreviewRecents.item(secondsAgo: 20, damaged: true),
        PreviewRecents.item(secondsAgo: 150),
        PreviewRecents.item(secondsAgo: 600, damaged: true),
        PreviewRecents.item(secondsAgo: 3600),
    ])
}

#Preview("Shapes: 16:10, 3.6:1, portrait, tiny") {
    list([
        PreviewRecents.item(secondsAgo: 20, width: 1512, height: 982),
        PreviewRecents.item(secondsAgo: 150, width: 5120, height: 1440),
        PreviewRecents.item(secondsAgo: 600, width: 956, height: 1470),
        PreviewRecents.item(secondsAgo: 2 * 3600, width: 40, height: 30),
        PreviewRecents.item(secondsAgo: 3 * 86400, width: 3000, height: 50),
    ])
}

#Preview("Dark") {
    list(PreviewRecents.items(5)).preferredColorScheme(.dark)
}

#Preview("Empty, dark") {
    list([]).preferredColorScheme(.dark)
}

#Preview("Simplified Chinese") {
    list(PreviewRecents.items(5)).environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Simplified Chinese, empty") {
    list([]).environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Simplified Chinese, empty, no shortcut set") {
    list([], shortcut: nil).environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Empty, no shortcut set, dark") {
    list([], shortcut: nil).preferredColorScheme(.dark)
}
