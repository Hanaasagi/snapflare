import AppKit
import SwiftUI

/// One tile of the list of recent screenshots as the popover shows it: `RecentTileContent` draws
/// it, and `RecentTileEventView` on top of it takes the mouse. See F-010.
struct RecentTile: View {
    /// What the tile asks of whoever owns the screenshot.
    struct Actions {
        /// Opens the screenshot in the editor.
        var edit: @MainActor () -> Void = {}
        var copy: @MainActor () -> Void = {}
        var delete: @MainActor () -> Void = {}
        /// What a drag out carries. Nil when the record is gone.
        var makePromise: @MainActor () -> NSFilePromiseProvider? = { nil }
    }

    let item: RecentItem
    let style: RecentTileGeometry.Style
    let now: Date
    /// Copy shows a check mark for a moment after a copy.
    var isCopied = false
    var actions = Actions()

    @State private var isHovering = false
    @Environment(\.locale) private var locale

    var body: some View {
        RecentTileContent(
            item: item, style: style, now: now, isHovering: isHovering, isCopied: isCopied
        )
        .overlay {
            RecentTileEvents(
                style: style, isDamaged: item.isDamaged, texts: texts, handlers: handlers)
        }
    }

    private var texts: RecentTileEventView.Texts {
        RecentTileEventView.Texts(
            label: RecentsText.accessibilityLabel(of: item, now: now, locale: locale),
            tooltip: RecentsText.tooltip(of: item, now: now, locale: locale),
            edit: RecentsText.string("recents.action.edit", locale: locale),
            copy: RecentsText.string(
                isCopied ? "recents.action.copied" : "recents.action.copy", locale: locale),
            delete: RecentsText.string("recents.action.delete", locale: locale),
            deleteTooltip: RecentsText.string("recents.action.delete.help", locale: locale))
    }

    private var handlers: RecentTileEventView.Handlers {
        let hovering = $isHovering
        let actions = actions
        let thumbnail = item.details?.thumbnail
        let style = style
        return RecentTileEventView.Handlers(
            hoverChanged: { hovering.wrappedValue = $0 },
            edit: { actions.edit() },
            copy: { actions.copy() },
            delete: { actions.delete() },
            // A click on the picture does what the Edit button does.
            click: { actions.edit() },
            makePromise: { actions.makePromise() },
            makeDragImage: { size, scale in
                guard let thumbnail else { return nil }
                let renderer = ImageRenderer(
                    content: RecentTilePicture(thumbnail: thumbnail, style: style)
                        .frame(width: size.width, height: size.height))
                renderer.scale = scale
                return renderer.nsImage
            })
    }
}
