import SwiftUI

/// The hover tooltip's card (M12.5, ADR-065): one line of text on the same raised surface as the
/// bars and the attribute card — white in the light appearance, the window color in the dark one —
/// with a hairline edge and continuous corners. The window around it is transparent and gives the
/// shadow, as the launch notice does. It is self-drawn rather than the system tooltip so it shows
/// over the non-activating panels the bars live in, and so it matches the rest of the floating
/// chrome.
struct ToolTipView: View {
    /// The one line the tip says.
    let text: String

    @Environment(\.colorScheme) private var colorScheme

    /// The radius of the corners.
    static let cornerRadius: CGFloat = 8
    /// The size of the text.
    static let fontSize: CGFloat = 12
    /// The room between the text and the edge, sideways.
    static let horizontalPadding: CGFloat = 10
    /// The room between the text and the edge, above and below.
    static let verticalPadding: CGFloat = 5

    var body: some View {
        Text(text)
            .font(.system(size: Self.fontSize, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Self.horizontalPadding)
            .padding(.vertical, Self.verticalPadding)
            .background {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .fill(fill)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }

    /// White in the light appearance, the color of a window in the dark one, as the bar and the
    /// card are: the tip is one family with them, raised above the picture.
    private var fill: Color {
        Color(nsColor: colorScheme == .dark ? .windowBackgroundColor : .controlBackgroundColor)
    }
}

// MARK: Previews

/// A desktop-like ground, so the surface has something to sit over.
private struct TipGround: View {
    var body: some View {
        LinearGradient(
            colors: [Color(white: 0.55), Color(white: 0.35)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

#Preview("Tip: light, short") {
    ToolTipView(text: "Arrow")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .light)
}

#Preview("Tip: dark, short") {
    ToolTipView(text: "Arrow")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .dark)
}

#Preview("Tip: light, with a shortcut") {
    ToolTipView(text: "Undo (⌘Z)")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .light)
}

#Preview("Tip: dark, long sentence") {
    ToolTipView(text: "Copy the image to the clipboard and close (⌘C with nothing selected)")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .dark)
}

#Preview("Tip: light, Simplified Chinese") {
    ToolTipView(text: "把图片复制到剪贴板并关闭（未选中标注时按 ⌘C）")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .light)
}

#Preview("Tip: dark, Simplified Chinese") {
    ToolTipView(text: "移动工具栏")
        .padding(40)
        .background(TipGround())
        .environment(\.colorScheme, .dark)
}
