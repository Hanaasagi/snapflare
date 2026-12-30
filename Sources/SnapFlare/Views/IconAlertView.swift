import AppKit
import SwiftUI

/// The alert that has the icon of the app at the top, in the middle: under it the title and the
/// words, in the middle too, and then the buttons, one under the other, as wide as the words.
///
/// The system's alert has the icon at the top left, and macOS 26 has no setting to move it. This is
/// the same alert, with the same words and the same buttons (`CaptureAlert.Content`), as a card
/// in a window of its own (`IconAlertPanel`): the one that says Screen Recording is needed, which
/// is the first thing a new user is shown, shown app-modally with the icon in the middle.
///
/// The card is made as the card of the permission guide is: glass on macOS 26 and later, the
/// material of the notice before it, and a hairline on its edge. The first button is the default
/// one, in the accent color — red when it deletes something (`destructiveButton`) — and Return
/// presses it; the last of two or more cancels, and Escape presses it. Those keys are the card's (`.keyboardShortcut`), so that they work in whatever
/// window the card is in, and a test can press them.
struct IconAlertView: View {
    let content: CaptureAlert.Content
    /// The picture at the top: the icon of the app.
    let icon: NSImage
    /// Told the index of the button that was pressed.
    var onChoose: (Int) -> Void = { _ in }

    /// The width of the card, in points. The words are as wide as the card less the padding at
    /// its sides, which is room for the Chinese of the permission alert in four lines, and for
    /// the English in five.
    static let width: CGFloat = 300
    /// The side of the icon: the size of the icon of a system alert, so that the alerts of the
    /// app, this one and the rest, show it as large.
    static let iconSide: CGFloat = 64
    static let cornerRadius: CGFloat = 26
    private static let sidePadding: CGFloat = 24
    private static let topPadding: CGFloat = 26
    private static let bottomPadding: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Self.iconSide, height: Self.iconSide)
                .accessibilityHidden(true)
            Text(content.title)
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            Text(content.message)
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            VStack(spacing: 8) {
                ForEach(Array(content.buttons.enumerated()), id: \.offset) { index, title in
                    button(title, at: index)
                }
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, Self.sidePadding)
        .padding(.top, Self.topPadding)
        .padding(.bottom, Self.bottomPadding)
        .frame(width: Self.width)
        .background { IconAlertBackground(cornerRadius: Self.cornerRadius) }
        .overlay {
            // A hairline that is dark on a light desktop and light on a dark one.
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
    }

    /// The button at `index`: the default one in the accent color (red when it deletes something),
    /// the one that cancels with the look of the rest, and each as wide as the card allows.
    @ViewBuilder
    private func button(_ title: String, at index: Int) -> some View {
        let label = Text(title).frame(maxWidth: .infinity)
        if index == content.defaultButton {
            Button(action: { onChoose(index) }) { label }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .tint(
                    index == content.destructiveButton
                        ? Color(nsColor: .systemRed) : .accentColor)
        } else if index == content.cancelButton {
            Button(action: { onChoose(index) }) { label }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
        } else {
            Button(action: { onChoose(index) }) { label }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }
}

/// The sheet behind the card: glass on macOS 26 and later, the material of the notice before.
private struct IconAlertBackground: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.regularMaterial)
            }
        #else
            shape.fill(.regularMaterial)
        #endif
    }
}

// MARK: Previews

/// A desktop-like ground, so that the material has something to take its color from.
private struct AlertGround: View {
    let content: CaptureAlert.Content
    var scheme: ColorScheme = .light

    var body: some View {
        IconAlertView(content: content, icon: NSApp?.applicationIconImage ?? NSImage())
            .padding(48)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.36, green: 0.52, blue: 0.78),
                        Color(red: 0.86, green: 0.62, blue: 0.52),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .environment(\.colorScheme, scheme)
    }
}

private let chinese = Locale(identifier: "zh-Hans")
private let english = Locale(identifier: "en")

#Preview("Permission alert: light, Chinese") {
    AlertGround(content: CaptureAlert.permissionContent(locale: chinese))
}

#Preview("Permission alert: dark, Chinese") {
    AlertGround(content: CaptureAlert.permissionContent(locale: chinese), scheme: .dark)
}

#Preview("Permission alert: light, English") {
    AlertGround(content: CaptureAlert.permissionContent(locale: english))
}

#Preview("Permission alert: dark, English") {
    AlertGround(content: CaptureAlert.permissionContent(locale: english), scheme: .dark)
}

#Preview("Alert with one button, and a long text") {
    AlertGround(
        content: CaptureAlert.Content(
            title: "Something went wrong while it was working",
            message: Array(repeating: "A sentence of the text, one of many.", count: 12)
                .joined(separator: " "),
            buttons: ["OK"]))
}
