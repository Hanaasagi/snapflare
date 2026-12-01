import AppKit
import SwiftUI

/// The short note at the bottom of the editor (F-103): how many places were covered, that nothing
/// was found, or that it failed. It sits on a material with rounded corners; the mouse goes
/// through it and it takes no focus. For VoiceOver it is a piece of text; what is said when it
/// comes is the announcement that the overlay makes.
final class AutoMosaicNoteView: NSVisualEffectView {
    /// How wide the words get before they go on to a second line.
    static let textWidth: CGFloat = 520
    static let sideInset: CGFloat = 14
    static let verticalInset: CGFloat = 8

    let label = NSTextField(wrappingLabelWithString: "")

    /// What the note says. The words are its label for VoiceOver too.
    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            setAccessibilityLabel(newValue)
        }
    }

    init(text: String) {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        updateBorder()

        label.font = .systemFont(ofSize: 12)
        label.textColor = .labelColor
        label.isSelectable = false
        label.maximumNumberOfLines = 2
        label.preferredMaxLayoutWidth = Self.textWidth
        label.setAccessibilityElement(false)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.sideInset),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.sideInset),
            label.topAnchor.constraint(equalTo: topAnchor, constant: Self.verticalInset),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.verticalInset),
        ])

        label.stringValue = text
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(text)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The mouse goes through the note, wherever it is.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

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

// MARK: Previews

private struct NotePicture: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> AutoMosaicNoteView {
        AutoMosaicNoteView(text: text)
    }

    func updateNSView(_ note: AutoMosaicNoteView, context: Context) {
        note.text = text
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView note: AutoMosaicNoteView, context: Context
    ) -> CGSize? {
        note.fittingSize
    }
}

/// The note over the bottom of the sample page, where it is over the picture in the editor.
private struct NoteOverPage: View {
    var toast: AutoMosaic.Toast
    var dark = false
    var locale = Locale(identifier: "en")

    var body: some View {
        ZStack(alignment: .bottom) {
            Image(decorative: PreviewPage.shot(dark: dark).image, scale: 1)
            NotePicture(text: AutoMosaicText.toast(toast, locale: locale))
                .padding(.bottom, 20)
        }
        .frame(width: PreviewPage.width, height: PreviewPage.height, alignment: .bottom)
    }
}

#Preview("Note: covered five places") {
    NoteOverPage(toast: .applied(5))
}

#Preview("Note: covered one place, dark") {
    NoteOverPage(toast: .applied(1), dark: true).preferredColorScheme(.dark)
}

#Preview("Note: nothing found") {
    NoteOverPage(toast: .nothingFound)
}

#Preview("Note: all covered already, dark") {
    NoteOverPage(toast: .alreadyCovered, dark: true).preferredColorScheme(.dark)
}

#Preview("Note: failed") {
    NoteOverPage(toast: .failed)
}

#Preview("Note: covered, Simplified Chinese") {
    NoteOverPage(toast: .applied(5), locale: Locale(identifier: "zh-Hans"))
}

#Preview("Note: failed, Simplified Chinese, dark") {
    NoteOverPage(toast: .failed, dark: true, locale: Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
