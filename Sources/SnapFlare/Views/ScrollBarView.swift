import SwiftUI

/// The control bar of a scrolling capture: what the capture is doing, in two lines, and the
/// buttons to reselect, cancel and finish (F-101).
///
/// It only draws, where `ScrollBarGeometry` says the parts are. The bar lives in a panel that
/// never becomes key, where SwiftUI's own hover and buttons are not dependable, so the mouse
/// belongs to AppKit (`ScrollBarEventView`), which also says which button the cursor is on and
/// which one is held down. The buttons here are real buttons only for the accessibility actions.
struct ScrollBarView: View {
    private static let cornerRadius: CGFloat = 14
    private static let buttonRadius: CGFloat = 7

    var display: ScrollDisplay
    /// The button the cursor is on.
    var hovered: ScrollBarGeometry.Button?
    /// The button that is held down, while the cursor is still on it.
    var pressed: ScrollBarGeometry.Button?
    /// What an accessibility action on a button does. The mouse does not come through here.
    var onPress: (ScrollBarGeometry.Button) -> Void = { _ in }

    @Environment(\.locale) private var locale

    var body: some View {
        let status = ScrollText.status(for: display, locale: locale)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            icon
            texts(status)
            ForEach(ScrollBarGeometry.Button.allCases, id: \.self) { button in
                buttonView(button)
            }
        }
        .frame(width: ScrollBarGeometry.size.width, height: ScrollBarGeometry.size.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ScrollText.barLabel(locale: locale))
    }

    // MARK: - Parts

    private var icon: some View {
        let frame = ScrollBarGeometry.iconFrame
        return Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .accessibilityHidden(true)
    }

    private func texts(_ status: ScrollText.Status) -> some View {
        let frame = ScrollBarGeometry.textFrame
        return VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: status.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
            Text(verbatim: status.detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(width: frame.width, height: frame.height, alignment: .leading)
        .position(x: frame.midX, y: frame.midY)
    }

    private func buttonView(_ button: ScrollBarGeometry.Button) -> some View {
        let frame = ScrollBarGeometry.frame(of: button)
        let isEnabled = button.isEnabled(in: display.phase)
        let isDone = button == .done
        return Button {
            onPress(button)
        } label: {
            Text(verbatim: ScrollText.title(of: button, locale: locale))
                .font(.system(size: 12, weight: isDone ? .semibold : .regular))
                .foregroundStyle(isDone ? Color.white : Color.primary)
                .frame(width: frame.width, height: frame.height)
                .background(
                    RoundedRectangle(cornerRadius: Self.buttonRadius, style: .continuous)
                        .fill(fill(of: button)))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityHint(ScrollText.help(for: button, locale: locale))
        .position(x: frame.midX, y: frame.midY)
    }

    // MARK: - Looks

    /// The picture at the left follows the tone of the phase, like the frame round the area.
    private var symbol: String {
        switch display.phase.tone {
        case .normal: "arrow.up.and.down.circle.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .stop: "exclamationmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch display.phase.tone {
        case .normal: .accentColor
        case .attention: .orange
        case .stop: .red
        }
    }

    private func fill(of button: ScrollBarGeometry.Button) -> Color {
        let isPressed = pressed == button
        let isHovered = hovered == button
        if button == .done {
            return Color.accentColor.opacity(isPressed ? 0.7 : isHovered ? 0.88 : 1)
        }
        return Color.primary.opacity(isPressed ? 0.2 : isHovered ? 0.12 : 0.06)
    }
}

// MARK: - Previews

/// What the bar says in each phase, with heights a capture really reaches.
private let previewDisplays: [ScrollDisplay] = [
    ScrollDisplay(phase: .ready, height: 960),
    ScrollDisplay(phase: .capturing, height: 4_820),
    ScrollDisplay(phase: .lostTrack(.tooFast), height: 4_820),
    ScrollDisplay(phase: .lostTrack(.unclear), height: 4_820),
    ScrollDisplay(phase: .paused, height: 4_820),
    ScrollDisplay(phase: .nearLimit, height: 27_400),
    ScrollDisplay(phase: .atLimit, height: 30_000),
    ScrollDisplay(phase: .finishing, height: 30_000),
]

/// The page the bar floats over, so the previews show it against something.
private struct PreviewStage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(24)
            .background(Color.gray.opacity(0.35))
    }
}

#Preview("Every phase, in order") {
    PreviewStage {
        VStack(spacing: 12) {
            ForEach(previewDisplays.indices, id: \.self) { index in
                ScrollBarView(display: previewDisplays[index])
            }
        }
    }
}

#Preview("Every phase, dark appearance") {
    PreviewStage {
        VStack(spacing: 12) {
            ForEach(previewDisplays.indices, id: \.self) { index in
                ScrollBarView(display: previewDisplays[index])
            }
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Every phase, Simplified Chinese") {
    PreviewStage {
        VStack(spacing: 12) {
            ForEach(previewDisplays.indices, id: \.self) { index in
                ScrollBarView(display: previewDisplays[index])
            }
        }
    }
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("The cursor on each button, and Done held down") {
    PreviewStage {
        VStack(spacing: 12) {
            ScrollBarView(display: previewDisplays[1], hovered: .reselect)
            ScrollBarView(display: previewDisplays[1], hovered: .cancel)
            ScrollBarView(display: previewDisplays[1], hovered: .done)
            ScrollBarView(display: previewDisplays[1], hovered: .done, pressed: .done)
        }
    }
}

#Preview("The cursor on each button, dark appearance") {
    PreviewStage {
        VStack(spacing: 12) {
            ScrollBarView(display: previewDisplays[1], hovered: .reselect)
            ScrollBarView(display: previewDisplays[1], hovered: .cancel)
            ScrollBarView(display: previewDisplays[1], hovered: .done)
            ScrollBarView(display: previewDisplays[1], hovered: .done, pressed: .done)
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Another language and number format: German") {
    PreviewStage {
        VStack(spacing: 12) {
            ScrollBarView(display: previewDisplays[1])
            ScrollBarView(display: previewDisplays[6])
        }
    }
    .environment(\.locale, Locale(identifier: "de"))
}
