import SwiftUI

/// A button with a picture: a tool, undo, redo, a step of the zoom, the pin, the ✕ and the ✓ that
/// end the editing of a selection in place. The picture is all there is to see, so the name is what
/// VoiceOver says and what the tooltip shows. The pictures are the editor's own (`EditorIcon`),
/// and they take the color of the button.
struct BarButton: View {
    let icon: EditorIcon
    /// The key of the name in the catalog.
    let title: String
    /// The key of the tooltip, when it says more than the name.
    var help: String?
    var isSelected = false
    /// Whether this is the button that ends the work of the bar well, the ✓: its picture is in the
    /// accent color, with nothing behind it, so that it stands out by its color and not by a
    /// fill. It is as big as every other button.
    var isProminent = false
    /// Whether this is one of the choices of a card of the attributes: its picture is gray while it
    /// is not on (see `BarButtonStyle`).
    var isQuiet = false
    var isEnabled = true
    let action: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) {
            EditorIconView(icon: icon)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(
            BarButtonStyle(isSelected: isSelected, isProminent: isProminent, isQuiet: isQuiet)
        )
        .disabled(!isEnabled)
        .hoverTip(RecentsText.string(help ?? title, locale: locale))
        .accessibilityLabel(Text(LocalizedStringKey(title), bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// How the buttons of the bars look: no frame, a tint behind the one that is on, a dimmer look
/// when it cannot be used. A prominent button has its picture in the accent color and no tint.
///
/// A quiet button is for the choices of a card of the attributes: the color of the card is for what
/// is chosen and for the work being done, so a choice that is not on is gray, and only the one that
/// is on is in the accent color, on its tint. The tools of the bars are not quiet: they are
/// what the bar is for, and have the color of the text.
struct BarButtonStyle: ButtonStyle {
    let isSelected: Bool
    var isProminent = false
    var isQuiet = false

    /// The gray of a quiet button that is not on: the secondary color of the system, which is a
    /// fainter black on a light card and a fainter white on a dark one.
    static let quietColor = Color.secondary

    func makeBody(configuration: Configuration) -> some View {
        Content(
            configuration: configuration, isSelected: isSelected, isProminent: isProminent,
            isQuiet: isQuiet)
    }

    private struct Content: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        let isProminent: Bool
        let isQuiet: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(color)
                .opacity(isEnabled ? 1 : 0.35)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }

        private var color: Color {
            if isSelected || isProminent { return .accentColor }
            return isQuiet ? BarButtonStyle.quietColor : .primary
        }

        private var tint: Color {
            if configuration.isPressed { return Color.primary.opacity(0.16) }
            return isSelected ? Color.accentColor.opacity(0.2) : .clear
        }
    }
}

// MARK: Previews

/// A button at rest, selected, and dimmed, for two of the tools and one of the actions, each with
/// the name the bar gives it, so the tooltips and VoiceOver in the preview are the real ones. The
/// last row is the three that end the editing of a selection in place: the pin, the ✕, and the ✓
/// in the accent color.
private struct Gallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(.tool(.arrow), title: "editor.tool.arrow")
            row(.tool(.text), title: "editor.tool.text")
            row(.undo, title: "editor.action.undo")
            HStack(spacing: 8) {
                BarButton(icon: .pin, title: "quickEdit.pin", action: {})
                BarButton(icon: .cancel, title: "quickEdit.cancel", action: {})
                BarButton(icon: .confirm, title: "quickEdit.confirm", isProminent: true, action: {})
                BarButton(
                    icon: .confirm, title: "quickEdit.confirm", isProminent: true, isEnabled: false,
                    action: {})
            }
        }
        .padding(16)
        .background(.bar)
    }

    private func row(_ icon: EditorIcon, title: String) -> some View {
        HStack(spacing: 8) {
            BarButton(icon: icon, title: title, action: {})
            BarButton(icon: icon, title: title, isSelected: true, action: {})
            BarButton(icon: icon, title: title, isEnabled: false, action: {})
        }
    }
}

#Preview("Bar buttons: at rest, selected, dimmed") {
    Gallery()
}

#Preview("Bar buttons: at rest, selected, dimmed, dark") {
    Gallery()
        .preferredColorScheme(.dark)
}
