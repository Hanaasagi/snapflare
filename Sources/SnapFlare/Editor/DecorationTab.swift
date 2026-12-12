import SwiftUI

/// The tab on the left of the panel of the decoration (F-005, M10.3): a handle at the right edge
/// of the window while the panel is away, which goes with the panel as it comes out. The pointer
/// on it brings the panel out, and a click keeps the panel out or lets it go (`EdgeReveal`).
///
/// It shows the picture of the decoration, in the accent color while the picture is decorated, so
/// that a window whose panel is away still says whether what Copy and Save make is decorated. A
/// tab whose panel is kept has a tint of the accent color. The tab does not turn the decoration
/// on or off: the switch of the panel does.
///
/// It only draws, and the mouse is a press area's (`PressArea`), as it is on the swatches.
struct DecorationTab: View {
    @ObservedObject var state: EditorState
    /// The user keeps the panel out.
    let isKept: Bool
    /// What a click on the tab does.
    let onPress: () -> Void

    @Environment(\.locale) private var locale

    private var size: CGSize { EditorGeometry.decorationTabSize }

    /// The tab is rounded where it faces the picture, and square where it meets the panel and the
    /// edge of the window.
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 9, bottomLeadingRadius: 9, bottomTrailingRadius: 0,
            topTrailingRadius: 0, style: .continuous)
    }

    var body: some View {
        EditorIconView(icon: .decorate, size: 14)
            .foregroundStyle(state.isDecorated ? Color.accentColor : Color.secondary)
            .frame(width: size.width, height: size.height)
            // The tint is in front of the bar: a background that comes later lies behind.
            .background(shape.fill(Color.accentColor.opacity(isKept ? 0.16 : 0)))
            .background(.bar, in: shape)
            .overlay(alignment: .leading) { edge }
            .overlay {
                PressArea(
                    action: onPress,
                    tooltip: RecentsText.string(
                        isKept ? "editor.action.decorate.kept.help" : "editor.action.decorate.help",
                        locale: locale))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("editor.action.decorate", bundle: .snapflare))
            .accessibilityAddTraits(isKept ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onPress() }
    }

    /// A line round the tab on the three sides that face the picture. Its fourth side is where
    /// the panel, with a line of its own, or the edge of the window is.
    private var edge: some View {
        shape.strokeBorder(.separator, lineWidth: 1)
            .frame(width: size.width + 2, height: size.height)
            .frame(width: size.width, height: size.height, alignment: .leading)
            .clipped()
    }
}
