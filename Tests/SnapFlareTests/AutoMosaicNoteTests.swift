import AppKit
import Testing

@testable import SnapFlare

/// The short note at the bottom of the editor (F-103): what it holds, how big it gets, and that
/// the mouse goes through it. How it looks is for its Previews.
@MainActor
@Suite("AutoMosaicNote")
struct AutoMosaicNoteTests {
    private let covered = "Covered 3 sensitive items. Please check for anything missed."

    private func note(_ text: String) -> AutoMosaicNoteView {
        let note = AutoMosaicNoteView(text: text)
        note.layoutSubtreeIfNeeded()
        return note
    }

    @Test("the note of what was covered is one line, and the note is as wide as its words")
    func oneLine() {
        let short = note("Done.").fittingSize
        let line = note(covered).fittingSize
        #expect(line.height == short.height)
        #expect(line.width > short.width)
        // It has to fit the narrowest editor window with room around it.
        #expect(line.width < EditorGeometry.minimumContentSize.width - 2 * 20)
    }

    @Test("words that are too long for a line go on to a second one, and the note stays narrow")
    func wraps() {
        let long = String(repeating: "Nothing was found, so take a look yourself. ", count: 6)
        let size = note(long).fittingSize
        #expect(size.height > note("Done.").fittingSize.height)
        // Narrower than the narrowest editor window, with room around it.
        #expect(size.width <= EditorGeometry.minimumContentSize.width - 2 * 20)
    }

    @Test("every note of the app, in both languages, shows to the end: it is two lines at most")
    func realWordsFit() throws {
        let toasts: [AutoMosaic.Toast] = [
            .applied(1), .applied(1_234), .nothingFound, .alreadyCovered, .failed,
        ]
        for identifier in ["en", "zh-Hans"] {
            let locale = Locale(identifier: identifier)
            for toast in toasts {
                let text = AutoMosaicText.toast(toast, locale: locale)
                let view = note(text)
                let font = try #require(view.label.font)
                // The label cuts what does not fit in its two lines, so it cannot say that
                // something was cut: the text is asked how high it needs to be.
                let needed = (text as NSString).boundingRect(
                    with: CGSize(
                        width: AutoMosaicNoteView.textWidth, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin], attributes: [.font: font]
                ).height
                let line = NSLayoutManager().defaultLineHeight(for: font)
                #expect(needed < 2.5 * line, "\(identifier) \(toast): \(text)")
                #expect(
                    view.fittingSize.width < EditorGeometry.minimumContentSize.width - 2 * 20,
                    "\(identifier) \(toast)")
            }
        }
    }

    @Test("new words are the words of the note")
    func newWords() {
        let note = note("Done.")
        note.text = covered
        #expect(note.label.stringValue == covered)
        #expect(note.accessibilityLabel() == covered)
    }

    @Test("it is rounded, with a material behind it that follows the appearance")
    func look() {
        let note = note(covered)
        #expect(note.layer?.cornerRadius == 10)
        #expect(note.layer?.masksToBounds == true)
        #expect(note.material == .popover)
        #expect(note.blendingMode == .withinWindow)
        #expect(note.state == .active)
    }

    @Test("the mouse goes through the note, wherever it is")
    func mouseGoesThrough() {
        let parent = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 100))
        let note = note(covered)
        note.setFrameOrigin(CGPoint(x: 100, y: 20))
        parent.addSubview(note)
        let middle = CGPoint(x: note.frame.midX, y: note.frame.midY)
        #expect(note.hitTest(middle) == nil)
        #expect(note.hitTest(CGPoint(x: note.frame.minX + 1, y: note.frame.minY + 1)) == nil)
    }

    @Test("for VoiceOver it is a piece of text")
    func voiceOver() {
        let note = note(covered)
        #expect(note.isAccessibilityElement())
        #expect(note.accessibilityRole() == .staticText)
        #expect(note.accessibilityLabel() == covered)
        // The words inside are not an element of their own: they are the label of the note.
        #expect(!note.label.isAccessibilityElement())
    }
}
