import Combine
import CoreGraphics
import Testing

@testable import SnapFlare

/// The text tool in the editor state (F-005, M3.2b): how a text is begun, typed, ended and edited
/// again, and what that does to the selection, the history and the attribute bar. The words are
/// typed in a text view in the canvas, which tells the state what they are now; here that is
/// `textChanged(to:)`.
@MainActor
@Suite("EditorStateText")
struct EditorStateTextTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state(
        tool: EditorTool = .text, imageSize: CGSize = CGSize(width: 400, height: 300)
    ) -> EditorState {
        let state = EditorState(imageSize: imageSize, viewport: CGSize(width: 800, height: 600))
        state.selectTool(tool)
        return state
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func click(_ state: EditorState, at location: CGPoint, clickCount: Int = 1) {
        state.pointerDown(at: location, clickCount: clickCount)
        state.pointerUp(at: location, constrained: false)
    }

    /// Begins a text where the mouse goes down and types `words` into it, without ending it.
    private func begin(
        _ state: EditorState, at location: CGPoint = CGPoint(x: 50, y: 40),
        typing words: String = ""
    ) {
        click(state, at: location)
        if !words.isEmpty { state.textChanged(to: words) }
    }

    /// A text that is done: begun, typed into and ended. It is the one on top, and selected.
    @discardableResult
    private func write(
        _ words: String, in state: EditorState, at location: CGPoint = CGPoint(x: 50, y: 40)
    ) throws -> Annotation {
        begin(state, at: location, typing: words)
        state.endTextEditing()
        return try #require(state.annotations.last)
    }

    private func size(of words: String, _ size: TextSize = .pt24) -> CGSize {
        TextLayout.boxSize(of: words, size: size)
    }

    /// The mouse goes down in the box of `words` at (50, 40), 10 points in from its corner.
    private var insideTheFirstText: CGPoint { point(60, 50) }

    // MARK: The tool

    @Test("the text tool is between the spotlight and the mosaic, and draws texts")
    func tool() {
        #expect(EditorTool.text.kind == .text)
        #expect(EditorTool.allCases.firstIndex(of: .text) == 8)
        #expect(
            EditorTool.allCases.compactMap(\.kind).filter(\.isStroke)
                == [.pen, .highlight, .mosaic])
    }

    // MARK: Beginning

    @Test("a press with the text tool begins a text at the point, and that is the whole gesture")
    func beginning() throws {
        let state = state()
        state.pointerDown(at: point(50, 40))

        #expect(state.isEditingText)
        let editing = try #require(state.textEditing)
        #expect(editing.annotation.kind == .text)
        #expect(editing.annotation.start == point(50, 40))
        #expect(editing.annotation.text == "")
        #expect(editing.annotation.style == state.toolStyle(of: .text))
        let empty = size(of: "")
        #expect(editing.annotation.end == point(50 + empty.width, 40 + empty.height))

        // Nothing is made yet, nothing is selected, and there is nothing to undo.
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        #expect(!state.canUndo)
        // The box with nothing in it is what the canvas draws behind the text view.
        #expect(state.draft?.box == editing.annotation.box)
        #expect(state.draft?.text == "")

        // Letting go, or dragging, changes nothing: a press is all a text takes.
        state.pointerDragged(to: point(200, 200), constrained: false)
        state.pointerUp(at: point(200, 200), constrained: false)
        #expect(state.textEditing == editing)
        #expect(state.annotations.isEmpty)
    }

    @Test("the corner of the box is in the image, however far out the press was")
    func startIsInTheImage() {
        let presses = [
            (point(-30, -5), point(0, 0)), (point(520, 40), point(400, 40)),
            (point(50, 400), point(50, 300)), (point(-1, 301), point(0, 300)),
        ]
        for (pressed, corner) in presses {
            let state = state()
            state.pointerDown(at: pressed)
            #expect(state.textEditing?.annotation.start == corner, "\(pressed)")
        }
    }

    @Test("a text begins with the style of the text tool, which each tool keeps for itself")
    func beginsWithTheToolStyle() {
        let state = state()
        state.setColor(.blue)
        state.setTextSize(.pt36)
        state.setTextBackground(.solid)
        // The arrow has its own.
        #expect(state.toolStyle(of: .arrow) == AnnotationStyle())

        begin(state)
        #expect(
            state.textEditing?.annotation.style
                == AnnotationStyle(color: .blue, textSize: .pt36, textBackground: .solid))
    }

    @Test("the size of the text tool is 24 points at first, and a text begins with the one it has")
    func beginsWithTheToolSize() throws {
        let state = state()
        #expect(state.toolStyle(of: .text).textSize == .pt24)
        for size in TextSize.allCases {
            state.setTextSize(size)
            #expect(state.toolStyle(of: .text).textSize == size)
            #expect(state.attributes == .controls(kind: .text, style: state.toolStyle(of: .text)))

            begin(state, typing: "Hi")
            let editing = try #require(state.textEditing)
            #expect(editing.annotation.style.textSize == size, "\(size)")
            #expect(editing.annotation.box.size == self.size(of: "Hi", size), "\(size)")
            state.endTextEditing()
            state.undo()
        }
        // The other tools never had a size of their own to set.
        #expect(state.toolStyle(of: .arrow) == AnnotationStyle())
    }

    @Test("nothing can begin while a copy or a save is going on")
    func busy() {
        let state = state()
        state.beginExport()
        state.pointerDown(at: point(50, 40))
        #expect(!state.isEditingText)
        state.textChanged(to: "Hi")
        #expect(state.textEditing == nil)
    }

    @Test("words for a text that is not begun are nobody's")
    func wordsWithoutText() {
        let state = state()
        state.textChanged(to: "Hello")
        #expect(state.textEditing == nil)
        #expect(state.annotations.isEmpty)
        state.endTextEditing()
        #expect(!state.canUndo)
    }

    // MARK: Typing

    @Test("typing measures the box again from the same corner and changes nothing else")
    func typing() throws {
        let state = state()
        begin(state)

        state.textChanged(to: "Hello")
        var editing = try #require(state.textEditing)
        #expect(editing.annotation.text == "Hello")
        #expect(editing.annotation.start == point(50, 40))
        let hello = size(of: "Hello")
        #expect(editing.annotation.end == point(50 + hello.width, 40 + hello.height))
        // The text view draws the words, so what the canvas draws under it has none.
        #expect(state.draft?.box == editing.annotation.box)
        #expect(state.draft?.text == "")
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)

        // A second line: as wide as the longest, one line higher.
        state.textChanged(to: "Hello\nworld!")
        editing = try #require(state.textEditing)
        let two = size(of: "Hello\nworld!")
        #expect(editing.annotation.start == point(50, 40))
        #expect(editing.annotation.box.size == two)
        #expect(two.height > hello.height)

        // Out of the image, to the right: nothing stops it until the typing ends.
        state.textChanged(to: String(repeating: "W", count: 60))
        editing = try #require(state.textEditing)
        #expect(editing.annotation.box.maxX > 400)
        #expect(editing.annotation.start == point(50, 40))
    }

    @Test("typing does not wake what shows the state: the bars have nothing to show of it")
    func typingIsQuiet() {
        let state = state()
        begin(state)
        var woken = 0
        let subscription = state.objectWillChange.sink { woken += 1 }
        defer { subscription.cancel() }

        for length in 1...30 {
            state.textChanged(to: String(repeating: "a", count: length))
        }
        #expect(woken == 0)
        #expect(state.textEditing?.annotation.text.count == 30)
    }

    @Test("the canvas hears of each change of the text, and of nothing that is not one")
    func changes() {
        let state = state()
        var heard = 0
        let subscription = state.textEditingChanges.sink { heard += 1 }
        defer { subscription.cancel() }

        begin(state)
        #expect(heard == 1)
        state.textChanged(to: "a")
        #expect(heard == 2)
        // The same words again, and the same color again, are not changes.
        state.textChanged(to: "a")
        state.setColor(state.textEditing?.annotation.style.color ?? .red)
        #expect(heard == 2)
        state.setColor(.blue)
        #expect(heard == 3)
        state.endTextEditing()
        #expect(heard == 4)
        // Nothing to end.
        state.endTextEditing()
        #expect(heard == 4)
    }

    // MARK: Ending

    @Test("ending keeps the text, selects it, and leaves one step to undo")
    func ending() throws {
        let state = state()
        begin(state, typing: "Hello")
        state.endTextEditing()

        #expect(!state.isEditingText)
        #expect(state.draft == nil)
        let made = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(made.kind == .text)
        #expect(made.text == "Hello")
        #expect(made.start == point(50, 40))
        #expect(made.box.size == size(of: "Hello"))
        #expect(made.id == 1)
        // The text is selected, and the tool is the one it was.
        #expect(state.selection == made.id)
        #expect(state.tool == .text)
        #expect(state.canUndo)

        state.undo()
        #expect(state.annotations.isEmpty)
        state.redo()
        #expect(state.annotations == [made])
    }

    @Test("a text is one step, whatever it took to type: each key is not a step")
    func oneStep() {
        let state = state()
        begin(state)
        for words in ["H", "He", "Hel", "Hell", "Hello"] {
            state.textChanged(to: words)
        }
        state.endTextEditing()

        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
        state.redo()
        #expect(state.annotations.first?.text == "Hello")
    }

    @Test("what is after the words, spaces and line breaks, goes; what is before them stays")
    func trimming() throws {
        let state = state()
        try write("Hi  \n\n \t", in: state)
        #expect(state.annotations.last?.text == "Hi")
        #expect(state.annotations.last?.box.size == size(of: "Hi"))

        try write("   indented", in: state, at: point(50, 140))
        #expect(state.annotations.last?.text == "   indented")
    }

    @Test("a text without words, or with only spaces, is dropped and costs nothing")
    func dropped() throws {
        let state = state()
        for words in ["", "   ", "\n\n", " \t\n "] {
            begin(state, typing: words)
            state.endTextEditing()
            #expect(state.annotations.isEmpty, "\(words.debugDescription)")
            #expect(state.selection == nil)
            #expect(!state.canUndo)
        }
        // The id that was not used is the next one.
        let kept = try write("Hi", in: state)
        #expect(kept.id == 1)
    }

    @Test("ending leaves the box where the words put it, even past the edge of the image")
    func staysPastTheEdgeAtTheEnd() throws {
        let state = state()
        begin(state, at: point(380, 280), typing: "Hello")
        let whileTyping = try #require(state.textEditing?.annotation.box)
        #expect(whileTyping.maxX > 400)
        #expect(whileTyping.maxY > 300)

        state.endTextEditing()
        let made = try #require(state.annotations.first)
        // What you see is what you get: the box is not pulled back. Copy and save cut what hangs
        // past the image (Renderer clips to the picture).
        #expect(made.box == whileTyping)
        #expect(made.start == point(380, 280))
    }

    @Test("a text wider or higher than the image keeps the corner where it was typed")
    func biggerThanTheImage() throws {
        let state = state(imageSize: CGSize(width: 40, height: 30))
        begin(state, at: point(20, 15), typing: "Hello\nthere, wide world")
        state.endTextEditing()
        let made = try #require(state.annotations.first)
        #expect(made.start == point(20, 15))
        #expect(made.box.width > 40 && made.box.height > 30)
    }

    // MARK: Editing again

    @Test("the text tool on a text edits it: its words and look, the cursor after them")
    func editAgainWithTheTextTool() throws {
        let state = state()
        let first = try write("Hello", in: state)
        state.setColor(.blue)
        #expect(state.annotations.first?.style.color == .blue)
        let before = try #require(state.annotations.first)

        state.pointerDown(at: insideTheFirstText)
        #expect(state.isEditingText)
        let editing = try #require(state.textEditing)
        #expect(editing.annotation == before)
        #expect(editing.annotation.id == first.id)
        // It makes way for what is typed in its place, and the selection goes.
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        #expect(state.draft?.box == before.box)
        // The look it has is the look of the bar, which is not the look of the tool.
        #expect(state.attributes == .controls(kind: .text, style: before.style))

        state.pointerUp(at: insideTheFirstText, constrained: false)
        #expect(state.isEditingText)
    }

    @Test("the select tool edits a text on a double click, and only on that")
    func editAgainWithTheSelectTool() throws {
        let state = state()
        let text = try write("Hello", in: state)
        state.selectTool(.select)

        click(state, at: insideTheFirstText)
        #expect(!state.isEditingText)
        #expect(state.selection == text.id)

        click(state, at: insideTheFirstText, clickCount: 2)
        #expect(state.isEditingText)
        #expect(state.textEditing?.annotation == text)
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)
        #expect(state.tool == .select)
    }

    @Test("a double click on something that is not a text selects it like a click does")
    func doubleClickOnAnArrow() {
        let state = state(tool: .arrow)
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(200, 50), constrained: false)
        state.pointerUp(at: point(200, 50), constrained: false)
        state.selectTool(.select)

        click(state, at: point(100, 50), clickCount: 2)
        #expect(!state.isEditingText)
        #expect(state.selection == state.annotations.first?.id)
    }

    @Test("a double click that hits a mosaic over the text edits nothing, the text tool does")
    func coveredByAMosaic() throws {
        let state = state()
        let text = try write("Hello", in: state)
        state.selectTool(.mosaic)
        state.pointerDown(at: point(40, 58))
        state.pointerDragged(to: point(100, 58), constrained: false)
        state.pointerUp(at: point(130, 58), constrained: false)
        #expect(state.annotations.count == 2)

        state.selectTool(.select)
        click(state, at: insideTheFirstText, clickCount: 2)
        #expect(!state.isEditingText)
        #expect(state.selection == state.annotations.last?.id)

        // The text tool takes the text, not the mosaic.
        state.selectTool(.text)
        state.pointerDown(at: insideTheFirstText)
        #expect(state.textEditing?.annotation == text)
        #expect(state.annotations.count == 1)
    }

    @Test("of two texts that overlap the one on top is edited")
    func topmost() throws {
        let state = state()
        try write("Below", in: state, at: point(50, 40))
        // The corner is above the first box, so this makes a text and does not edit the first.
        let above = try write("Above", in: state, at: point(100, 20))
        #expect(state.annotations.count == 2)

        // Where the two boxes are one over the other.
        state.pointerDown(at: point(110, 45))
        #expect(state.textEditing?.annotation == above)
    }

    @Test("a text that is edited goes back where it was among the annotations")
    func staysWhereItWas() throws {
        let state = state()
        try write("First", in: state, at: point(50, 40))
        state.selectTool(.arrow)
        state.pointerDown(at: point(50, 200))
        state.pointerDragged(to: point(300, 200), constrained: false)
        state.pointerUp(at: point(300, 200), constrained: false)
        state.selectTool(.text)
        try write("Second", in: state, at: point(50, 100))
        #expect(state.annotations.map(\.kind) == [.text, .arrow, .text])

        state.pointerDown(at: insideTheFirstText)
        state.textChanged(to: "Changed")
        state.endTextEditing()
        #expect(state.annotations.map(\.kind) == [.text, .arrow, .text])
        #expect(state.annotations.first?.text == "Changed")
        #expect(state.annotations.first?.id == 1)
        #expect(state.annotations.last?.text == "Second")
    }

    @Test("editing again is one step, and undoing it brings the old words back")
    func editIsOneStep() throws {
        let state = state()
        let old = try write("Hello", in: state)

        state.pointerDown(at: insideTheFirstText)
        state.textChanged(to: "Hello, world")
        state.setColor(.green)
        state.textChanged(to: "Hello, world!")
        state.endTextEditing()
        #expect(state.annotations.first?.text == "Hello, world!")
        #expect(state.annotations.first?.style.color == .green)
        #expect(state.selection == old.id)

        state.undo()
        #expect(state.annotations == [old])
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("editing again and changing nothing is no step")
    func nothingChanged() throws {
        let state = state()
        let old = try write("Hello", in: state)

        state.pointerDown(at: insideTheFirstText)
        state.endTextEditing()
        #expect(state.annotations == [old])
        #expect(state.selection == old.id)
        // The one step there is is the first one.
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("emptied, a text is deleted: one step that undo takes back")
    func emptiedIsDeleted() throws {
        let state = state()
        let old = try write("Hello", in: state)

        state.pointerDown(at: insideTheFirstText)
        state.textChanged(to: "")
        state.endTextEditing()
        #expect(state.annotations.isEmpty)
        #expect(state.selection == nil)

        state.undo()
        #expect(state.annotations == [old])
    }

    // MARK: What ends the typing

    @Test("a click on the canvas ends the typing and then does what a click does")
    func clickElsewhere() throws {
        // With the text tool, a new text begins where the click is.
        let state = state()
        begin(state, typing: "Hello")
        state.pointerDown(at: point(200, 200))
        #expect(state.annotations.count == 1)
        #expect(state.annotations.first?.text == "Hello")
        #expect(state.textEditing?.annotation.start == point(200, 200))
        #expect(state.textEditing?.annotation.text == "")
        #expect(state.selection == nil)
        state.pointerUp(at: point(200, 200), constrained: false)

        // With the select tool, what is under it is selected, or nothing is.
        let other = self.state()
        let text = try write("Hello", in: other)
        other.selectTool(.select)
        click(other, at: insideTheFirstText, clickCount: 2)
        #expect(other.isEditingText)
        other.pointerDown(at: point(300, 250))
        #expect(!other.isEditingText)
        #expect(other.annotations == [text])
        #expect(other.selection == nil)
        other.pointerUp(at: point(300, 250), constrained: false)

        click(other, at: insideTheFirstText, clickCount: 2)
        other.textChanged(to: "Hello again")
        other.pointerDown(at: point(300, 250))
        #expect(other.annotations.first?.text == "Hello again")
    }

    @Test("these end the typing and keep the words")
    func endersThatKeep() {
        let enders: [(name: String, act: (EditorState) -> Void, selected: Bool)] = [
            ("Esc", { $0.escape() }, true),
            ("the same tool", { $0.selectTool(.text) }, true),
            ("another tool", { $0.selectTool(.arrow) }, false),
            ("redo", { $0.redo() }, true),
            ("copy", { $0.copySelection() }, true),
            ("paste", { $0.paste() }, true),
            ("a copy or a save", { $0.beginExport() }, true),
        ]
        for (name, act, selected) in enders {
            let state = state()
            begin(state, typing: "Hello")
            act(state)

            #expect(!state.isEditingText, "\(name)")
            #expect(state.draft == nil, "\(name)")
            #expect(state.annotations.map(\.text) == ["Hello"], "\(name)")
            #expect((state.selection != nil) == selected, "\(name)")
        }
    }

    @Test("undo and delete end the typing first, and then do their own")
    func endersThatAct() {
        let undo = state()
        begin(undo, typing: "Hello")
        undo.undo()
        #expect(!undo.isEditingText)
        #expect(undo.annotations.isEmpty)
        #expect(undo.canRedo)

        // The text that is selected when the typing ends is the one that is deleted.
        let delete = state()
        begin(delete, typing: "Hello")
        delete.deleteSelection()
        #expect(!delete.isEditingText)
        #expect(delete.annotations.isEmpty)
    }

    @Test("zooming, the size of the window and the look of the text do not end the typing")
    func notEnders() {
        let state = state()
        begin(state, typing: "Hello")
        state.zoomIn()
        state.zoomOut()
        state.actualSize()
        state.fitToWindow()
        state.toggleFit()
        state.userZoomed(to: 2)
        state.viewportChanged(to: CGSize(width: 500, height: 400))
        state.setColor(.blue)
        state.setTextSize(.pt36)
        state.setTextBackground(.solid)
        #expect(state.isEditingText)
        #expect(state.textEditing?.annotation.text == "Hello")
        #expect(state.annotations.isEmpty)
    }

    // MARK: The look

    @Test("what the bar shows while typing is the text the user is typing")
    func attributesWhileTyping() {
        let state = state(tool: .select)
        #expect(state.attributes == .nothing)
        state.selectTool(.text)
        #expect(state.attributes == .controls(kind: .text, style: AnnotationStyle()))

        begin(state, typing: "Hello")
        state.setColor(.purple)
        #expect(
            state.attributes == .controls(kind: .text, style: AnnotationStyle(color: .purple)))

        // Typed again, it is that text the bar shows, and not the look the tool has by now.
        state.endTextEditing()
        state.selectTool(.select)
        state.selectTool(.text)
        state.setColor(.green)
        #expect(state.toolStyle(of: .text).color == .green)
        click(state, at: insideTheFirstText)
        #expect(state.isEditingText)
        #expect(
            state.attributes == .controls(kind: .text, style: AnnotationStyle(color: .purple)))
    }

    @Test("the look changes the text that is being typed, and what comes next")
    func lookWhileTyping() throws {
        let state = state()
        begin(state, typing: "Hello")
        let start = try #require(state.textEditing?.annotation.start)

        state.setColor(.blue)
        state.setTextBackground(.solid)
        var editing = try #require(state.textEditing)
        #expect(editing.annotation.style == AnnotationStyle(color: .blue, textBackground: .solid))
        // Neither of those changes the size of the words.
        #expect(editing.annotation.box.size == size(of: "Hello"))

        state.setTextSize(.pt36)
        editing = try #require(state.textEditing)
        #expect(editing.annotation.start == start)
        #expect(editing.annotation.box.size == size(of: "Hello", .pt36))
        #expect(editing.annotation.box.size.width > size(of: "Hello").width)

        // The text tool is left with that look, and no step was made by any of it.
        #expect(
            state.toolStyle(of: .text)
                == AnnotationStyle(color: .blue, textSize: .pt36, textBackground: .solid))
        #expect(!state.canUndo)
        #expect(state.annotations.isEmpty)

        state.endTextEditing()
        #expect(state.annotations.first?.style == editing.annotation.style)
        #expect(state.annotations.first?.box == editing.annotation.box)
    }

    @Test("each of the eight sizes measures the box of the text being typed again, from its corner")
    func eachSizeWhileTyping() throws {
        let state = state()
        begin(state, typing: "Hello")
        let start = try #require(state.textEditing?.annotation.start)
        for size in TextSize.allCases {
            state.setTextSize(size)
            let editing = try #require(state.textEditing)
            #expect(editing.annotation.style.textSize == size, "\(size)")
            #expect(editing.annotation.start == start, "\(size)")
            #expect(editing.annotation.box.size == self.size(of: "Hello", size), "\(size)")
            #expect(state.draft?.box == editing.annotation.box, "\(size)")
        }
        #expect(!state.canUndo)
        #expect(state.toolStyle(of: .text).textSize == .pt96)
    }

    @Test("the width of a line is not for a text, whose size is set on its own")
    func widthIsNotForText() throws {
        let state = state()
        begin(state, typing: "Hello")
        let typing = state.textEditing
        state.setWidth(.thick)
        #expect(state.textEditing == typing)
        #expect(state.toolStyle(of: .text).width == .medium)

        state.endTextEditing()
        let made = try #require(state.annotations.first)
        state.setWidth(.thin)
        #expect(state.annotations == [made])
        #expect(state.toolStyle(of: .text).width == .medium)
        // The text is the one step there is.
        state.undo()
        #expect(!state.canUndo)
    }

    @Test("the size of a text is not for the other kinds: they keep the look they have")
    func sizeIsNotForTheOthers() throws {
        let state = state(tool: .arrow)
        state.setTextSize(.pt96)
        #expect(state.toolStyle(of: .arrow) == AnnotationStyle())
        #expect(state.toolStyle(of: .text) == AnnotationStyle())

        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(200, 50), constrained: false)
        state.pointerUp(at: point(200, 50), constrained: false)
        let arrow = try #require(state.annotations.first)
        #expect(state.selection == arrow.id)

        state.setTextSize(.pt12)
        #expect(state.annotations == [arrow])
        #expect(state.toolStyle(of: .arrow) == AnnotationStyle())
        // Only the arrow is a step.
        state.undo()
        #expect(!state.canUndo)
    }

    @Test("what a text does not have is not set on it")
    func notForText() {
        let state = state()
        begin(state, typing: "Hello")
        let before = state.textEditing
        state.setEffect(.blur)
        state.setStrength(.strong)
        #expect(state.textEditing == before)
        #expect(state.toolStyle(of: .text).effect == AnnotationStyle().effect)
    }

    @Test(
        "the look of a selected text changes it, as one step each, and the size measures it again")
    func lookOfASelectedText() throws {
        let state = state()
        let text = try write("Hello", in: state, at: point(350, 40))
        // Near the right edge the box already hangs past the image; ending leaves it there.
        #expect(text.start == point(350, 40))
        #expect(text.box.maxX > 400)

        state.setColor(.green)
        #expect(state.annotations.first?.style.color == .green)
        #expect(state.annotations.first?.box == text.box)

        state.setTextBackground(.solid)
        #expect(state.annotations.first?.style.textBackground == .solid)
        #expect(state.annotations.first?.box == text.box)

        // A larger size grows the box to the right from the same corner, past the edge.
        state.setTextSize(.pt36)
        let large = size(of: "Hello", .pt36)
        let grown = try #require(state.annotations.first)
        #expect(grown.box.size == large)
        #expect(grown.start == text.start)
        #expect(grown.box.maxX > 400)

        state.undo()
        state.undo()
        state.undo()
        #expect(state.annotations == [text])
    }

    @Test("each of the eight sizes is a step of a selected text, which undo takes back")
    func eachSizeOfASelectedText() throws {
        let state = state()
        let text = try write("Hello", in: state)
        var steps = 0
        for size in TextSize.allCases where size != text.style.textSize {
            state.setTextSize(size)
            steps += 1
            let changed = try #require(state.annotations.first)
            #expect(changed.style.textSize == size, "\(size)")
            #expect(changed.start == text.start, "\(size)")
            #expect(changed.box.size == self.size(of: "Hello", size), "\(size)")
        }
        // One step for each size, and the 24 points that it had is not one.
        #expect(steps == TextSize.allCases.count - 1)
        for _ in 0..<steps { state.undo() }
        #expect(state.annotations == [text])
        state.undo()
        #expect(!state.canUndo)
    }

    @Test("the corner of a text stays where it is when it grows inside the image")
    func cornerStays() throws {
        let state = state()
        let text = try write("Hello", in: state)
        state.setTextSize(.pt36)
        let grown = try #require(state.annotations.first)
        #expect(grown.start == text.start)
        #expect(grown.box.size == size(of: "Hello", .pt36))
    }

    @Test("a look that is the look it has leaves no step")
    func sameLook() throws {
        let state = state()
        try write("Hello", in: state)
        state.setColor(.red)
        state.setTextSize(.pt24)
        state.setTextBackground(.none)
        state.undo()
        #expect(!state.canUndo)
        #expect(state.annotations.isEmpty)
    }

    // MARK: Moving, copying, pasting

    @Test("a text is moved by dragging it with the select tool, in one step, whole")
    func moving() throws {
        let state = state()
        let text = try write("Hello", in: state)
        state.selectTool(.select)
        state.pointerDown(at: insideTheFirstText)
        state.pointerDragged(to: point(100, 90), constrained: false)
        state.pointerUp(at: point(100, 90), constrained: false)

        let moved = try #require(state.annotations.first)
        #expect(moved.text == "Hello")
        #expect(moved.box.size == text.box.size)
        #expect(moved.start == point(90, 80))
        state.undo()
        #expect(state.annotations == [text])
    }

    @Test("a text is copied and pasted whole, a step to the right and down, and selected")
    func pasting() throws {
        let state = state()
        let text = try write("Hello", in: state)
        state.setColor(.purple)
        state.copySelection()
        state.paste()

        #expect(state.annotations.count == 2)
        let pasted = try #require(state.annotations.last)
        #expect(pasted.kind == .text)
        #expect(pasted.text == "Hello")
        #expect(pasted.style.color == .purple)
        #expect(pasted.id != text.id)
        #expect(pasted.start == CGPoint(x: text.start.x + 20, y: text.start.y + 20))
        #expect(pasted.box.size == text.box.size)
        #expect(state.selection == pasted.id)
        #expect(state.tool == .select)
    }

    @Test("a text is an annotation that closing the window would lose")
    func hasAnnotations() throws {
        let state = state()
        #expect(!state.hasAnnotations)
        try write("Hello", in: state)
        #expect(state.hasAnnotations)
    }
}
