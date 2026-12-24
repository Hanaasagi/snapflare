import SwiftUI

/// A drawing of the menu behind the menu bar icon, for looking at it in Xcode (F-022, L3).
///
/// The real menu is an `NSMenu`, which has no Preview: the system draws it. What is drawn here is
/// the same content — the items of `MenuBarMenu`, their names from the String Catalog, their
/// pictures from the asset catalog and the keys beside them — laid out as the system lays a menu
/// out. It is a picture for review, not a view the app puts on screen; the real thing is looked at
/// on the real screen (L4).
struct MenuBarMenuDrawing: View {
    let menu: MenuBarMenu
    /// The item the pointer is on, if any: the system fills that row with the accent color.
    var highlighted: MenuBarAction?

    /// The size of the picture beside an item, as the controller gives it.
    private static let iconSide: CGFloat = 16
    private static let rowHeight: CGFloat = 22
    private static let width: CGFloat = 244

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(menu.entries.enumerated()), id: \.offset) { _, entry in
                switch entry {
                case .separator:
                    Divider().padding(.vertical, 5).padding(.horizontal, 10)
                case .item(let item):
                    row(item)
                }
            }
        }
        .padding(.vertical, 5)
        .frame(width: Self.width, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
    }

    private func row(_ item: MenuBarMenu.Item) -> some View {
        let isOn = highlighted == item.action
        return HStack(spacing: 8) {
            Image(item.icon, bundle: .snapflare)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: Self.iconSide, height: Self.iconSide)
            Text(LocalizedStringKey(item.titleKey), bundle: .snapflare)
            Spacer(minLength: 12)
            if let shortcut = item.shortcut {
                Text(verbatim: shortcut)
                    .foregroundStyle(isOn ? Color.white.opacity(0.8) : Color.secondary)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(isOn ? Color.white : Color.primary)
        .padding(.horizontal, 8)
        .frame(height: Self.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isOn ? Color.accentColor : Color.clear)
        )
        .padding(.horizontal, 5)
    }
}

extension MenuBarMenu {
    /// A menu for previews: the shortcuts of a fresh install, or none at all.
    static func preview(cleared: Bool = false) -> MenuBarMenu {
        make(
            shortcuts: cleared
                ? [:] : [.region: .region, .fullScreen: .fullScreen, .recents: .recents],
            name: { $0.displayString })
    }
}

#Preview("Menu: as a fresh install") {
    MenuBarMenuDrawing(menu: .preview())
        .padding(24)
}

#Preview("Menu: the pointer on Capture") {
    MenuBarMenuDrawing(menu: .preview(), highlighted: .capture)
        .padding(24)
}

#Preview("Menu: dark") {
    MenuBarMenuDrawing(menu: .preview(), highlighted: .recents)
        .padding(24)
        .preferredColorScheme(.dark)
}

#Preview("Menu: no shortcuts set") {
    MenuBarMenuDrawing(menu: .preview(cleared: true))
        .padding(24)
}

#Preview("Menu: no shortcuts set, dark") {
    MenuBarMenuDrawing(menu: .preview(cleared: true))
        .padding(24)
        .preferredColorScheme(.dark)
}

#Preview("Menu: Simplified Chinese") {
    MenuBarMenuDrawing(menu: .preview(), highlighted: .window)
        .padding(24)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Menu: Simplified Chinese, dark") {
    MenuBarMenuDrawing(menu: .preview())
        .padding(24)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
