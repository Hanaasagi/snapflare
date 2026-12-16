import CoreGraphics
import Testing

@testable import SnapFlare

@MainActor
@Suite("EditorCommands")
struct EditorCommandsTests {
    /// The three things only the window can do, counted, and a sheet that can be put up.
    @MainActor
    private final class Window {
        var copies = 0
        var saves = 0
        var closes = 0
        var hasSheet = false
        /// Whether an input method is composing in the text view.
        var isComposing = false
        /// Whether a number is being typed in a field of the panel of the decoration.
        var isTypingInField = false
    }

    @MainActor
    private struct Fixture {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        let window = Window()
        let commands: EditorCommands

        init() {
            let state = state
            let window = window
            commands = EditorCommands(
                state: state, hasSheet: { window.hasSheet },
                copy: { window.copies += 1 }, save: { window.saves += 1 },
                close: { window.closes += 1 }, isComposing: { window.isComposing },
                isTypingInField: { window.isTypingInField })
        }

        /// A text that is being typed: the text tool pressed at (50, 50), with `words` in it.
        func type(_ words: String = "Hi") {
            state.selectTool(.text)
            state.pointerDown(at: CGPoint(x: 50, y: 50))
            state.textChanged(to: words)
        }

        /// One arrow, selected.
        func draw() {
            state.pointerDown(at: CGPoint(x: 50, y: 50))
            state.pointerDragged(to: CGPoint(x: 150, y: 100), constrained: false)
            state.pointerUp(at: CGPoint(x: 150, y: 100), constrained: false)
        }
    }

    private func key(_ keyCode: UInt16, _ characters: String, _ modifiers: EditorKeyEvent.Modifiers)
        -> EditorKeyEvent
    {
        EditorKeyEvent(keyCode: keyCode, characters: characters, modifiers: modifiers)
    }

