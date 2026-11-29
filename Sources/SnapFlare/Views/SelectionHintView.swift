import SwiftUI

/// The hint over the picture of the screen while the area of a scrolling capture is not chosen
/// yet: the name of the capture and what to drag over (F-101).
///
/// It is drawn on top of a picture of the screen, so it does not follow the appearance of the
/// system, like the labels of the overlay: the same dark pill with white text over a light and a
/// dark desktop. It only draws; the mouse is the business of the view over it.
struct SelectionHintView: View {
    private static let cornerRadius: CGFloat = 10

    let hint: SelectionText.Hint

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.up.and.down")
                .font(.system(size: 14, weight: .semibold))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: hint.title)
                    .font(.system(size: 13, weight: .semibold))
                Text(verbatim: hint.detail)
                    .font(.system(size: 11))
                    .opacity(0.8)
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(Color.black.opacity(SelectionPictureView.labelBackgroundOpacity))
        )
        .fixedSize()
    }
}

// MARK: - Previews

/// A made-up desktop for the previews, dimmed like the real overlay. Nothing here comes from the
/// screen.
private struct HintStage: View {
    var dark: Bool
    var locale = Locale(identifier: "en")

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: dark
                    ? [
                        Color(red: 0.08, green: 0.1, blue: 0.2),
                        Color(red: 0.22, green: 0.1, blue: 0.28),
                    ]
                    : [
                        Color(red: 0.75, green: 0.85, blue: 0.98),
                        Color(red: 0.95, green: 0.82, blue: 0.93),
                    ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            Color.black.opacity(SelectionPictureView.dimOpacity)
            SelectionHintView(hint: SelectionText.scrollHint(locale: locale))
                .padding(.top, 40)
        }
        .frame(width: 420, height: 200)
    }
}

#Preview("Over a light and a dark desktop") {
    HStack(spacing: 12) {
        HintStage(dark: false)
        HintStage(dark: true)
    }
    .padding(12)
}

#Preview("Simplified Chinese") {
    HStack(spacing: 12) {
        HintStage(dark: false, locale: Locale(identifier: "zh-Hans"))
        HintStage(dark: true, locale: Locale(identifier: "zh-Hans"))
    }
    .padding(12)
}
