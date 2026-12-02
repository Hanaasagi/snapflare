import AppKit
import Combine
import SwiftUI

/// What the user sees of the automatic mosaic over the picture of the editor (F-103, M6.2): the
/// veil with the capsule on top of it while it detects, and the short note at the bottom when it
/// is over. It covers the picture and nothing else, and follows the controller: what is shown, and
/// when, is the controller's to say; the overlay only fades what it is told to show.
///
/// The mouse goes through all of it except the Stop button, so nothing under it stops working
/// while it detects. Nothing takes the keyboard, either.
final class AutoMosaicOverlayView: NSView {
    /// How far the capsule hangs from the top edge of the picture, and how far the note stands
    /// from the bottom edge.
    static let capsuleTopGap: CGFloat = 12
    static let noteBottomGap: CGFloat = 20

    /// How long a fade in and a fade out take.
    static let fadeInDuration: TimeInterval = 0.15
    static let fadeOutDuration: TimeInterval = 0.25

    /// What fades a view to an alpha over some time, and says when it is over. The real one is
    /// `animate`; a test puts its own in its place, to see what was asked and to end it by hand.
    typealias Fade =
        @MainActor (
            _ view: NSView, _ alpha: CGFloat, _ duration: TimeInterval,
            _ completion: @escaping @MainActor () -> Void
        ) -> Void

    let veil: AutoMosaicVeilView
    let capsule: AutoMosaicCapsuleView
    let note = AutoMosaicNoteView(text: "")

    /// Whether the veil, with its capsule, is meant to be on: from the moment that the controller
    /// shows it until the moment that it takes it away. The fade takes its time either way.
    private(set) var isVeilVisible = false

    /// Whether the note is meant to be on, in the same sense.
    private(set) var isNoteVisible = false

    private let locale: Locale
    private let reduceMotion: () -> Bool
    private let announce: ((String) -> Void)?
    private let fade: Fade
    private var subscriptions: Set<AnyCancellable> = []

    /// - Parameters:
    ///   - auto: The controller whose veil and note this shows.
    ///   - dim: How much the veil dims the picture: the amount that the picture under it calls for.
    ///   - locale: The language of the words.
    ///   - reduceMotion: Whether the system asks for less motion; it is asked each time that the
    ///     veil comes.
    ///   - announce: What reads the note out when it comes; by default VoiceOver does.
    ///   - fade: What fades a view; by default the animation of the window.
    init(
        auto: AutoMosaic, dim: AutoMosaicVeilDim, locale: Locale = .current,
        reduceMotion: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        },
        announce: ((String) -> Void)? = nil, fade: @escaping Fade = AutoMosaicOverlayView.animate
    ) {
        self.locale = locale
        self.reduceMotion = reduceMotion
        self.announce = announce
        self.fade = fade
        veil = AutoMosaicVeilView(dim: dim)
        capsule = AutoMosaicCapsuleView(
            text: AutoMosaicText.capsule(locale: locale),
            stopTitle: AutoMosaicText.stop(locale: locale), onStop: { auto.stop() })
        super.init(frame: .zero)

        for view in [veil, capsule, note] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.alphaValue = 0
            view.isHidden = true
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            veil.topAnchor.constraint(equalTo: topAnchor),
            veil.leadingAnchor.constraint(equalTo: leadingAnchor),
            veil.trailingAnchor.constraint(equalTo: trailingAnchor),
            veil.bottomAnchor.constraint(equalTo: bottomAnchor),
            capsule.centerXAnchor.constraint(equalTo: centerXAnchor),
            capsule.topAnchor.constraint(equalTo: topAnchor, constant: Self.capsuleTopGap),
            note.centerXAnchor.constraint(equalTo: centerXAnchor),
            note.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.noteBottomGap),
        ])

        // Each publisher says its value at once, so an overlay made while the veil is on has it
        // on. The value is the one that is coming: the controller does not have it yet.
        auto.$isVeilShown
            .sink { [weak self] in self?.setVeil($0) }
            .store(in: &subscriptions)
        auto.$toast
            .sink { [weak self] in self?.setNote($0) }
            .store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Only the Stop button takes the mouse. The veil, the rest of the capsule and the note let
    /// it through, to the picture. A view that is hidden is not hit, so with no veil on nothing is.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === capsule.stopButton ? hit : nil
    }

    // MARK: The pointer

    /// Whether the capsule is on the picture at `point`, which is a point of the window. There
    /// the pointer is the arrow, as it is over any button: the ring of a pen over the capsule
    /// reads as "not here". The rest of the veil and the note let the mouse through, and the
    /// pointer with it, so the tool keeps its own there.
    func capsuleCovers(windowPoint point: CGPoint) -> Bool {
        guard !capsule.isHidden else { return false }
        return capsule.bounds.contains(capsule.convert(point, from: nil))
    }

    // MARK: Fades

    /// The key of the animation of a fade.
    static let fadeKey = "fade"

    /// The fade of the window. The view has its alpha at once, and the animation, which the
    /// render server runs, only shows the way there from where it was: so the state is right
    /// whether or not anything is drawn, and a fade that begins in the middle of another goes on
    /// from where that one is. The end is told by the clock and not by the animation, so that what
    /// has to be done at the end (a view that is out of sight is hidden, so that it takes no
    /// mouse) is done whether the animation ran or not.
    static func animate(
        _ view: NSView, to alpha: CGFloat, over duration: TimeInterval,
        then completion: @escaping @MainActor () -> Void
    ) {
        let from = view.layer?.presentation()?.opacity ?? Float(view.alphaValue)
        view.alphaValue = alpha
        if let layer = view.layer {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = from
            fade.toValue = Float(alpha)
            fade.duration = duration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: fadeKey)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            completion()
        }
    }

    // MARK: The veil

    private func setVeil(_ shown: Bool) {
        guard shown != isVeilVisible else { return }
        isVeilVisible = shown
        if shown {
            veil.isHidden = false
            capsule.isHidden = false
            veil.startSweeping(reduceMotion: reduceMotion())
            capsule.startSpinning()
            fade(veil, 1, Self.fadeInDuration) {}
            fade(capsule, 1, Self.fadeInDuration) {}
        } else {
            // What is out of sight stops once it is: nothing sweeps or turns behind a fade that
            // has ended. A veil that came back in the meantime is not taken away.
            fade(veil, 0, Self.fadeOutDuration) { [weak self] in
                guard let self, !isVeilVisible else { return }
                veil.stopSweeping()
                veil.isHidden = true
            }
            fade(capsule, 0, Self.fadeOutDuration) { [weak self] in
                guard let self, !isVeilVisible else { return }
                capsule.stopSpinning()
                capsule.isHidden = true
            }
        }
    }

    // MARK: The note

    private func setNote(_ toast: AutoMosaic.Toast?) {
        guard let toast else {
            guard isNoteVisible else { return }
            isNoteVisible = false
            fade(note, 0, Self.fadeOutDuration) { [weak self] in
                guard let self, !isNoteVisible else { return }
                note.isHidden = true
            }
            return
        }
        let text = AutoMosaicText.toast(toast, locale: locale)
        note.text = text
        isNoteVisible = true
        note.isHidden = false
        // A note that says what the one before said is a new note all the same: it comes in
        // again from nothing, whether the one before was still on or not.
        note.alphaValue = 0
        fade(note, 1, Self.fadeInDuration) {}
        tell(text)
    }

    /// Reads the note out, as it comes, for those who do not see it.
    private func tell(_ text: String) {
        if let announce {
            announce(text)
        } else {
            NSAccessibility.post(
                element: note, notification: .announcementRequested,
                userInfo: [
                    .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
                ])
        }
    }
}

