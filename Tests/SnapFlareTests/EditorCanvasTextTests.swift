import AppKit
import Testing

@testable import SnapFlare

/// The canvas while a text is typed (F-005, M3.2b): the text view that comes with the typing and
/// goes with it, where it is, how it looks, and what it tells the editor. The canvas is in no
/// window, because one would make the test process a foreground app, so which view has the
/// keyboard, and that it is given back to the window, are for the L4 steps of F-005.
@MainActor
@Suite("EditorCanvasText")
struct EditorCanvasTextTests {
    private static let padding = EditorGeometry.canvasPadding

    @MainActor
    private struct Harness {
        let state: EditorState
        let canvas: EditorCanvasView

        var textViews: [EditorTextView] { canvas.subviews.compactMap { $0 as? EditorTextView } }
    }

    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
    }

    private func canvas(_ state: EditorState) -> EditorCanvasView {
        let shot = Shot(image: TestImages.redBlue(width: 800, height: 500), scale: 1)
        return EditorCanvasView(shot: shot, state: state)
    }

    private func harness() -> Harness {
        let state = state()
        return Harness(state: state, canvas: canvas(state))
    }

    private func typed(_ view: EditorTextView, _ words: String) {
        view.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    /// A text that is being typed, started with a click of the text tool at (100, 80), and typed
    /// in its text view, as the user does.
    private func start(_ h: Harness, _ words: String = "") {
        h.state.selectTool(.text)
        h.state.pointerDown(at: CGPoint(x: 100, y: 80))
        if !words.isEmpty, let view = h.textViews.first { typed(view, words) }
    }

    private func box(_ h: Harness) throws -> CGRect {
        try #require(h.state.textEditing).annotation.box
    }

    @Test func calloutWhileComposing() throws {
        let h = harness()
        start(h, "Hi ")
        let view = try #require(h.textViews.first)
        view.setMarkedText(
            "ni", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        let selection = view.selectedRange()
        let marked = view.markedRange()
        let text = view.string
        #expect(view.hasMarkedText())
        h.state.setTextBackground(.callout)
        #expect(view === h.textViews.first)
        #expect(view.hasMarkedText())
        #expect(view.string == text)
        #expect(view.selectedRange() == selection)
        #expect(view.markedRange() == marked)
        #expect(h.state.chromeAnnotation?.callout != nil)
    }

    // MARK: Coming and going

    @Test("a text view comes with the typing, over the box of the text and above the mouse layer")
    func appears() throws {
        let h = harness()
        h.state.selectTool(.text)
        #expect(h.textViews.isEmpty)

        h.state.pointerDown(at: CGPoint(x: 100, y: 80))

        let view = try #require(h.textViews.first)
        #expect(h.textViews.count == 1)
        #expect(view.string.isEmpty)
        #expect(view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding))
        #expect(h.canvas.subviews.last === view)
        #expect(h.canvas.subviews.first is EditorCanvasEventView)
    }

    @Test("the text view of a text that is typed again has its words and its style")
    func typedAgain() throws {
        let h = harness()
        start(h, "Hello\nworld")
        h.state.setColor(.blue)
        h.state.endTextEditing()
        #expect(h.textViews.isEmpty)

        h.state.selectTool(.select)
        h.state.pointerDown(at: CGPoint(x: 110, y: 90), clickCount: 2)

        let view = try #require(h.textViews.first)
        #expect(view.string == "Hello\nworld")
        #expect(view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding))
        // The caret is at the end.
        #expect(view.selectedRange() == NSRange(location: 11, length: 0))
        #expect(
            view.typingAttributes[.foregroundColor] as? NSColor
                == TextLayout.attributes(for: AnnotationStyle(color: .blue))[.foregroundColor]
                as? NSColor)
    }

    @Test("a canvas made while a text is being typed shows it, which a Preview needs")
    func madeWhileTyping() throws {
        let state = state()
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 100, y: 80))
        state.textChanged(to: "Hi")

        let h = Harness(state: state, canvas: canvas(state))

        let view = try #require(h.textViews.first)
        #expect(view.string == "Hi")
        #expect(view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding))
    }

    @Test("when the typing ends the text view goes, whatever ended it")
    func goes() throws {
        let ends: [(String, (Harness) -> Void)] = [
            ("end", { $0.state.endTextEditing() }),
            ("tool", { $0.state.selectTool(.arrow) }),
            ("Esc", { $0.textViews.first?.cancelOperation(nil) }),
            ("undo", { $0.state.undo() }),
            ("export", { $0.state.beginExport() }),
        ]
        for (name, end) in ends {
            let h = harness()
            start(h, "Hi")
            #expect(h.textViews.count == 1, "\(name)")
            end(h)
            #expect(h.textViews.isEmpty, "\(name)")
            #expect(!h.state.isEditingText, "\(name)")
        }
    }

    @Test(
        "a click elsewhere with the text tool ends the typing and begins another, with a new view")
    func oneAtATime() throws {
        let h = harness()
        start(h, "First")
        let first = try #require(h.textViews.first)

        h.state.pointerDown(at: CGPoint(x: 400, y: 300))

        let second = try #require(h.textViews.first)
        #expect(h.textViews.count == 1)
        #expect(second !== first)
        #expect(second.string.isEmpty)
        #expect(first.superview == nil)
        #expect(h.state.annotations.map(\.text) == ["First"])
    }

    @Test("a click on nothing with the select tool ends the typing of a text that is typed again")
    func clickOnNothing() throws {
        let h = harness()
        start(h, "Typed")
        h.state.endTextEditing()
        h.state.selectTool(.select)
        h.state.pointerDown(at: CGPoint(x: 105, y: 90), clickCount: 2)
        #expect(h.textViews.count == 1)

        h.state.pointerDown(at: CGPoint(x: 600, y: 400))

        #expect(h.textViews.isEmpty)
        #expect(h.state.annotations.map(\.text) == ["Typed"])
        #expect(h.state.selection == nil)
    }

    @Test("a click on another text while typing ends the one and types the other")
    func clickOnAnotherText() throws {
        let h = harness()
        start(h, "First")
        h.state.endTextEditing()
        h.state.pointerDown(at: CGPoint(x: 400, y: 300))
        h.state.textChanged(to: "Second")

        h.state.pointerDown(at: CGPoint(x: 105, y: 90))

        let view = try #require(h.textViews.first)
        #expect(h.textViews.count == 1)
        #expect(view.string == "First")
        #expect(h.state.annotations.map(\.text) == ["Second"])
    }

    // MARK: What the view tells, and is told

    @Test("what is typed in the view is what the editor has, and the view follows the size of it")
    func typingReachesTheEditor() throws {
        let h = harness()
        start(h)
        let view = try #require(h.textViews.first)
        let empty = view.frame

        typed(view, "Hello")
        #expect(h.state.textEditing?.annotation.text == "Hello")
        #expect(view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding))
        #expect(view.frame.width > empty.width)

        typed(view, "\nworld")
        #expect(h.state.textEditing?.annotation.text == "Hello\nworld")
        #expect(view.frame.height > empty.height * 1.5)
        #expect(view.frame.origin == empty.origin)
        // The text is not an annotation yet: it is the draft that stands for it.
        #expect(h.state.annotations.isEmpty)
    }

    @Test("a style that is chosen while typing changes the look and the size of the text view")
    func styleReachesTheView() throws {
        let h = harness()
        start(h, "Hello")
        let view = try #require(h.textViews.first)
        let before = view.frame

        h.state.setTextSize(.pt36)
        #expect(view.textContainerInset == TextLayout.padding(for: .pt36))
        #expect(view.frame.width > before.width)
        #expect(view.frame.height > before.height)
        #expect(view.frame.origin == before.origin)
        #expect(view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding))
        #expect(view.typingAttributes[.font] as? NSFont == TextLayout.font(for: .pt36))

        // A color with no background is the color of the words, and with one, black or white.
        h.state.setColor(.blue)
        #expect(
            view.typingAttributes[.foregroundColor] as? NSColor
                == TextLayout.attributes(for: AnnotationStyle(color: .blue))[.foregroundColor]
                as? NSColor)
        h.state.setTextBackground(.solid)
        #expect(
            view.typingAttributes[.foregroundColor] as? NSColor
                == TextLayout.attributes(
                    for: AnnotationStyle(color: .blue, textBackground: .solid))[
                    .foregroundColor] as? NSColor)
        #expect(view.string == "Hello")
    }

    @Test("each of the eight sizes reaches the text view: the font, the room and the frame")
    func eachSizeReachesTheView() throws {
        let h = harness()
        start(h, "Hello")
        let view = try #require(h.textViews.first)
        let origin = view.frame.origin

        for size in TextSize.allCases {
            h.state.setTextSize(size)
            #expect(view.textContainerInset == TextLayout.padding(for: size), "\(size)")
            #expect(
                view.typingAttributes[.font] as? NSFont == TextLayout.font(for: size), "\(size)")
            #expect(view.frame.origin == origin, "\(size)")
            #expect(
                view.frame == (try box(h)).offsetBy(dx: Self.padding, dy: Self.padding), "\(size)")
        }
        #expect(view.string == "Hello")
    }

    @Test("Esc in the text view ends the typing and the words stay, selected")
    func escapeKeeps() throws {
        let h = harness()
        start(h)
        let view = try #require(h.textViews.first)
        typed(view, "Kept")

        view.cancelOperation(nil)

        #expect(h.textViews.isEmpty)
        #expect(!h.state.isEditingText)
        #expect(h.state.annotations.map(\.text) == ["Kept"])
        #expect(h.state.selection == h.state.annotations.first?.id)
    }

    @Test("Esc with nothing typed leaves nothing behind")
    func escapeWithNothing() throws {
        let h = harness()
        start(h)
        let view = try #require(h.textViews.first)
        typed(view, "  \n ")

        view.cancelOperation(nil)

        #expect(h.textViews.isEmpty)
        #expect(h.state.annotations.isEmpty)
        #expect(!h.state.canUndo)
    }

    @Test("what the user types again replaces the text, and the words that were there are not lost")
    func editedThroughTheView() throws {
        let h = harness()
        start(h, "Old")
        h.state.endTextEditing()
        h.state.selectTool(.select)
        h.state.pointerDown(at: CGPoint(x: 105, y: 90), clickCount: 2)
        let view = try #require(h.textViews.first)

        typed(view, " words")
        view.cancelOperation(nil)

        #expect(h.state.annotations.map(\.text) == ["Old words"])
        #expect(h.state.annotations.count == 1)
    }

    // MARK: Accessibility

    @Test("while a text is typed VoiceOver reaches its view, and after it hears the picture again")
    func accessibility() throws {
        let h = harness()
        #expect(h.canvas.isAccessibilityElement())

        start(h, "Hi")
        let view = try #require(h.textViews.first)
        #expect(!h.canvas.isAccessibilityElement())
        let english = Locale(identifier: "en")
        view.locale = english
        #expect(
            view.accessibilityLabel()
                == String(
                    localized: "editor.text.a11y", bundle: .snapflare(matching: english),
                    locale: english))

        h.state.endTextEditing()
        #expect(h.canvas.isAccessibilityElement())
        #expect(h.canvas.accessibilityRole() == .image)
    }
}
