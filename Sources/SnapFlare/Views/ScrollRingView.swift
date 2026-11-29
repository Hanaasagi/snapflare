import SwiftUI

/// The line round the area of a scrolling capture, in the color of how the capture is going
/// (F-101): the accent color while all is well, orange when the user is asked to do something,
/// red when the picture cannot grow any more.
///
/// It only draws. It lives in a window that lets every event through to the page behind it, so
/// there is nothing here to click.
struct ScrollRingView: View {
    private static let cornerRadius: CGFloat = 3

    var tone: ScrollTone

    var body: some View {
        // The line is drawn inside a shape that is `halo` in from the edge of the window, which is
        // where `ScrollRingGeometry` puts it.
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .strokeBorder(color, lineWidth: ScrollRingGeometry.lineWidth)
            .shadow(color: .black.opacity(0.35), radius: ScrollRingGeometry.halo / 2)
            .padding(ScrollRingGeometry.halo)
            .animation(.easeInOut(duration: 0.2), value: tone)
            .accessibilityHidden(true)
    }

    private var color: Color {
        switch tone {
        case .normal: .accentColor
        case .attention: .orange
        case .stop: .red
        }
    }
}

// MARK: - Previews

/// A made-up page with the frame round a part of it, as the real one is round a part of a window.
private struct RingPreviewPage: View {
    var tone: ScrollTone
    var dark = false

    var body: some View {
        let area = CGSize(width: 260, height: 160)
        ZStack {
            Rectangle().fill(dark ? Color(white: 0.12) : Color(white: 0.97))
            Rectangle().fill(dark ? Color(white: 0.2) : Color(white: 0.88)).frame(
                width: area.width, height: area.height)
            ScrollRingView(tone: tone)
                .frame(
                    width: area.width + 2 * ScrollRingGeometry.reach,
                    height: area.height + 2 * ScrollRingGeometry.reach)
        }
        .frame(width: 340, height: 240)
    }
}

#Preview("The three tones: normal, attention, stop") {
    HStack(spacing: 12) {
        RingPreviewPage(tone: .normal)
        RingPreviewPage(tone: .attention)
        RingPreviewPage(tone: .stop)
    }
    .padding(12)
}

#Preview("Dark appearance") {
    HStack(spacing: 12) {
        RingPreviewPage(tone: .normal, dark: true)
        RingPreviewPage(tone: .attention, dark: true)
        RingPreviewPage(tone: .stop, dark: true)
    }
    .padding(12)
    .preferredColorScheme(.dark)
}
