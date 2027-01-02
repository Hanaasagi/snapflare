import AppKit
import Testing

@testable import SnapFlare

/// Counts the edits that the storage of a text view goes through, of the words or of their look.
@MainActor
private final class EditCounter: NSObject, @preconcurrency NSTextStorageDelegate {
    private(set) var edits = 0

    func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange, changeInLength delta: Int
    ) {
        edits += 1
    }
}

/// The text input of the editor (F-005, M3.2b) on its own, with no window and no screen: how it is
/// made, what it says when the words change, and what its keys do. How it feels, an input method
/// composing in it, and the keys of a real keyboard are for the L4 steps of F-005.
@MainActor
@Suite("EditorTextView")
struct EditorTextViewTests {
    private func view(_ text: String = "", style: AnnotationStyle = AnnotationStyle())
        -> EditorTextView
    {
        EditorTextView(text: text, style: style)
    }

    private func typed(_ view: EditorTextView, _ words: String) {
        view.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    private func keyEvent(
        _ characters: String, _ flags: NSEvent.ModifierFlags, type: NSEvent.EventType = .keyDown
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: 0)!
    }

    private func key(_ characters: String, _ modifiers: EditorKeyEvent.Modifiers) -> EditorKeyEvent
    {
        EditorKeyEvent(keyCode: 0, characters: characters, modifiers: modifiers)
    }

    private let nowhere = NSRange(location: NSNotFound, length: 0)

    // MARK: How it is made

