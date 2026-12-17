import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// A drag of a slider of the attribute card in the state of the editor (F-005, M10.8, ADR-046):
/// the strength of a mosaic and the dim of a spotlight change with every value the mouse goes
/// through, and the whole drag is one step of the history and one write of what the editor
/// remembers, which a drag that ends where it began leaves no trace of. The values are the
/// three of the presets, which are what a drag can go through whatever its slider has.
@MainActor
@Suite("EditorStateAdjusting")
struct EditorStateAdjustingTests {
    private func makeState(memory: EditorStyleMemory? = nil) -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600),
            memory: memory)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func drag(_ state: EditorState, from start: CGPoint, to end: CGPoint) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: false)
        state.pointerUp(at: end, constrained: false)
    }

    /// A mosaic along y = 50 from x = 50 to x = 150, selected, with the medium strength.
    private func selectedMosaic(_ state: EditorState) {
        state.selectTool(.mosaic)
        drag(state, from: point(50, 50), to: point(150, 50))
        state.selectTool(.select)
        state.pointerDown(at: point(100, 50))
        state.pointerUp(at: point(100, 50), constrained: false)
    }

    /// Two spotlights with the medium dim, the second one selected.
    private func twoSpotlights(_ state: EditorState) {
        state.selectTool(.spotlight)
        drag(state, from: point(50, 40), to: point(250, 160))
        drag(state, from: point(280, 200), to: point(380, 280))
    }

    private func strength(_ state: EditorState) -> MosaicStrength? {
        state.annotations.first { $0.kind == .mosaic }?.style.strength
    }

    private func dims(_ state: EditorState) -> [SpotlightDim] {
        state.annotations.filter { $0.kind == .spotlight }.map(\.style.dim)
    }

    /// How many steps of the history there are: they are undone one by one.
    private func steps(_ state: EditorState) -> Int {
        var count = 0
        while state.canUndo {
            state.undo()
            count += 1
        }
        return count
    }

    /// A drag of the slider: the press, the strengths that the mouse goes through, the release.
    private func slide(_ state: EditorState, through strengths: [MosaicStrength]) {
        state.beginAdjusting()
        for strength in strengths { state.setStrength(strength) }
        state.endAdjusting()
    }

    // MARK: One step

    @Test("a drag through many strengths is one step of the history, which takes them all back")
    func oneStepForADrag() {
        let state = makeState()
        selectedMosaic(state)
        #expect(strength(state) == .medium)

        slide(state, through: [.weak, .strong, .weak, .strong])

        #expect(strength(state) == .strong)
        #expect(state.toolStyle(of: .mosaic).strength == .strong)
        #expect(steps(state) == 2, "the mosaic, and the whole drag")
        // The mosaic is not on the picture any more, so look at the step before it was undone.
        for _ in 0..<2 { state.redo() }
        #expect(strength(state) == .strong)
        state.undo()
        #expect(strength(state) == .medium, "one undo takes the whole drag back")
    }

    @Test("each press of a key of VoiceOver is a drag of its own, and a step of its own")
    func steppedByVoiceOver() {
        let state = makeState()
        selectedMosaic(state)

        slide(state, through: [.strong])
        slide(state, through: [.weak])
        slide(state, through: [.medium])

        #expect(strength(state) == .medium)
        state.undo()
        #expect(strength(state) == .weak)
        state.undo()
        #expect(strength(state) == .strong)
        state.undo()
        #expect(strength(state) == .medium)
    }

    @Test("a drag that ends where it began is no step, and keeps what could be redone")
    func backToWhereItBegan() {
        let state = makeState()
        selectedMosaic(state)
        slide(state, through: [.strong])
        state.undo()
        #expect(state.canRedo)
        let before = state.annotations

        slide(state, through: [.weak, .strong, .medium])

        #expect(state.annotations == before)
        #expect(state.canRedo, "the step that could be redone is still there")
        state.redo()
        #expect(strength(state) == .strong)
        #expect(steps(state) == 2, "the mosaic and its change, and no more")
    }

    @Test("a press and a release with no change in between is no step")
    func noChangeNoStep() {
        let state = makeState()
        selectedMosaic(state)
        let before = steps(state)
        for _ in 0..<before { state.redo() }

        state.beginAdjusting()
        state.endAdjusting()
        slide(state, through: [.medium])

        #expect(steps(state) == before)
    }

    @Test("with nothing selected only the tool changes, and there is no step at all")
    func theToolOnly() {
        let state = makeState()
        state.selectTool(.mosaic)

        slide(state, through: [.weak, .strong])

        #expect(state.toolStyle(of: .mosaic).strength == .strong)
        #expect(!state.canUndo)
        #expect(state.annotations.isEmpty)
    }

    @Test("a drag of the dim changes every spotlight and the tool, in one step")
    func dimOfAllInOneStep() {
        let state = makeState()
        twoSpotlights(state)
        #expect(dims(state) == [.medium, .medium])

        state.beginAdjusting()
        for dim in [SpotlightDim.strong, .weak, .strong, .weak] { state.setDim(dim) }
        state.endAdjusting()

        #expect(dims(state) == [.weak, .weak])
        #expect(state.toolStyle(of: .spotlight).dim == .weak)
        state.undo()
        #expect(dims(state) == [.medium, .medium], "one undo takes the dim of all of them back")
        #expect(state.toolStyle(of: .spotlight).dim == .medium)
        state.redo()
        #expect(dims(state) == [.weak, .weak])
    }

    @Test("a dim dragged with no spotlight on the picture is the tool's, and no step")
    func dimWithNoSpotlight() {
        let state = makeState()
        state.selectTool(.spotlight)

        state.beginAdjusting()
        state.setDim(.strong)
        state.setDim(.weak)
        state.endAdjusting()

        #expect(state.toolStyle(of: .spotlight).dim == .weak)
        #expect(!state.canUndo)
    }

    // MARK: What is remembered

    @Test("nothing is written while the mouse is down, and the release writes what it ended on")
    func memoryIsWrittenAtTheRelease() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = makeState(memory: EditorStyleMemory(defaults: temporary.defaults))
        let key = EditorStyleMemory.key(for: .mosaic)
        state.selectTool(.mosaic)

        state.beginAdjusting()
        state.setStrength(.weak)
        state.setStrength(.medium)
        #expect(temporary.defaults.dictionary(forKey: key) == nil, "nothing yet")
        state.setStrength(.strong)
        #expect(temporary.defaults.dictionary(forKey: key) == nil, "nothing yet")
        state.endAdjusting()

        #expect(temporary.defaults.dictionary(forKey: key) != nil)
        #expect(
            EditorStyleMemory(defaults: temporary.defaults).style(for: .mosaic).strength == .strong)
        // And the next window draws with it.
        let next = makeState(memory: EditorStyleMemory(defaults: temporary.defaults))
        #expect(next.toolStyle(of: .mosaic).strength == .strong)
    }

    @Test("a drag that ends where it began writes nothing: the tool is as it was")
    func memoryUntouchedByANetNothing() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = makeState(memory: EditorStyleMemory(defaults: temporary.defaults))
        state.selectTool(.mosaic)

        slide(state, through: [.weak, .strong, .medium])

        #expect(temporary.defaults.dictionary(forKey: EditorStyleMemory.key(for: .mosaic)) == nil)
    }

    @Test("the dim of a drag is written once as well, for the spotlight")
    func memoryOfTheDim() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = makeState(memory: EditorStyleMemory(defaults: temporary.defaults))
        let key = EditorStyleMemory.key(for: .spotlight)
        state.selectTool(.spotlight)

        state.beginAdjusting()
        state.setDim(.strong)
        state.setDim(.weak)
        #expect(temporary.defaults.dictionary(forKey: key) == nil)
        state.endAdjusting()

        #expect(EditorStyleMemory(defaults: temporary.defaults).style(for: .spotlight).dim == .weak)
    }

    // MARK: While it is on

    @Test("undo and redo wait for the release: the step of the drag is not undone under it")
    func undoWaits() {
        let state = makeState()
        selectedMosaic(state)

        state.beginAdjusting()
        state.setStrength(.strong)
        state.undo()
        #expect(strength(state) == .strong)
        state.redo()
        #expect(strength(state) == .strong)
        state.setStrength(.weak)
        state.endAdjusting()

        #expect(strength(state) == .weak)
        state.undo()
        #expect(strength(state) == .medium)
    }

    @Test("redo waits for the release too: what was undone is not redone under the drag")
    func redoWaits() {
        let state = makeState()
        selectedMosaic(state)
        state.setStrength(.strong)
        state.undo()
        #expect(strength(state) == .medium)
        #expect(state.canRedo)

        state.beginAdjusting()
        state.redo()
        #expect(strength(state) == .medium, "redo is not made while the drag is on")
        state.endAdjusting()

        // The drag changed nothing, so what could be redone still can be.
        #expect(state.canRedo)
        state.redo()
        #expect(strength(state) == .strong)
    }

    @Test("what else changes the picture waits for the release: delete, paste, nudge, tool, press")
    func othersWait() {
        let state = makeState()
        selectedMosaic(state)
        state.copySelection()
        let before = state.annotations
        let selected = state.selectedAnnotation?.id
        #expect(selected != nil)

        state.beginAdjusting()
        state.setStrength(.strong)
        let during = state.annotations

        state.deleteSelection()
        state.paste()
        #expect(!state.canNudge, "an arrow key is left to whoever else wants it")
        #expect(!state.nudge(by: CGSize(width: 1, height: 0)))
        state.selectTool(.arrow)
        state.pressTool(.arrow)
        state.pressTool(.select)
        state.pointerDown(at: point(300, 250))
        state.pointerUp(at: point(300, 250), constrained: false)

        #expect(state.annotations == during, "nothing was deleted, pasted or moved")
        #expect(state.tool == .select)
        #expect(!state.isAttributeLayerFolded, "the card that the block is on is not put away")
        #expect(state.selectedAnnotation?.id == selected)
        state.endAdjusting()
        #expect(before.count == 1 && state.annotations.count == 1)

        // After the release each of them works again, and the drag was one step of its own.
        #expect(state.canNudge)
        #expect(state.nudge(by: CGSize(width: 1, height: 0)))
        state.paste()
        #expect(state.annotations.count == 2)
        state.deleteSelection()
        #expect(state.annotations.count == 1)
        state.selectTool(.arrow)
        #expect(state.tool == .arrow)
    }

    @Test("a second press while one is on, and a release that nothing began, do nothing")
    func idempotent() {
        let state = makeState()
        selectedMosaic(state)

        state.endAdjusting()
        #expect(!state.isAdjusting)
        state.beginAdjusting()
        state.setStrength(.weak)
        state.beginAdjusting()
        state.setStrength(.strong)
        #expect(state.isAdjusting)
        state.endAdjusting()
        #expect(!state.isAdjusting)
        state.endAdjusting()

        #expect(strength(state) == .strong)
        state.undo()
        #expect(strength(state) == .medium, "the second press did not make another step")
    }

    @Test("a result of detection that comes in during the drag waits for the release")
    func detectionWaits() {
        let state = makeState()
        selectedMosaic(state)
        var ran = false

        state.beginAdjusting()
        state.whenIdle { ran = true }
        state.setStrength(.weak)
        #expect(!ran)
        state.endAdjusting()

        #expect(ran)
    }

    @Test("Copy or Save ends the drag, and the changes that still come in are not made")
    func exportEndsTheDrag() {
        let state = makeState()
        selectedMosaic(state)

        state.beginAdjusting()
        state.setStrength(.weak)
        state.beginExport()
        #expect(!state.isAdjusting)
        state.setStrength(.strong)
        #expect(strength(state) == .weak)
        state.endExport()

        state.undo()
        #expect(strength(state) == .medium, "what was dragged before the export is one step")
    }

    @Test("while Copy or Save is on a drag does not begin")
    func busyDoesNotBegin() {
        let state = makeState()
        selectedMosaic(state)
        state.beginExport()

        state.beginAdjusting()

        #expect(!state.isAdjusting)
        state.setStrength(.strong)
        #expect(strength(state) == .medium)
    }

    @Test("a drag of the canvas in progress does not let a slider begin")
    func canvasDragFirst() {
        let state = makeState()
        state.selectTool(.rectangle)
        state.pointerDown(at: point(10, 10))
        state.pointerDragged(to: point(60, 60), constrained: false)

        state.beginAdjusting()

        #expect(!state.isAdjusting)
        state.pointerUp(at: point(60, 60), constrained: false)
    }
}
