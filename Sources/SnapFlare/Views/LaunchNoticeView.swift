import SwiftUI

/// What the notice that says SnapFlare is running shows: the logo and one line. See F-015.
///
/// The window around it is transparent and gives the shadow; this is a rounded sheet of material
/// that takes its color from what is behind the window. The logo is drawn as it is, not as a
/// template: `brand.logo` has a picture of its own for the dark appearance.
struct LaunchNoticeView: View {
    /// The one line, "SnapFlare is running".
    let text: String

    /// The side of the logo.
    static let logoSide: CGFloat = 40
    /// The radius of the corners.
    static let cornerRadius: CGFloat = 20
    /// The most the line is wide, in points: a longer one is cut short, so that a translation
    /// cannot make the notice larger than a screen.
    static let maxTextWidth: CGFloat = 360

    var body: some View {
        HStack(spacing: 12) {
            Image("brand.logo", bundle: .snapflare)
                .renderingMode(.original)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: Self.logoSide, height: Self.logoSide)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: Self.maxTextWidth, alignment: .leading)
        }
        .padding(.leading, 16)
        .padding(.trailing, 22)
        .padding(.vertical, 14)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay {
            // A hairline that is dark on a light desktop and light on a dark one, so that the
            // edge shows over any of them.
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: Previews

/// A desktop-like ground, so that the material has something to take its color from.
private struct NoticeGround: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 0.36, green: 0.52, blue: 0.78),
                Color(red: 0.86, green: 0.62, blue: 0.52),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

#Preview("Launch notice: light, English") {
    LaunchNoticeView(text: LaunchNoticeText.running(locale: Locale(identifier: "en")))
        .padding(40)
        .background(NoticeGround())
        .environment(\.colorScheme, .light)
}

#Preview("Launch notice: dark, English") {
    LaunchNoticeView(text: LaunchNoticeText.running(locale: Locale(identifier: "en")))
        .padding(40)
        .background(NoticeGround())
        .environment(\.colorScheme, .dark)
}

#Preview("Launch notice: light, Chinese") {
    LaunchNoticeView(text: LaunchNoticeText.running(locale: Locale(identifier: "zh-Hans")))
        .padding(40)
        .background(NoticeGround())
        .environment(\.colorScheme, .light)
}

#Preview("Launch notice: dark, Chinese") {
    LaunchNoticeView(text: LaunchNoticeText.running(locale: Locale(identifier: "zh-Hans")))
        .padding(40)
        .background(NoticeGround())
        .environment(\.colorScheme, .dark)
}

#Preview("Launch notice: a line that is too long") {
    LaunchNoticeView(
        text:
            "SnapFlare is running, and this line is a great deal longer than any translation of it will be"
    )
    .padding(40)
    .background(NoticeGround())
}