    @Test("it is plain text, and every helper that would change what is typed is off")
    func plainText() {
        let view = view()
        #expect(!view.isRichText)
        #expect(!view.importsGraphics)
        #expect(!view.allowsImageEditing)
        #expect(view.isEditable)
        #expect(view.isSelectable)
        #expect(!view.isAutomaticQuoteSubstitutionEnabled)
        #expect(!view.isAutomaticDashSubstitutionEnabled)
        #expect(!view.isAutomaticTextReplacementEnabled)
        #expect(!view.isAutomaticSpellingCorrectionEnabled)
        #expect(!view.isContinuousSpellCheckingEnabled)
        #expect(!view.isGrammarCheckingEnabled)
        #expect(!view.isAutomaticLinkDetectionEnabled)
        #expect(!view.isAutomaticDataDetectionEnabled)
        #expect(!view.isAutomaticTextCompletionEnabled)
        #expect(!view.smartInsertDeleteEnabled)
        #expect(!view.usesFontPanel)
        #expect(!view.usesRuler)
        #expect(view.inlinePredictionType == .no)
        if #available(macOS 15.0, *) {
            #expect(view.writingToolsBehavior == .none)
        }
    }

    @Test("what is pasted is the words only, in the look of the text, whatever the clipboard has")
    func pastingWords() throws {
        // A pasteboard of the test's own: the clipboard of the user is not touched.
        let board = NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        let styled = NSAttributedString(
            string: "pasted",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 40), .foregroundColor: NSColor.green])
        board.setData(styled.rtf(from: NSRange(location: 0, length: styled.length)), forType: .rtf)
        board.setString("pasted", forType: .string)

        let style = AnnotationStyle(color: .blue, textSize: .pt16)
        let view = view("Hi", style: style)
        view.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(view.readablePasteboardTypes == [.string])
        #expect(view.readSelection(from: board))

        #expect(view.string == "Hipasted")
        let attributes = try #require(view.textStorage).attributes(at: 4, effectiveRange: nil)
        #expect(attributes[.font] as? NSFont == TextLayout.attributes(for: style)[.font] as? NSFont)
        #expect(
            attributes[.foregroundColor] as? NSColor
                == TextLayout.attributes(for: style)[.foregroundColor] as? NSColor)
    }

    @Test("nothing behind the words, and no wrapping: the box is what the words take up")
    func transparentAndUnwrapped() throws {
        let view = view("Hello")
        let container = try #require(view.textContainer)
        #expect(!view.drawsBackground)
        #expect(!view.isHorizontallyResizable)
        #expect(!view.isVerticallyResizable)
        #expect(container.lineFragmentPadding == 0)
        #expect(!container.widthTracksTextView)
        #expect(!container.heightTracksTextView)
        #expect(container.size == TextLayout.containerSize)
    }

    @Test("the words have the font, the color and the room that they have in the picture")
    func look() throws {
        for size in TextSize.allCases {
            for filled in [false, true] {
                let style = AnnotationStyle(
                    color: .blue, textSize: size, textBackground: filled ? .solid : .none)
                let view = view("Hi", style: style)
                let expected = TextLayout.attributes(for: style)

                let storage = try #require(view.textStorage)
                let actual = storage.attributes(at: 0, effectiveRange: nil)
                #expect(actual[.font] as? NSFont == expected[.font] as? NSFont)
                #expect(
                    actual[.foregroundColor] as? NSColor == expected[.foregroundColor] as? NSColor)
                #expect(
                    actual[.paragraphStyle] as? NSParagraphStyle == expected[.paragraphStyle]
                        as? NSParagraphStyle)

                // What is typed next has the same look, and so has the caret.
                #expect(view.typingAttributes[.font] as? NSFont == expected[.font] as? NSFont)
                #expect(
                    view.typingAttributes[.foregroundColor] as? NSColor
                        == expected[.foregroundColor] as? NSColor)
                #expect(view.insertionPointColor == expected[.foregroundColor] as? NSColor)
                #expect(view.textContainerInset == TextLayout.padding(for: size))
            }
        }
    }

    @Test("a new look is the look of what is typed already and of what is typed next")
    func applyingALook() throws {
        let view = view("Hi")
        view.apply(AnnotationStyle(color: .purple, textSize: .pt36, textBackground: .solid))

        let style = AnnotationStyle(color: .purple, textSize: .pt36, textBackground: .solid)
        let expected = TextLayout.attributes(for: style)
        let storage = try #require(view.textStorage)
        let actual = storage.attributes(at: 1, effectiveRange: nil)
        #expect(actual[.font] as? NSFont == expected[.font] as? NSFont)
        #expect(actual[.foregroundColor] as? NSColor == expected[.foregroundColor] as? NSColor)
        #expect(view.typingAttributes[.font] as? NSFont == expected[.font] as? NSFont)
        #expect(view.insertionPointColor == expected[.foregroundColor] as? NSColor)
        #expect(view.textContainerInset == TextLayout.padding(for: .pt36))

        // The look is not a change of the words: nobody is told of one, and there is nothing to undo.
        var heard = 0
        view.onTextChange = { _ in heard += 1 }
        view.apply(AnnotationStyle(color: .red, textSize: .pt16))
        #expect(heard == 0)
        #expect(view.string == "Hi")
    }

    @Test("the same look again leaves the words alone, which is asked at every key that is typed")
    func sameLookIsLeftAlone() throws {
        let style = AnnotationStyle(color: .blue, textSize: .pt36)
        let view = view("Hi", style: style)
        let counter = EditCounter()
        try #require(view.textStorage).delegate = counter

        view.apply(style)
        #expect(counter.edits == 0)

        view.apply(AnnotationStyle(color: .red, textSize: .pt36))
        #expect(counter.edits == 1)
    }

    @Test("VoiceOver is told what it is, with the words of the catalog")
    func accessibility() {
        let english = Locale(identifier: "en")
        let label = String(
            localized: "editor.text.a11y", bundle: .snapflare(matching: english), locale: english)
        #expect(!label.isEmpty)
        let subject = view()
        subject.locale = english
        #expect(subject.accessibilityLabel() == label)
    }

    @Test("each view has a history of its own, which is not the window's")
    func ownHistory() throws {
        let first = view()
        let second = view()
        let history = try #require(first.undoManager)
        #expect(history !== second.undoManager)
        #expect(first.undoManager === history)
    }

    // MARK: What it says

    @Test("every change of the words is said, with all of them")
    func sayingTheWords() {
        let view = view()
        var heard: [String] = []
        view.onTextChange = { heard.append($0) }

        typed(view, "ab")
        typed(view, "c\nd")
        #expect(heard == ["ab", "abc\nd"])
        #expect(view.string == "abc\nd")
    }

    @Test("Return is a new line in the words, and does not end the typing")
    func returnIsANewLine() {
        let view = view("ab")
        view.setSelectedRange(NSRange(location: 2, length: 0))
        var heard: [String] = []
        var escapes = 0
        view.onTextChange = { heard.append($0) }
        view.onEscape = { escapes += 1 }

        view.insertNewline(nil)
        typed(view, "c")

        #expect(view.string == "ab\nc")
        #expect(heard == ["ab\n", "ab\nc"])
        #expect(escapes == 0)
    }

    @Test("typed words can be undone and done again, in the history of the view, and each is said")
    func undoAndRedo() throws {
        let view = view()
        let history = try #require(view.undoManager)
        history.groupsByEvent = false
        var heard: [String] = []
        view.onTextChange = { heard.append($0) }

        history.beginUndoGrouping()
        typed(view, "abc")
        history.endUndoGrouping()
        history.beginUndoGrouping()
        typed(view, "def")
        history.endUndoGrouping()
        #expect(view.string == "abcdef")

        history.undo()
        #expect(view.string == "abc")
        #expect(heard.last == "abc")
        history.undo()
        #expect(view.string == "")
        #expect(heard.last == "")
        history.redo()
        #expect(view.string == "abc")
        #expect(heard.last == "abc")
    }

    @Test("Esc says so, unless an input method is composing")
    func escape() {
        let view = view()
        var escapes = 0
        view.onEscape = { escapes += 1 }

        view.cancelOperation(nil)
        #expect(escapes == 1)

        view.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        #expect(view.hasMarkedText())
        view.cancelOperation(nil)
        #expect(escapes == 1)
    }

    // MARK: The keys

    @Test("⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V and ⌘A are the keys of editing, and nothing else is")
    func shortcuts() {
        #expect(EditorTextView.shortcut(for: key("z", [.command])) == .undo)
        #expect(EditorTextView.shortcut(for: key("Z", [.command, .shift])) == .redo)
        #expect(EditorTextView.shortcut(for: key("x", [.command])) == .cut)
        #expect(EditorTextView.shortcut(for: key("c", [.command])) == .copy)
        #expect(EditorTextView.shortcut(for: key("v", [.command])) == .paste)
        #expect(EditorTextView.shortcut(for: key("a", [.command])) == .selectAll)

        // With any other modifier it is another key, and the system gets it.
        #expect(EditorTextView.shortcut(for: key("z", [.command, .option])) == nil)
        #expect(EditorTextView.shortcut(for: key("a", [.command, .shift])) == nil)
        #expect(EditorTextView.shortcut(for: key("c", [.command, .control])) == nil)
        #expect(EditorTextView.shortcut(for: key("z", [])) == nil)
        #expect(EditorTextView.shortcut(for: key("s", [.command])) == nil)
        #expect(EditorTextView.shortcut(for: key("w", [.command])) == nil)
        #expect(EditorTextView.shortcut(for: key("=", [.command])) == nil)
    }

    @Test("with no menu to rely on, ⌘A selects all the words and ⌘Z undoes the typing, by itself")
    func keysWithoutAMenu() throws {
        let view = view()
        let history = try #require(view.undoManager)
        history.groupsByEvent = false
        history.beginUndoGrouping()
        typed(view, "hello")
        history.endUndoGrouping()
        view.setSelectedRange(NSRange(location: 2, length: 0))

        #expect(view.performKeyEquivalent(with: keyEvent("a", [.command])))
        #expect(view.selectedRange() == NSRange(location: 0, length: 5))

        #expect(view.performKeyEquivalent(with: keyEvent("z", [.command])))
        #expect(view.string == "")
        #expect(view.performKeyEquivalent(with: keyEvent("z", [.command, .shift])))
        #expect(view.string == "hello")
    }

    @Test("a key that comes up is not a shortcut, only the one that goes down is")
    func aReleaseIsNotAShortcut() {
        let view = view()
        typed(view, "hello")
        view.setSelectedRange(NSRange(location: 2, length: 0))

        #expect(!view.performKeyEquivalent(with: keyEvent("a", [.command], type: .keyUp)))
        #expect(view.selectedRange() == NSRange(location: 2, length: 0))
    }

    @Test("the keys of an input method that is composing are not taken")
    func keysWhileComposing() throws {
        let view = view()
        let history = try #require(view.undoManager)
        history.groupsByEvent = false
        history.beginUndoGrouping()
        typed(view, "hello")
        history.endUndoGrouping()
        view.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        let composed = view.string
        #expect(view.hasMarkedText())

        _ = view.performKeyEquivalent(with: keyEvent("z", [.command]))
        #expect(view.string == composed)
        #expect(view.hasMarkedText())
    }
}