// MARK: Previews

/// The overlay of a real controller on a sample state: the veil comes after its 0.2 seconds, the
/// note stays its 3 seconds, and both fade, as they do in the editor.
private struct OverlayPicture: NSViewRepresentable {
    enum Scene {
        /// Detecting, with no end in sight.
        case detecting
        /// A detection that ends at once with this many places: the note, and no veil.
        case found(Int)
        /// A detection that ends at once and finds nothing.
        case nothingFound
    }

    let scene: Scene
    let dim: AutoMosaicVeilDim
    var locale = Locale(identifier: "en")
    var reduceMotion = false

    func makeNSView(context: Context) -> AutoMosaicOverlayView {
        let state = PreviewEditor.state()
        let auto: AutoMosaic
        switch scene {
        case .detecting:
            auto = PreviewEditor.auto(for: state, detecting: true)
        case .found(let count):
            auto = PreviewEditor.auto(
                for: state, detecting: true,
                finding: Array(PreviewEditor.sampleRegions.prefix(count)))
        case .nothingFound:
            auto = PreviewEditor.auto(for: state, detecting: true, finding: [])
        }
        return AutoMosaicOverlayView(
            auto: auto, dim: dim, locale: locale,
            reduceMotion: { [reduceMotion] in reduceMotion })
    }

    func updateNSView(_ overlay: AutoMosaicOverlayView, context: Context) {}
}

/// The overlay over the sample page, as it is over the picture in the editor: with the dimming
/// that the picture gets in the editor.
private struct OverlayOverPage: View {
    var scene: OverlayPicture.Scene = .detecting
    var dark = false
    var locale = Locale(identifier: "en")
    var reduceMotion = false

    var body: some View {
        let shot = PreviewPage.shot(dark: dark)
        ZStack {
            Image(decorative: shot.image, scale: 1)
            OverlayPicture(
                scene: scene, dim: AutoMosaicVeilDim(picture: shot.image), locale: locale,
                reduceMotion: reduceMotion)
        }
        .frame(width: PreviewPage.width, height: PreviewPage.height)
    }
}

#Preview("Overlay: detecting") {
    OverlayOverPage()
}

#Preview("Overlay: detecting, dark") {
    OverlayOverPage(dark: true).preferredColorScheme(.dark)
}

// The usual case of a dark window: the screenshot is light all the same.
#Preview("Overlay: detecting, dark window, light picture") {
    OverlayOverPage().preferredColorScheme(.dark)
}

#Preview("Overlay: the note for three places, dark window, light picture") {
    OverlayOverPage(scene: .found(3)).preferredColorScheme(.dark)
}

#Preview("Overlay: detecting, less motion") {
    OverlayOverPage(reduceMotion: true)
}

#Preview("Overlay: the note for three places") {
    OverlayOverPage(scene: .found(3))
}

#Preview("Overlay: the note for nothing found, dark") {
    OverlayOverPage(scene: .nothingFound, dark: true).preferredColorScheme(.dark)
}

#Preview("Overlay: detecting, Simplified Chinese") {
    OverlayOverPage(locale: Locale(identifier: "zh-Hans"))
}

#Preview("Overlay: the note for three places, Simplified Chinese, dark") {
    OverlayOverPage(scene: .found(3), dark: true, locale: Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
