import CoreGraphics
import Testing

@testable import SnapFlare

/// The automatic mosaic in the editor state (F-103, M6.2): how the regions that detection found
/// are put on and taken off, what they are to the history, the selection and the closing of the
/// window, and how a result that comes in the middle of a drag or of typing waits for the end of
/// it.
@MainActor
@Suite("EditorStateAutoRegion")
struct EditorStateAutoRegionTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state(tool: EditorTool = .select) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        state.selectTool(tool)
        return state
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// Two lines of text that detection found, one above the other.
    private var found: [CGRect] { [rect(20, 20, 120, 16), rect(20, 60, 100, 16)] }

    /// A point inside the first of them.
    private var onTheFirst: CGPoint { point(60, 28) }

    private func drag(_ state: EditorState, from: CGPoint, to: CGPoint) {
        state.pointerDown(at: from)
        state.pointerDragged(
            to: point((from.x + to.x) / 2, (from.y + to.y) / 2), constrained: false)
        state.pointerDragged(to: to, constrained: false)
        state.pointerUp(at: to, constrained: false)
    }

    private func click(_ state: EditorState, at location: CGPoint) {
        state.pointerDown(at: location)
        state.pointerUp(at: location, constrained: false)
    }

    /// An arrow of the user's, drawn from (50, 150) to (150, 250); it is selected.
    private func drawArrow(_ state: EditorState) {
        state.selectTool(.arrow)
        drag(state, from: point(50, 150), to: point(150, 250))
    }

    // MARK: Putting them on

    @Test("the rectangles become regions that are automatic, in the style that covers the most")
    func adding() {
        let state = state()
        #expect(state.addAutoRegions(found) == 2)

        #expect(state.annotations.count == 2)
        for (region, box) in zip(state.annotations, found) {
            #expect(region.kind == .region)
            #expect(region.isAuto)
            #expect(region.box == box)
            #expect(region.style == EditorState.autoRegionStyle)
        }
        #expect(Set(state.annotations.map(\.id)).count == 2)
        #expect(state.autoRegionCount == 2)
        #expect(
            EditorState.autoRegionStyle == AnnotationStyle(effect: .pixelate, strength: .strong))
    }

    @Test("they go under everything else, and the selection and the tool stay")
    func underEverything() throws {
        let state = state(tool: .rectangle)
        drag(state, from: point(200, 100), to: point(300, 200))
        drawArrow(state)
        let arrow = try #require(state.annotations.last)
        #expect(state.selection == arrow.id)

        state.addAutoRegions(found)

        #expect(state.annotations.map(\.kind) == [.region, .region, .rectangle, .arrow])
        #expect(state.annotations.last == arrow)
        #expect(state.selection == arrow.id)
        #expect(state.tool == .arrow)
    }

    @Test("a rectangle that sticks out of the image is cut to it, and one outside is dropped")
    func inTheImage() {
        let state = state()
        let added = state.addAutoRegions([
            rect(-20, 10, 60, 20), rect(380, 280, 60, 60), rect(500, 10, 40, 20),
            rect(10, 10, 0, 10),
        ])

        #expect(added == 2)
        #expect(state.annotations.map(\.box) == [rect(0, 10, 40, 20), rect(380, 280, 20, 20)])
    }

    @Test("all of them are one step of the history")
    func oneStep() {
        let state = state()
        state.addAutoRegions(found)
        let added = state.annotations

        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
        #expect(state.canRedo)

        state.redo()
        #expect(state.annotations == added)
        #expect(!state.canRedo)
    }

    @Test("with nothing to put on there is no step either")
    func nothingToAdd() {
        let state = state()
        #expect(state.addAutoRegions([]) == 0)
        #expect(state.addAutoRegions([rect(500, 500, 10, 10)]) == 0)
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("a place that has a region does not get another, and that is not a step")
    func notTwice() {
        let state = state()
        state.addAutoRegions(found)

        #expect(state.addAutoRegions(found) == 0)
        #expect(state.annotations.count == 2)
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("nor does a place that a mosaic of the user's covers most of")
    func notWhereTheUserCovered() {
        let state = state(tool: .mosaic)
        // The brush is 28 points wide: from y = 14 to y = 42, over the first line.
        drag(state, from: point(10, 28), to: point(150, 28))

        #expect(state.addAutoRegions(found) == 1)
        #expect(state.annotations.map(\.kind) == [.region, .mosaic])
        #expect(state.annotations.first?.box == found[1])
    }

    @Test("nothing is put on in the middle of a drag, or while Copy or Save is on")
    func notWhileBusy() {
        let state = state(tool: .rectangle)
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(100, 100), constrained: false)
        #expect(state.addAutoRegions(found) == 0)
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(state.annotations.map(\.kind) == [.rectangle])

        state.beginExport()
        #expect(state.addAutoRegions(found) == 0)
        state.endExport()
        #expect(state.annotations.map(\.kind) == [.rectangle])

        #expect(state.addAutoRegions(found) == 2)
    }

    @Test("a text that is being typed ends first, and is kept")
    func endsTheTyping() {
        let state = state(tool: .text)
        click(state, at: point(50, 150))
        state.textChanged(to: "Hi")
        #expect(state.isEditingText)

        #expect(state.addAutoRegions(found) == 2)

        #expect(!state.isEditingText)
        #expect(state.annotations.map(\.kind) == [.region, .region, .text])
        #expect(state.annotations.last?.text == "Hi")
    }

    // MARK: What they are

    @Test("a click that selects a region does not make it the user's")
    func selecting() {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)

        #expect(state.selectedAnnotation?.kind == .region)
        #expect(state.selectedAnnotation?.isAuto == true)
        #expect(state.autoRegionCount == 2)
        // Not a step either: the one undo takes the regions off.
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("the attribute bar of a region has its effect and strength")
    func attributes() {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)
        #expect(state.attributes == .controls(kind: .region, style: EditorState.autoRegionStyle))
    }

    @Test("a region that is moved is the user's, and undoing the move gives it back")
    func moving() throws {
        let state = state()
        state.addAutoRegions(found)
        drag(state, from: onTheFirst, to: point(90, 28))

        let moved = try #require(state.annotations.first)
        #expect(moved.box == found[0].offsetBy(dx: 30, dy: 0))
        #expect(!moved.isAuto)
        #expect(state.autoRegionCount == 1)

        state.undo()
        #expect(state.annotations.first?.box == found[0])
        #expect(state.annotations.first?.isAuto == true)
        #expect(state.autoRegionCount == 2)
    }

    @Test("a region that is resized is the user's")
    func resizing() throws {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)
        // The handle at its bottom right corner.
        drag(state, from: point(140, 36), to: point(160, 46))

        let resized = try #require(state.annotations.first)
        #expect(resized.box == rect(20, 20, 140, 26))
        #expect(!resized.isAuto)
        #expect(state.autoRegionCount == 1)
    }

    @Test("another effect or another strength makes a region the user's")
    func lookChanged() {
        let changes: [(EditorState) -> Void] = [
            { $0.setEffect(.blur) }, { $0.setStrength(.weak) },
        ]
        for change in changes {
            let state = state()
            state.addAutoRegions(found)
            click(state, at: onTheFirst)
            change(state)

            #expect(state.selectedAnnotation?.isAuto == false)
            #expect(state.autoRegionCount == 1)
        }
    }

    @Test("what it already has, or a color or a width that is not for it, changes nothing")
    func lookNotChanged() {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)

        state.setEffect(.pixelate)
        state.setStrength(.strong)
        state.setColor(.blue)
        state.setWidth(.thick)
        state.setFilled(true)
        state.setTextSize(.pt36)

        #expect(state.autoRegionCount == 2)
        #expect(state.selectedAnnotation?.style == EditorState.autoRegionStyle)
        // None of it was a step: the one undo takes the regions off.
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("a region is deleted like any annotation, and the count follows")
    func deleting() {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)
        state.deleteSelection()
        #expect(state.autoRegionCount == 1)

        click(state, at: point(60, 68))
        state.deleteSelection()
        #expect(state.autoRegionCount == 0)

        state.undo()
        #expect(state.autoRegionCount == 1)
    }

    @Test(
        "a pasted region goes under the others, like the ones that were put on, and is the user's")
    func pasting() throws {
        let state = state()
        state.addAutoRegions(found)
        drawArrow(state)
        state.selectTool(.select)
        click(state, at: onTheFirst)
        state.copySelection()
        state.paste()

        let pasted = try #require(state.selectedAnnotation)
        #expect(state.annotations.map(\.kind) == [.region, .region, .region, .arrow])
        #expect(state.annotations.first == pasted)
        #expect(pasted.box == found[0].offsetBy(dx: 20, dy: 20))
        #expect(!pasted.isAuto)
        #expect(state.autoRegionCount == 2)
    }

    // MARK: Closing the window

    @Test("regions that nobody touched are nothing to lose; everything else is")
    func hasAnnotations() {
        let state = state()
        state.addAutoRegions(found)
        #expect(!state.hasAnnotations)

        // Selecting one changes nothing.
        click(state, at: onTheFirst)
        #expect(!state.hasAnnotations)

        // An arrow of the user's does.
        drawArrow(state)
        #expect(state.hasAnnotations)
        state.undo()
        #expect(!state.hasAnnotations)

        // So does a region the user has moved.
        state.selectTool(.select)
        drag(state, from: onTheFirst, to: point(90, 28))
        #expect(state.hasAnnotations)
    }

    // MARK: Taking them off

    @Test("clearing takes off the regions nobody touched, in one step")
    func clearing() {
        let state = state()
        state.addAutoRegions(found)
        let added = state.annotations

        state.clearAutoRegions()
        #expect(state.annotations.isEmpty)
        #expect(state.autoRegionCount == 0)
        #expect(!state.hasAnnotations)

        state.undo()
        #expect(state.annotations == added)
        #expect(state.autoRegionCount == 2)

        state.redo()
        #expect(state.annotations.isEmpty)
    }

    @Test("clearing leaves what the user made or changed")
    func clearingLeavesTheUsers() {
        let state = state()
        state.addAutoRegions(found)
        drag(state, from: onTheFirst, to: point(90, 28))
        drawArrow(state)

        state.clearAutoRegions()

        #expect(state.annotations.map(\.kind) == [.region, .arrow])
        #expect(state.annotations.first?.isAuto == false)
        #expect(state.autoRegionCount == 0)
    }

    @Test("clearing with nothing to clear is not a step")
    func clearingNothing() {
        let state = state(tool: .arrow)
        drag(state, from: point(50, 50), to: point(150, 100))

        state.clearAutoRegions()

        #expect(state.annotations.count == 1)
        state.undo()
        #expect(state.annotations.isEmpty)
        #expect(!state.canUndo)
    }

    @Test("clearing drops the selection if what is selected went, and leaves it if not")
    func clearingAndTheSelection() {
        let state = state()
        state.addAutoRegions(found)
        click(state, at: onTheFirst)
        #expect(state.selectedAnnotation?.kind == .region)
        state.clearAutoRegions()
        #expect(state.selection == nil)

        drawArrow(state)
        state.addAutoRegions(found)
        state.clearAutoRegions()
        #expect(state.selectedAnnotation?.kind == .arrow)
    }

    @Test(
        "clearing ends a text that is being typed first, and does nothing in a drag or while busy")
    func clearingAndTheState() {
        let typing = state(tool: .text)
        typing.addAutoRegions(found)
        click(typing, at: point(50, 150))
        typing.textChanged(to: "Hi")
        typing.clearAutoRegions()
        #expect(!typing.isEditingText)
        #expect(typing.annotations.map(\.kind) == [.text])

        let dragging = state(tool: .rectangle)
        dragging.addAutoRegions(found)
        dragging.pointerDown(at: point(50, 50))
        dragging.clearAutoRegions()
        #expect(dragging.autoRegionCount == 2)

        let busy = state()
        busy.addAutoRegions(found)
        busy.beginExport()
        busy.clearAutoRegions()
        #expect(busy.autoRegionCount == 2)
    }

    // MARK: Waiting for the end of what the user is doing

    @Test("what waits for the state to be idle runs at once when it is")
    func idleNow() {
        let state = state()
        var ran = 0
        state.whenIdle { ran += 1 }
        #expect(ran == 1)
    }

    @Test("in a drag it waits for the mouse to go up, and runs once")
    func waitsForADrag() {
        let state = state(tool: .rectangle)
        var ran = 0
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(100, 100), constrained: false)
        state.whenIdle { ran += 1 }
        #expect(ran == 0)

        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(ran == 1)
        click(state, at: point(300, 250))
        #expect(ran == 1)
    }

    @Test("in a drag it waits for Esc to put the drag back")
    func waitsForEscape() {
        let state = state(tool: .rectangle)
        var ran = 0
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(100, 100), constrained: false)
        state.whenIdle { ran += 1 }

        state.escape()
        #expect(ran == 1)
    }

    /// Begins a text, lets `end` end it, and says how many times what waited had run before and
    /// after.
    private func ranAroundTheEndOfTyping(endedBy end: (EditorState) -> Void) -> [Int] {
        let state = state(tool: .text)
        var ran = 0
        click(state, at: point(50, 150))
        state.textChanged(to: "Hi")
        state.whenIdle { ran += 1 }
        let before = ran
        end(state)
        return [before, ran]
    }

    @Test("while a text is typed it waits for the typing to end, however it ends")
    func waitsForTheTyping() {
        #expect(ranAroundTheEndOfTyping { $0.endTextEditing() } == [0, 1])
        #expect(ranAroundTheEndOfTyping { $0.escape() } == [0, 1])
        #expect(ranAroundTheEndOfTyping { $0.selectTool(.select) } == [0, 1])
        #expect(ranAroundTheEndOfTyping { $0.pointerDown(at: CGPoint(x: 300, y: 250)) } == [0, 1])
    }

    @Test("while Copy or Save is on it waits for that to end")
    func waitsForTheExport() {
        let state = state()
        var ran = 0
        state.beginExport()
        state.whenIdle { ran += 1 }
        #expect(ran == 0)

        state.endExport()
        #expect(ran == 1)
    }

    @Test("what waits runs in the order it came, each once")
    func inOrder() {
        let state = state(tool: .rectangle)
        var order: [Int] = []
        state.pointerDown(at: point(50, 50))
        state.whenIdle { order.append(1) }
        state.whenIdle { order.append(2) }
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(order == [1, 2])

        click(state, at: point(300, 250))
        #expect(order == [1, 2])
    }

    @Test("what is queued by what runs goes after it, and what runs does not run the rest inside")
    func notFromInside() {
        let state = state(tool: .rectangle)
        var order: [Int] = []
        // The first queues another, which goes after the second, which was queued before.
        state.pointerDown(at: point(50, 50))
        state.whenIdle {
            state.whenIdle { order.append(3) }
            order.append(1)
        }
        state.whenIdle { order.append(2) }
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(order == [1, 2, 3])

        // Putting regions on starts with ending the text, which settles again: that must not run
        // the next one before the regions are there.
        var seen: [Int] = []
        state.pointerDown(at: point(50, 50))
        state.whenIdle { state.addAutoRegions(found) }
        state.whenIdle { seen.append(state.autoRegionCount) }
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(seen == [2])
    }

    @Test("one that makes the state busy holds back the ones after it until that is over")
    func busyHoldsBack() {
        let state = state(tool: .rectangle)
        var order: [Int] = []
        state.pointerDown(at: point(50, 50))
        state.whenIdle {
            state.beginExport()
            order.append(1)
        }
        state.whenIdle { order.append(2) }
        state.pointerUp(at: point(100, 100), constrained: false)
        #expect(order == [1])

        state.endExport()
        #expect(order == [1, 2])
    }

    // MARK: A result that comes while the user is in the middle of something

    @Test("after a drag the result goes on as a step of its own, and the drag is still a step")
    func resultAfterADrag() {
        let state = state(tool: .arrow)
        drag(state, from: point(50, 150), to: point(150, 250))
        state.selectTool(.select)

        state.pointerDown(at: point(100, 200))
        state.pointerDragged(to: point(120, 200), constrained: false)
        state.whenIdle { state.addAutoRegions(found) }
        #expect(state.annotations.map(\.kind) == [.arrow])
        state.pointerUp(at: point(130, 200), constrained: false)

        #expect(state.annotations.map(\.kind) == [.region, .region, .arrow])
        #expect(state.annotations.last?.start == point(80, 150))

        // Newest first: the regions, then the move of the arrow.
        state.undo()
        #expect(state.annotations.map(\.kind) == [.arrow])
        #expect(state.annotations.first?.start == point(80, 150))
        state.undo()
        #expect(state.annotations.first?.start == point(50, 150))
    }

    @Test("when Esc puts the drag back the result goes on after the arrow is back")
    func resultAfterEscape() {
        let state = state(tool: .arrow)
        drag(state, from: point(50, 150), to: point(150, 250))
        state.selectTool(.select)

        state.pointerDown(at: point(100, 200))
        state.pointerDragged(to: point(120, 200), constrained: false)
        state.whenIdle { state.addAutoRegions(found) }
        state.escape()

        #expect(state.annotations.map(\.kind) == [.region, .region, .arrow])
        #expect(state.annotations.last?.start == point(50, 150))
    }

    @Test("a text that is edited again goes back to its place, with the regions under it")
    func resultAfterEditingAText() throws {
        let state = state(tool: .rectangle)
        drag(state, from: point(200, 100), to: point(300, 200))
        state.selectTool(.text)
        click(state, at: point(50, 150))
        state.textChanged(to: "Hi")
        state.endTextEditing()
        let box = try #require(state.annotations.last).box

        click(state, at: point(box.midX, box.midY))
        #expect(state.isEditingText)
        state.whenIdle { state.addAutoRegions(found) }
        state.textChanged(to: "Hi there")
        state.endTextEditing()

        #expect(state.annotations.map(\.kind) == [.region, .region, .rectangle, .text])
        #expect(state.annotations.last?.text == "Hi there")
    }

    @Test("Undo while a result waits undoes the typing, and the result goes on after it")
    func undoWhileTyping() {
        let state = state(tool: .text)
        click(state, at: point(50, 150))
        state.textChanged(to: "Hi")
        state.whenIdle { state.addAutoRegions(found) }

        state.undo()

        #expect(state.annotations.map(\.kind) == [.region, .region])
        state.undo()
        #expect(state.annotations.isEmpty)
    }

    @Test("Redo while a result waits redoes the step, and the result goes on after it")
    func redoWhileTyping() {
        let state = state(tool: .arrow)
        drag(state, from: point(50, 150), to: point(150, 250))
        state.undo()
        #expect(state.canRedo)
        state.selectTool(.text)
        click(state, at: point(250, 150))
        state.whenIdle { state.addAutoRegions(found) }

        state.redo()

        #expect(state.annotations.map(\.kind) == [.region, .region, .arrow])
    }
}
