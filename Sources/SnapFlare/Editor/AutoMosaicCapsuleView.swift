import AppKit
import SwiftUI

/// The capsule at the top of the veil (F-103): it says what is going on, and has the one button
/// that stops it.
///
/// It is AppKit with real controls, so that the button, VoiceOver and the look of both are the
/// system's, and so that the container of the veil can say where the mouse is let in: on the
/// button, and nowhere else. For VoiceOver it is one element, whose label is what it says, with
/// the button in it.
final class AutoMosaicCapsuleView: NSVisualEffectView {
    static let height: CGFloat = 28

    let spinner = NSProgressIndicator()
    let label = NSTextField(labelWithString: "")
    let stopButton: NSButton
    private let onStop: () -> Void

    /// Whether the spinner turns.
    private(set) var isSpinning = false

    /// What the capsule says. The words are its label for VoiceOver too.
    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            setAccessibilityLabel(newValue)
        }
    }

    /// - Parameters:
    ///   - text: What the capsule says.
    ///   - stopTitle: The words on the button.
    ///   - onStop: What a click on the button does.
    init(text: String, stopTitle: String, onStop: @escaping () -> Void) {
        self.onStop = onStop
        stopButton = StopButton(title: stopTitle, target: nil, action: nil)
        super.init(frame: .zero)

        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        updateBorder()

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isIndeterminate = true
        spinner.setAccessibilityElement(false)

        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)

        // The color of the words beside it, and underlined: not the accent color. The material is
        // see-through, so what the button is read against is the picture, and the blue measured
        // 1.1 to 1 in a dark window over a light picture (a window probe, 2026-12-01); the color of
        // the words is read in both appearances, whatever is behind.
        stopButton.isBordered = false
        stopButton.attributedTitle = NSAttributedString(
            string: stopTitle,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ])
        stopButton.target = self
        stopButton.action = #selector(stopTapped)
        // The keys stay with the picture: the button is for the mouse and for VoiceOver.
        stopButton.refusesFirstResponder = true

        for view in [spinner, label, stopButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            spinner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinner.widthAnchor.constraint(equalToConstant: 16),
            spinner.heightAnchor.constraint(equalToConstant: 16),
            label.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            // The button is as high as the capsule and wider than its word: a click that misses it
            // is a click on the picture, which draws, so the target is more than the letters.
            stopButton.leadingAnchor.constraint(
                equalTo: label.trailingAnchor, constant: 12 - StopButton.padding),
            stopButton.trailingAnchor.constraint(
                equalTo: trailingAnchor, constant: StopButton.padding - 12),
            stopButton.topAnchor.constraint(equalTo: topAnchor),
            stopButton.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        label.stringValue = text
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(text)
        setAccessibilityChildren([stopButton])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func startSpinning() {
        isSpinning = true
        spinner.startAnimation(nil)
    }

    func stopSpinning() {
        isSpinning = false
        spinner.stopAnimation(nil)
    }

    @objc private func stopTapped() {
        onStop()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    /// A hairline in the color of the appearance, which the layer cannot resolve by itself.
    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }
}

/// The system's button, with room round its word on both sides, so that there is something to hit.
private final class StopButton: NSButton {
    /// The room on each side of the word.
    static let padding: CGFloat = 6

    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        size.width += 2 * Self.padding
        return size
    }
}

// MARK: Previews

private struct CapsulePicture: NSViewRepresentable {
    let text: String
    let stopTitle: String

    func makeNSView(context: Context) -> AutoMosaicCapsuleView {
        let capsule = AutoMosaicCapsuleView(text: text, stopTitle: stopTitle, onStop: {})
        capsule.startSpinning()
        return capsule
    }

    func updateNSView(_ capsule: AutoMosaicCapsuleView, context: Context) {
        capsule.text = text
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView capsule: AutoMosaicCapsuleView, context: Context
    ) -> CGSize? {
        capsule.fittingSize
    }
}

/// The capsule over the top of the sample page, where it is over the picture in the editor.
private struct CapsuleOverPage: View {
    var waiting: AutoMosaic.Export?
    var dark = false
    var locale = Locale(identifier: "en")

    var body: some View {
        ZStack(alignment: .top) {
            Image(decorative: PreviewPage.shot(dark: dark).image, scale: 1)
            CapsulePicture(
                text: AutoMosaicText.capsule(waiting: waiting, locale: locale),
                stopTitle: AutoMosaicText.stop(locale: locale)
            )
            .padding(.top, 12)
        }
        .frame(width: PreviewPage.width, height: PreviewPage.height, alignment: .top)
    }
}

#Preview("Capsule: looking") {
    CapsuleOverPage()
}

#Preview("Capsule: looking, dark") {
    CapsuleOverPage(dark: true).preferredColorScheme(.dark)
}

// The usual case of a dark window: the screenshot is light all the same.
#Preview("Capsule: looking, dark window, light picture") {
    CapsuleOverPage().preferredColorScheme(.dark)
}

#Preview("Capsule: a copy waits") {
    CapsuleOverPage(waiting: .copy)
}

#Preview("Capsule: a save waits, dark") {
    CapsuleOverPage(waiting: .save, dark: true).preferredColorScheme(.dark)
}

#Preview("Capsule: Simplified Chinese") {
    CapsuleOverPage(locale: Locale(identifier: "zh-Hans"))
}

#Preview("Capsule: a copy waits, Simplified Chinese, dark") {
    CapsuleOverPage(waiting: .copy, dark: true, locale: Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
