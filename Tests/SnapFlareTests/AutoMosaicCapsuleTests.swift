import AppKit
import Testing

@testable import SnapFlare

/// The capsule on top of the veil (F-103): what is going on, and the one button that stops it.
/// How it looks is for its Previews. What is tested here is what it holds, how big it is, what the
/// button does, and what VoiceOver finds: one element that says the words, with the button in it.
@MainActor
@Suite("AutoMosaicCapsule")
struct AutoMosaicCapsuleTests {
    private let plain = "Looking for sensitive info…"
    private let longer = "Looking for sensitive info in a very long picture…"

    private func capsule(_ text: String? = nil, onStop: @escaping () -> Void = {})
        -> AutoMosaicCapsuleView
    {
        let capsule = AutoMosaicCapsuleView(
            text: text ?? plain, stopTitle: "Stop", onStop: onStop)
        capsule.layoutSubtreeIfNeeded()
        return capsule
    }

    @Test("it is 28 points high, whatever it says, and as wide as what it says needs")
    func size() {
        let short = capsule(plain).fittingSize
        let long = capsule(longer).fittingSize
        #expect(short.height == 28)
        #expect(long.height == 28)
        #expect(long.width > short.width)
        // The spinner, the words and the button, with the room between them.
        #expect(short.width > 180)
        #expect(long.width < 400)
    }

    @Test("a capsule that is told other words is as wide as those words need")
    func newWords() {
        let capsule = capsule(plain)
        let before = capsule.fittingSize.width
        capsule.text = longer
        capsule.layoutSubtreeIfNeeded()
        #expect(capsule.fittingSize.width > before)
        #expect(capsule.label.stringValue == longer)
    }

    @Test("it is round at the ends, with a material behind it that follows the appearance")
    func look() {
        let capsule = capsule()
        #expect(capsule.layer?.cornerRadius == 14)
        #expect(capsule.layer?.masksToBounds == true)
        #expect(capsule.material == .popover)
        #expect(capsule.blendingMode == .withinWindow)
        #expect(capsule.state == .active)
    }

    @Test("the button stops: a click on it calls what it was given, once")
    func stopButton() {
        var stops = 0
        let capsule = capsule(onStop: { stops += 1 })
        #expect(capsule.stopButton.title == "Stop")
        capsule.stopButton.performClick(nil)
        #expect(stops == 1)
    }

    @Test("the Stop has the color of the words beside it, and is underlined")
    func stopReadsLikeTheWords() throws {
        // Not the accent color: in a dark window over a light picture the accent blue was read at
        // 1.1 to 1 against the material (the window probe, 2026-12-01); the color of the words is
        // the one the system makes readable in both appearances.
        let capsule = capsule()
        let attributes = capsule.stopButton.attributedTitle.attributes(at: 0, effectiveRange: nil)
        let color = try #require(attributes[.foregroundColor] as? NSColor)
        #expect(capsule.label.textColor == NSColor.labelColor)
        #expect(color == NSColor.labelColor)
        #expect(color != NSColor.controlAccentColor)
        #expect(attributes[.underlineStyle] as? Int == NSUnderlineStyle.single.rawValue)
    }

    @Test("the Stop is as high as the capsule and wider than its word, to be easy to hit")
    func stopIsEasyToHit() {
        // A click that misses the button goes to the picture, which draws: the target is the whole
        // height of the capsule, and the word has room on both sides.
        let capsule = capsule()
        capsule.frame = NSRect(origin: .zero, size: capsule.fittingSize)
        capsule.layoutSubtreeIfNeeded()
        let button = capsule.stopButton
        #expect(button.frame.minY == 0)
        #expect(button.frame.height == capsule.bounds.height)
        #expect(button.frame.width >= button.attributedTitle.size().width + 12)
        #expect(button.frame.maxX <= capsule.bounds.maxX - 6)
        #expect(capsule.hitTest(NSPoint(x: button.frame.midX, y: 2)) === button)
        #expect(capsule.hitTest(NSPoint(x: button.frame.midX, y: 26)) === button)
    }

    @Test("the button does not take the keyboard: the keys stay with the picture")
    func stopButtonLeavesTheKeyboard() {
        let capsule = capsule()
        #expect(capsule.stopButton.refusesFirstResponder)
        #expect(!capsule.stopButton.canBecomeKeyView)
    }

    @Test("for VoiceOver it is one element, with the words as its label and the button in it")
    func voiceOver() {
        let capsule = capsule(longer)
        #expect(capsule.isAccessibilityElement())
        #expect(capsule.accessibilityRole() == .group)
        #expect(capsule.accessibilityLabel() == longer)
        let children = capsule.accessibilityChildren() as? [NSView]
        #expect(children?.count == 1)
        #expect(children?.first === capsule.stopButton)
        // What is inside is not an element of its own: the words are the label of the capsule.
        #expect(!capsule.spinner.isAccessibilityElement())
        #expect(!capsule.label.isAccessibilityElement())
    }

    @Test("new words are the new label for VoiceOver")
    func newLabel() {
        let capsule = capsule(plain)
        capsule.text = longer
        #expect(capsule.accessibilityLabel() == longer)
    }

    @Test("the spinner turns while the capsule is shown, and stands still when it is not")
    func spinner() {
        let capsule = capsule()
        capsule.startSpinning()
        #expect(capsule.isSpinning)
        capsule.stopSpinning()
        #expect(!capsule.isSpinning)
    }
}
