import SwiftUI

/// A button with a picture: a tool, undo, redo, a step of the zoom. The picture is all there is
/// to see, so the name is what VoiceOver says and what the tooltip shows. The pictures are the
/// editor's own (`EditorIcon`), and they take the color of the button.
struct BarButton: View {
    let icon: EditorIcon
    /// The key of the name in the catalog.
    let title: String
    /// The key of the tooltip, when it says more than the name.
    var help: String?
    var isSelected = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            EditorIconView(icon: icon)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: isSelected))
        .disabled(!isEnabled)
        .help(Text(LocalizedStringKey(help ?? title), bundle: .snapflare))
        .accessibilityLabel(Text(LocalizedStringKey(title), bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// How the buttons of the bars look: no frame, a tint behind the one that is on, a dimmer look
/// when it cannot be used.
struct BarButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, isSelected: isSelected)
    }

    private struct Content: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .opacity(isEnabled ? 1 : 0.35)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }

        private var tint: Color {
            if configuration.isPressed { return Color.primary.opacity(0.16) }
            return isSelected ? Color.accentColor.opacity(0.2) : .clear
        }
    }
}

// MARK: Previews

/// A button at rest, selected, and dimmed, for two of the tools and one of the actions, each with
/// the name the bar gives it, so the tooltips and VoiceOver in the preview are the real ones.
private struct Gallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(.tool(.arrow), title: "editor.tool.arrow")
            row(.tool(.text), title: "editor.tool.text")
            row(.undo, title: "editor.action.undo")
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
