import SwiftUI

/// What the drawer says when there is no screenshot: which key starts a capture. It fills the
/// empty drawer, `DrawerGeometry.emptySize` large. See F-013.
struct DrawerEmptyCard: View {
    /// The shortcut that starts a capture, as it is written for the user: "⌃⌥D". Nil when the
    /// user has removed it, and the card sends them to Settings.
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
            Text(DrawerText.emptyMessage(shortcut: shortcut, locale: locale))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .frame(width: DrawerGeometry.emptySize.width, height: DrawerGeometry.emptySize.height)
    }
}

// MARK: - Previews

#Preview("Empty card, shortcut set") {
    DrawerEmptyCard(shortcut: "⌃⌥D")
        .background(.regularMaterial)
}

#Preview("Empty card, no shortcut set, dark") {
    DrawerEmptyCard(shortcut: nil)
        .background(.regularMaterial)
        .environment(\.colorScheme, .dark)
}

#Preview("Empty card, 简体中文") {
    DrawerEmptyCard(shortcut: "⌃⌥D")
        .background(.regularMaterial)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
