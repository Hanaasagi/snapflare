import AppKit
import Testing

@testable import SnapFlare

/// The short note at the bottom of the editor (F-103): what it holds, how big it gets, and that
/// the mouse goes through it. How it looks is for its Previews.
@MainActor
@Suite("AutoMosaicNote")
struct AutoMosaicNoteTests {
    private let covered =
        "Covered 3 places automatically. Detection can miss or misjudge, so please check."

    private func note(_ text: String) -> AutoMosaicNoteView {
        let note = AutoMosaicNoteView(text: text)
        note.layoutSubtreeIfNeeded()
        return note
    }

    @Test("the longest note of the app is one line, and the note is as wide as its words")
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
