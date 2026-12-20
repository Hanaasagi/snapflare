import SwiftUI

/// The button of the QR code tool on the bars of the editor and of the editing in place (F-019,
/// M11.3): a picture, as the other buttons of the bars are, with its name in the tooltip. It draws
/// what the state says and nothing else; what the state is and what a tap does are in `QRCodeScan`.
///
/// With the codes shown the button looks pressed, as the one that is on in a row of tools does.
/// While the picture is searched and when it has no code in what is kept of it, the button is
/// dimmed, as a button is that cannot be used, and the tooltip says which of the two it is. It is as
/// big as the other buttons in every state, so that nothing on the bar moves when the state
/// changes.
struct QRCodeButton: View {
    let state: QRCodeScan.ButtonState
    let action: () -> Void

    @Environment(\.locale) private var locale

    private var isOn: Bool {
        if case .showing = state { return true }
        return false
    }

    var body: some View {
        Button(action: action) {
            EditorIconView(icon: .qrCode)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: isOn))
        .disabled(!state.isEnabled)
        .help(Text(QRCodeText.buttonTitle(for: state, locale: locale)))
        .accessibilityLabel(Text(QRCodeText.buttonTitle(for: state, locale: locale)))
        .accessibilityHint(Text(QRCodeText.buttonHelp(for: state, locale: locale)))
        .accessibilityValue(Text(QRCodeText.buttonValue(for: state, locale: locale) ?? ""))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: Previews

private struct Gallery: View {
    var body: some View {
        HStack(spacing: 8) {
            QRCodeButton(state: .scanning, action: {})
            QRCodeButton(state: .empty, action: {})
            QRCodeButton(state: .available(1), action: {})
            QRCodeButton(state: .available(3), action: {})
            QRCodeButton(state: .showing(3), action: {})
        }
        .padding(16)
        .background(.bar)
    }
}

#Preview("QR code button: searching and none (dimmed), codes, shown (pressed)") {
    Gallery()
}

#Preview("QR code button: searching and none (dimmed), codes, shown (pressed), dark") {
    Gallery()
        .preferredColorScheme(.dark)
}

#Preview("QR code button: the same in Simplified Chinese") {
    Gallery()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
