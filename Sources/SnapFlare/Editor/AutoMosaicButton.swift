import SwiftUI

/// The button of the automatic mosaic on the main bar (F-103): a picture, as the other buttons of
/// the bar are, and its name in the tooltip. It draws what the state says and nothing else; what
/// the state is and what a tap does are in `AutoMosaic`.
///
/// With regions on, the button looks pressed, as the one that is on in a row of tools does. While
/// it detects it is dimmed, as a button is that cannot be used, and it has the picture of the idle
/// one: the capsule on the picture says that it detects, and has the Stop. It is as big as the
/// other buttons in every state, so that nothing on the bar moves when the state changes.
struct AutoMosaicButton: View {
    let state: AutoMosaic.ButtonState
    let action: () -> Void

    @Environment(\.locale) private var locale

    private var isOn: Bool {
        if case .hasRegions = state { return true }
        return false
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "wand.and.stars.inverse" : "wand.and.stars")
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: isOn))
        .disabled(!state.isEnabled)
        .help(Text(AutoMosaicText.buttonTitle(for: state, locale: locale)))
        .accessibilityLabel(Text(AutoMosaicText.buttonTitle(for: state, locale: locale)))
        .accessibilityHint(Text(AutoMosaicText.buttonHelp(for: state, locale: locale)))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: Previews

private struct Gallery: View {
    var body: some View {
        HStack(spacing: 8) {
            AutoMosaicButton(state: .idle, action: {})
            AutoMosaicButton(state: .detecting, action: {})
            AutoMosaicButton(state: .hasRegions(5), action: {})
        }
        .padding(16)
        .background(.bar)
    }
}

#Preview("Auto mosaic button: idle, detecting (dimmed), regions (pressed)") {
    Gallery()
}

#Preview("Auto mosaic button: idle, detecting (dimmed), regions (pressed), dark") {
    Gallery()
        .preferredColorScheme(.dark)
}