    @Test("each action reaches what it is for")
    func actions() {
        let fixture = Fixture()
        fixture.draw()
        #expect(fixture.state.annotations.count == 1)

        fixture.commands.perform(.undo)
        #expect(fixture.state.annotations.isEmpty)
        fixture.commands.perform(.redo)
        #expect(fixture.state.annotations.count == 1)

        // The selection tool takes hold of the arrow with a click on its line.
        fixture.state.selectTool(.select)
        fixture.state.pointerDown(at: CGPoint(x: 100, y: 75))
        fixture.state.pointerUp(at: CGPoint(x: 100, y: 75), constrained: false)
        #expect(fixture.state.selection != nil)
        fixture.commands.perform(.escape)
        #expect(fixture.state.selection == nil)
        fixture.state.pointerDown(at: CGPoint(x: 100, y: 75))
        fixture.state.pointerUp(at: CGPoint(x: 100, y: 75), constrained: false)
        fixture.commands.perform(.deleteSelection)
        #expect(fixture.state.annotations.isEmpty)

        fixture.commands.perform(.copy)
        fixture.commands.perform(.save)
        fixture.commands.perform(.close)
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (1, 1, 1))
    }

    @Test("⌘C right after a stroke copies the picture: a stroke is not selected when it is drawn")
    func copyAfterAStroke() {
        let fixture = Fixture()
        for tool in [EditorTool.pen, .mosaic] {
            fixture.state.selectTool(tool)
            fixture.state.pointerDown(at: CGPoint(x: 50, y: 50))
            fixture.state.pointerDragged(to: CGPoint(x: 150, y: 100), constrained: false)
            fixture.state.pointerUp(at: CGPoint(x: 150, y: 100), constrained: false)
            #expect(fixture.state.selection == nil, "\(tool)")

            fixture.commands.perform(.copy)
        }
        #expect(fixture.window.copies == 2)
        #expect(!fixture.state.canPaste)
    }

    @Test("the zoom actions zoom")
    func zoom() {
        let fixture = Fixture()
        #expect(fixture.state.zoom.mode == .fit)
        fixture.commands.perform(.zoomIn)
        #expect(fixture.state.zoom == .fixed(1.25))
        fixture.commands.perform(.zoomOut)
        fixture.commands.perform(.zoomOut)
        #expect(fixture.state.zoom == .fixed(0.8))
        fixture.commands.perform(.zoomToActualSize)
        #expect(fixture.state.zoom == .actualSize)
        fixture.commands.perform(.zoomToFit)
        #expect(fixture.state.zoom.mode == .fit)
    }

    @Test("while an export is under way the shortcuts do nothing")
    func busy() {
        let fixture = Fixture()
        fixture.draw()
        fixture.state.beginExport()

        for action in [
            EditorAction.undo, .redo, .copy, .save, .close, .zoomIn, .zoomOut, .zoomToFit,
            .zoomToActualSize, .deleteSelection, .escape,
        ] {
            fixture.commands.perform(action)
        }
        #expect(fixture.state.annotations.count == 1)
        #expect(fixture.state.selection != nil)
        #expect(fixture.state.zoom.mode == .fit)
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))

        fixture.state.endExport()
        // The arrow is still selected, which ⌘C would copy as an annotation; with nothing selected
        // it is the picture.
        fixture.commands.perform(.escape)
        fixture.commands.perform(.copy)
        #expect(fixture.window.copies == 1)
    }

    @Test("while a sheet is on the window the shortcuts do nothing")
    func sheet() {
        let fixture = Fixture()
        fixture.draw()
        fixture.window.hasSheet = true

        for action in [EditorAction.undo, .copy, .save, .close, .zoomIn, .deleteSelection, .escape]
        {
            fixture.commands.perform(action)
        }
        #expect(fixture.state.annotations.count == 1)
        #expect(fixture.state.selection != nil)
        #expect(fixture.state.zoom.mode == .fit)
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))

        fixture.window.hasSheet = false
        fixture.commands.perform(.undo)
        #expect(fixture.state.annotations.isEmpty)
    }

    @Test("a key press is taken when it is a shortcut, also when nothing is done with it")
    func handling() {
        let fixture = Fixture()
        fixture.draw()
        // Nothing selected, so that ⌘C copies the picture.
        fixture.state.escape()

        #expect(fixture.commands.handle(key(8, "c", [.command])))
        #expect(fixture.window.copies == 1)
        #expect(fixture.commands.handle(key(6, "z", [.command])))
        #expect(fixture.state.annotations.isEmpty)

        // Taken, though there is nothing copied to paste.
        #expect(fixture.commands.handle(key(9, "v", [.command])))
        #expect(fixture.state.annotations.isEmpty)

        // Not a shortcut: not taken, so the system gets it.
        #expect(!fixture.commands.handle(key(12, "q", [.command])))
        #expect(!fixture.commands.handle(key(6, "z", [.command, .option])))
        #expect(!fixture.commands.handle(key(9, "v", [])))

        // While busy and while a sheet is up it is taken, and does nothing.
        fixture.state.beginExport()
        #expect(fixture.commands.handle(key(8, "c", [.command])))
        #expect(fixture.window.copies == 1)
        fixture.state.endExport()
        fixture.window.hasSheet = true
        #expect(fixture.commands.handle(key(8, "c", [.command])))
        #expect(fixture.window.copies == 1)
    }

    // MARK: Copy and paste of annotations

    @Test("⌘C with an annotation selected copies that annotation, not the picture")
    func copyWithASelection() {
        let fixture = Fixture()
        fixture.draw()
        #expect(fixture.state.selection != nil)

        fixture.commands.perform(.copy)

        // Nothing was exported and nothing closed; the annotation can be pasted.
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))
        #expect(fixture.state.canPaste)
        #expect(fixture.state.annotations.count == 1)
    }

    @Test("⌘C with nothing selected copies the picture, as the Copy button does")
    func copyWithoutASelection() {
        let fixture = Fixture()
        fixture.draw()
        fixture.commands.perform(.escape)

        fixture.commands.perform(.copy)

        #expect(fixture.window.copies == 1)
        // The picture was copied, so no annotation is kept for pasting.
        #expect(!fixture.state.canPaste)
    }

    @Test("⌘V pastes the copied annotation, and does nothing when none was copied")
    func paste() {
        let fixture = Fixture()
        fixture.draw()

        fixture.commands.perform(.paste)
        #expect(fixture.state.annotations.count == 1)

        fixture.commands.perform(.copy)
        fixture.commands.perform(.paste)
        #expect(fixture.state.annotations.count == 2)
        #expect(fixture.state.selection == fixture.state.annotations.last?.id)
        #expect(fixture.window.copies == 0)
        // The copy can be dragged at once: the select tool is on.
        #expect(fixture.state.tool == .select)
    }

    @Test("while an export is under way or a sheet is on the window, copy and paste do nothing")
    func copyAndPasteWhileBlocked() {
        let fixture = Fixture()
        fixture.draw()

        fixture.window.hasSheet = true
        fixture.commands.perform(.copy)
        #expect(!fixture.state.canPaste)

        fixture.window.hasSheet = false
        fixture.commands.perform(.copy)
        #expect(fixture.state.canPaste)

        fixture.window.hasSheet = true
        fixture.commands.perform(.paste)
        #expect(fixture.state.annotations.count == 1)

        fixture.window.hasSheet = false
        fixture.state.beginExport()
        fixture.commands.perform(.paste)
        #expect(fixture.state.annotations.count == 1)

        fixture.state.endExport()
        fixture.commands.perform(.paste)
        #expect(fixture.state.annotations.count == 2)
    }

    @Test("Esc cancels a drag in progress, and with none takes the selection off")
    func escape() {
        let fixture = Fixture()
        fixture.state.pointerDown(at: CGPoint(x: 50, y: 50))
        fixture.state.pointerDragged(to: CGPoint(x: 150, y: 100), constrained: false)
        #expect(fixture.state.draft != nil)

        #expect(fixture.commands.handle(key(53, "\u{1B}", [])))
        #expect(fixture.state.draft == nil)
        fixture.state.pointerUp(at: CGPoint(x: 150, y: 100), constrained: false)
        #expect(fixture.state.annotations.isEmpty)

        fixture.draw()
        #expect(fixture.state.selection != nil)
        #expect(fixture.commands.handle(key(53, "\u{1B}", [])))
        #expect(fixture.state.selection == nil)
        // The window is not closed by it.
        #expect(fixture.window.closes == 0)
    }

    // MARK: The arrow keys

    @Test("an arrow key moves the selected annotation a point, and ⇧ moves it ten")
    func arrowKeys() {
        let fixture = Fixture()
        fixture.draw()
        #expect(fixture.state.annotations.first?.start == CGPoint(x: 50, y: 50))

        #expect(fixture.commands.handle(key(124, "\u{F703}", [])))
        #expect(fixture.state.annotations.first?.start == CGPoint(x: 51, y: 50))
        #expect(fixture.commands.handle(key(125, "\u{F701}", [.shift])))
        #expect(fixture.state.annotations.first?.start == CGPoint(x: 51, y: 60))
        #expect(fixture.commands.handle(key(123, "\u{F702}", [])))
        #expect(fixture.commands.handle(key(126, "\u{F700}", [.shift])))
        #expect(fixture.state.annotations.first?.start == CGPoint(x: 50, y: 50))
        #expect(fixture.state.annotations.first?.end == CGPoint(x: 150, y: 100))
    }

    @Test("an arrow key is left to the others when there is nothing for it to move")
    func arrowKeysWithNothingToMove() {
        let fixture = Fixture()
        let right = key(124, "\u{F703}", [])
        // Nothing is selected, and nothing is on the picture.
        #expect(!fixture.commands.handle(right))
        fixture.draw()
        fixture.state.escape()
        #expect(!fixture.commands.handle(right))
        #expect(fixture.state.annotations.first?.start == CGPoint(x: 50, y: 50))

        // With the arrow selected again but a copy going on, it is not ours either.
        fixture.state.selectTool(.select)
        fixture.state.pointerDown(at: CGPoint(x: 100, y: 75))
        fixture.state.pointerUp(at: CGPoint(x: 100, y: 75), constrained: false)
        #expect(fixture.state.selection != nil)
        fixture.state.beginExport()
        #expect(!fixture.commands.handle(right))
        fixture.state.endExport()
        #expect(fixture.commands.handle(right))
    }

    @Test("an arrow key is the text's while it is typed, and the field's while a number is")
    func arrowKeysWhileTyping() {
        let fixture = Fixture()
        fixture.draw()
        fixture.type("Hi")
        let annotations = fixture.state.annotations
        #expect(!fixture.commands.handle(key(124, "\u{F703}", [])))
        #expect(!fixture.commands.handle(key(123, "\u{F702}", [.shift])))
        #expect(fixture.state.annotations == annotations)
        #expect(fixture.state.isEditingText)

        fixture.state.endTextEditing()
        fixture.window.isTypingInField = true
        #expect(!fixture.commands.handle(key(124, "\u{F703}", [])))
        fixture.window.isTypingInField = false
        fixture.window.isComposing = true
        #expect(!fixture.commands.handle(key(124, "\u{F703}", [])))
    }

    @Test("with the crop tool an arrow key moves the selection that was chosen")
    func arrowKeysWithTheCropTool() {
        let fixture = Fixture()
        fixture.state.selectTool(.crop)
        #expect(!fixture.commands.handle(key(124, "\u{F703}", [])))
        fixture.state.pointerDown(at: CGPoint(x: 100, y: 100))
        fixture.state.pointerDragged(to: CGPoint(x: 300, y: 200), constrained: false)
        fixture.state.pointerUp(at: CGPoint(x: 300, y: 200), constrained: false)
        #expect(fixture.commands.handle(key(124, "\u{F703}", [.shift])))
        #expect(
            fixture.state.cropSelection == CGRect(x: 110, y: 100, width: 200, height: 100))
    }

    // MARK: While a text is typed

    @Test(
        "while a text is typed the keys of editing are the text view's, and the window leaves them")
    func typingLeavesTheKeysOfEditing() {
        let fixture = Fixture()
        fixture.draw()
        let annotations = fixture.state.annotations
        fixture.type("Hi")

        let left: [(String, EditorKeyEvent)] = [
            ("⌘Z", key(6, "z", [.command])), ("⇧⌘Z", key(6, "z", [.command, .shift])),
            ("⌘C", key(8, "c", [.command])), ("⌘V", key(9, "v", [.command])),
            ("Delete", key(51, "\u{7F}", [])), ("Forward delete", key(117, "\u{F728}", [])),
            ("Esc", key(53, "\u{1B}", [])),
        ]
        for (name, event) in left {
            #expect(!fixture.commands.handle(event), "\(name)")
        }

        // Nothing was done: the typing goes on, with its words, and the annotations are as they were.
        #expect(fixture.state.isEditingText)
        #expect(fixture.state.textEditing?.annotation.text == "Hi")
        #expect(fixture.state.annotations == annotations)
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))
        #expect(!fixture.state.canPaste)
    }

    @Test("while a text is typed the window keeps ⌘S, ⌘W and the zoom")
    func typingKeepsTheWindowKeys() {
        let fixture = Fixture()
        fixture.type()

        #expect(fixture.commands.handle(key(1, "s", [.command])))
        #expect(fixture.commands.handle(key(13, "w", [.command])))
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 1, 1))

        #expect(fixture.commands.handle(key(24, "=", [.command])))
        #expect(fixture.state.zoom == .fixed(1.25))
        #expect(fixture.commands.handle(key(27, "-", [.command])))
        #expect(fixture.commands.handle(key(27, "-", [.command])))
        #expect(fixture.state.zoom == .fixed(0.8))
        #expect(fixture.commands.handle(key(18, "1", [.command])))
        #expect(fixture.state.zoom == .actualSize)
        #expect(fixture.commands.handle(key(29, "0", [.command])))
        #expect(fixture.state.zoom.mode == .fit)

        // The zoom does not end the typing; only what the closures do could.
        #expect(fixture.state.isEditingText)
        #expect(fixture.state.textEditing?.annotation.text == "Hi")
    }

    @Test("while an input method is composing the window takes no key at all")
    func composingTakesNothing() {
        let fixture = Fixture()
        fixture.type()
        fixture.window.isComposing = true

        let keys: [EditorKeyEvent] = [
            key(1, "s", [.command]), key(13, "w", [.command]), key(24, "=", [.command]),
            key(29, "0", [.command]), key(6, "z", [.command]), key(53, "\u{1B}", []),
            key(51, "\u{7F}", []),
        ]
        for event in keys {
            #expect(!fixture.commands.handle(event), "\(event)")
        }
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))
        #expect(fixture.state.zoom.mode == .fit)
        #expect(fixture.state.textEditing?.annotation.text == "Hi")

        // Once the words are in, the window has its keys again.
        fixture.window.isComposing = false
        #expect(fixture.commands.handle(key(1, "s", [.command])))
        #expect(fixture.window.saves == 1)
    }

    @Test(
        "while a number is typed in the panel the window keeps ⌘S, ⌘W and the zoom, and the field has the rest"
    )
    func typingInAFieldKeepsTheWindowKeys() {
        let fixture = Fixture()
        fixture.draw()
        fixture.window.isTypingInField = true

        // ⌘Z, ⇧⌘Z, ⌘C, ⌘V, Delete and Esc are the field's: undoing in a field is undoing what
        // was typed in it, and not taking the arrow off the picture.
        let theFields: [EditorKeyEvent] = [
            key(6, "z", [.command]), key(6, "z", [.command, .shift]), key(8, "c", [.command]),
            key(9, "v", [.command]), key(51, "\u{7F}", []), key(53, "\u{1B}", []),
        ]
        for event in theFields {
            #expect(!fixture.commands.handle(event), "\(event)")
        }
        #expect(fixture.state.annotations.count == 1)
        #expect(!fixture.state.canPaste)
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 0, 0))

        #expect(fixture.commands.handle(key(1, "s", [.command])))
        #expect(fixture.commands.handle(key(13, "w", [.command])))
        #expect((fixture.window.copies, fixture.window.saves, fixture.window.closes) == (0, 1, 1))
        #expect(fixture.commands.handle(key(24, "=", [.command])))
        #expect(fixture.state.zoom == .fixed(1.25))
        #expect(fixture.commands.handle(key(29, "0", [.command])))
        #expect(fixture.state.zoom.mode == .fit)
    }

    @Test("when the field lets go of the keyboard the keys are the window's again")
    func afterTheField() {
        let fixture = Fixture()
        fixture.draw()
        fixture.window.isTypingInField = true
        #expect(!fixture.commands.handle(key(6, "z", [.command])))
        #expect(fixture.state.annotations.count == 1)

        fixture.window.isTypingInField = false
        #expect(fixture.commands.handle(key(6, "z", [.command])))
        #expect(fixture.state.annotations.isEmpty)
    }

    @Test("an input method that is composing has every key, in a field as in a text")
    func composingInAField() {
        let fixture = Fixture()
        fixture.window.isTypingInField = true
        fixture.window.isComposing = true
        #expect(!fixture.commands.handle(key(1, "s", [.command])))
        #expect(fixture.window.saves == 0)
    }

    @Test("once the typing is over the keys are the window's again, as they were before")
    func afterTheTyping() {
        let fixture = Fixture()
        fixture.type("Hi")
        fixture.state.endTextEditing()
        #expect(fixture.state.annotations.count == 1)

        // The text is selected: Delete deletes it, ⌘C copies it, Esc lets go of it.
        #expect(fixture.commands.handle(key(8, "c", [.command])))
        #expect(fixture.state.canPaste)
        #expect(fixture.window.copies == 0)
        #expect(fixture.commands.handle(key(53, "\u{1B}", [])))
        #expect(fixture.state.selection == nil)
        #expect(fixture.commands.handle(key(6, "z", [.command])))
        #expect(fixture.state.annotations.isEmpty)
    }
}
