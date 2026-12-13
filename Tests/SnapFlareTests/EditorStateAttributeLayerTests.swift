import CoreGraphics
import Testing

@testable import SnapFlare

/// When the layer of the attributes is out (M10.4): the state says whether there is anything to
/// show, and whether the user put it away by clicking the tool that is on.
@MainActor
@Suite("EditorStateAttributeLayer")
struct EditorStateAttributeLayerTests {
    /// A 400 × 300 image in a viewport where it fits at 100%.
    private func state(tool: EditorTool = .arrow) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        state.selectTool(tool)
        return state
    }

    /// The tools that have something to set: not the select tool, which has nothing to set until
    /// something is selected, and not the crop, which has nothing to set at all.
    private nonisolated static let toolsWithALayer = EditorTool.allCases.filter {
        $0 != .select && $0 != .crop
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func click(_ state: EditorState, at location: CGPoint) {
        state.pointerDown(at: location)
        state.pointerUp(at: location, constrained: false)
    }

    /// An arrow on the picture, and the select tool with it selected.
    private func stateWithSelectedArrow() -> EditorState {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(100, 75), constrained: false)
        state.pointerDragged(to: point(150, 100), constrained: false)
        state.pointerUp(at: point(150, 100), constrained: false)
        state.selectTool(.select)
        click(state, at: point(100, 75))
        return state
    }

    // MARK: Whether there is a layer

    @Test(
        "every tool that has something to set has its layer out from the start",
        arguments: toolsWithALayer)
    func layerIsOut(tool: EditorTool) {
        let state = state(tool: tool)
        #expect(state.isAttributeLayerShown)
        #expect(!state.isAttributeLayerFolded)
    }

    @Test("the select tool with nothing selected has no layer, and a click on it changes nothing")
    func selectWithNothingSelected() {
        let state = state(tool: .select)
        #expect(state.attributes == .nothing)
        #expect(!state.isAttributeLayerShown)

        state.pressTool(.select)
        #expect(!state.isAttributeLayerFolded)
        #expect(!state.isAttributeLayerShown)
        #expect(state.tool == .select)
    }

    @Test("a selected annotation has its layer under the select tool")
    func selectedAnnotation() {
        let state = stateWithSelectedArrow()
        #expect(state.selectedAnnotation?.kind == .arrow)
        #expect(state.tool == .select)
        #expect(state.isAttributeLayerShown)

        // Nothing selected again: nothing to show.
        click(state, at: point(350, 250))
        #expect(state.selection == nil)
        #expect(!state.isAttributeLayerShown)
    }

    // MARK: Putting it away

    @Test(
        "a click on the tool that is on puts the layer away, and a second click brings it back",
        arguments: toolsWithALayer)
    func clickingTheToolToggles(tool: EditorTool) {
        let state = state(tool: tool)

        state.pressTool(tool)
        #expect(state.isAttributeLayerFolded)
        #expect(!state.isAttributeLayerShown)
        #expect(state.tool == tool)

        state.pressTool(tool)
        #expect(!state.isAttributeLayerFolded)
        #expect(state.isAttributeLayerShown)
    }

    @Test("a click on another tool makes it the tool and puts nothing away")
    func pressingAnotherTool() {
        let state = state()
        state.pressTool(.rectangle)
        #expect(state.tool == .rectangle)
        #expect(!state.isAttributeLayerFolded)
        #expect(state.isAttributeLayerShown)
    }

    @Test("the layer that was put away does not outlive the tool: the next tool has its own out")
    func foldDoesNotOutliveTheTool() {
        let state = state()
        state.pressTool(.arrow)
        #expect(state.isAttributeLayerFolded)

        state.pressTool(.rectangle)
        #expect(!state.isAttributeLayerFolded)
        #expect(state.isAttributeLayerShown)

        // And coming back to the first one finds it out as well.
        state.pressTool(.arrow)
        #expect(state.tool == .arrow)
        #expect(state.isAttributeLayerShown)
    }

    @Test("a tool chosen some other way than by its button brings its layer out as well")
    func selectingAToolBringsTheLayerOut() {
        let state = state()
        state.pressTool(.arrow)
        #expect(state.isAttributeLayerFolded)
        state.selectTool(.pen)
        #expect(!state.isAttributeLayerFolded)
        #expect(state.isAttributeLayerShown)
    }

    @Test("the select tool puts the layer of a selected annotation away, and keeps it away")
    func selectToolFold() {
        let state = stateWithSelectedArrow()

        state.pressTool(.select)
        #expect(state.isAttributeLayerFolded)
        #expect(!state.isAttributeLayerShown)

        // Whatever is selected next, the layer stays where the user put it, until the tool changes.
        click(state, at: point(350, 250))
        click(state, at: point(100, 75))
        #expect(state.selection != nil)
        #expect(!state.isAttributeLayerShown)

        state.pressTool(.select)
        #expect(state.isAttributeLayerShown)
    }

    @Test("the crop has no layer, not a card of words either, and a click on it changes nothing")
    func cropHasNoLayer() {
        let state = state(tool: .crop)
        #expect(state.attributes == .nothing)
        #expect(!state.isAttributeLayerShown)

        state.pressTool(.crop)
        #expect(state.tool == .crop)
        #expect(!state.isAttributeLayerFolded)
        #expect(!state.isAttributeLayerShown)
    }

    @Test("the crop, done or given up, brings the tool from before it back with its layer out")
    func cropRoundTrip() {
        for end in [EditorState.applyCrop, EditorState.cancelCrop] {
            let state = state(tool: .rectangle)
            // The layer of the rectangle is put away, and the crop is a tool of its own: the
            // rectangle comes back with its layer out, as every tool does.
            state.pressTool(.rectangle)
            #expect(state.isAttributeLayerFolded)
            state.selectTool(.crop)
            #expect(!state.isAttributeLayerShown)

            end(state)()
            #expect(state.tool == .rectangle)
            #expect(state.isAttributeLayerShown)
        }
    }

    // MARK: When a click is only a click

    @Test("a click on the tool that ends the typing of a text does that and no more")
    func clickEndingTheTyping() {
        let state = state(tool: .text)
        state.pointerDown(at: point(50, 50))
        #expect(state.isEditingText)

        state.pressTool(.text)
        #expect(!state.isEditingText)
        #expect(!state.isAttributeLayerFolded)

        // The next click is the one that puts the layer away.
        state.pressTool(.text)
        #expect(state.isAttributeLayerFolded)
    }

    @Test("a click on another tool while a text is typed ends it, and goes to the tool")
    func clickOnAnotherToolEndsTheTyping() {
        let state = state(tool: .text)
        state.pointerDown(at: point(50, 50))
        state.pressTool(.arrow)
        #expect(!state.isEditingText)
        #expect(state.tool == .arrow)
        #expect(!state.isAttributeLayerFolded)
    }

    @Test("while a copy or a save is going on a click on a tool does nothing")
    func busy() {
        let state = state()
        state.beginExport()
        state.pressTool(.arrow)
        state.pressTool(.rectangle)
        #expect(state.tool == .arrow)
        #expect(!state.isAttributeLayerFolded)

        state.endExport()
        state.pressTool(.arrow)
        #expect(state.isAttributeLayerFolded)
    }

    @Test("while a drag is going on a click on a tool does nothing")
    func dragging() {
        let state = state()
        state.pointerDown(at: point(50, 50))
        state.pointerDragged(to: point(120, 90), constrained: false)
        state.pressTool(.arrow)
        state.pressTool(.rectangle)
        #expect(state.tool == .arrow)
        #expect(!state.isAttributeLayerFolded)
        state.pointerUp(at: point(120, 90), constrained: false)
    }

    // MARK: Telling the views

    @Test("putting the layer away is a change that the views are told of")
    func foldIsPublished() {
        let state = state()
        var told = 0
        let subscription = state.objectWillChange.sink { told += 1 }
        defer { subscription.cancel() }

        state.pressTool(.arrow)
        #expect(told >= 1)
    }
}
