import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

/// Which cursor the canvas shows where the mouse is. Setting it on the screen is for L4.
@MainActor
@Suite("EditorCursor")
struct EditorCursorTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func state(tool: EditorTool) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        return state
    }

    /// A rectangle from (100, 100) to (300, 200), just drawn: it is selected and the tool is
    /// still the rectangle.
    private func stateWithDrawnRectangle() -> EditorState {
        let state = state(tool: .rectangle)
        state.pointerDown(at: point(100, 100))
        state.pointerDragged(to: point(300, 200), constrained: false)
        state.pointerUp(at: point(300, 200), constrained: false)
        return state
    }

    /// The same rectangle, selected with the select tool.
    private func stateWithSelectedRectangle(zoom: CGFloat? = nil) -> EditorState {
        let state = stateWithDrawnRectangle()
        state.selectTool(.select)
        // On the edge of the outline: a click selects what is there.
        state.pointerDown(at: point(200, 100))
        state.pointerUp(at: point(200, 100), constrained: false)
        if let zoom { state.userZoomed(to: zoom) }
        return state
    }

    @Test(
        "with no handle in reach the cursor is the arrow for the select tool, the cross for a shape, the ring for a stroke, the I-beam for text"
    )
    func tools() {
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .select)) == .arrow)
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .arrow)) == .crosshair)
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .rectangle)) == .crosshair)
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .ellipse)) == .crosshair)
        // The pen is 4 points wide, less than the ring is narrow: 8 points. The brush of a mosaic
        // is 28 points wide.
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .pen)) == .brush(diameter: 8))
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .mosaic)) == .brush(diameter: 28))
        // The text tool has the cursor of text.
        #expect(EditorCursor.at(point(50, 50), in: state(tool: .text)) == .iBeam)
    }

    @Test("over the text that is being typed the cursor is the one of text, whatever the tool is")
    func overTheTextBeingTyped() {
        let state = state(tool: .text)
        state.pointerDown(at: point(100, 100))
        state.textChanged(to: "Hello")
        state.endTextEditing()
        state.selectTool(.select)
        // A text that is done is a thing on the canvas, and the select tool has its arrow there.
        #expect(EditorCursor.at(point(110, 110), in: state) == .arrow)

        // Typing it again with the select tool: the box is text and the rest is the canvas.
        state.pointerDown(at: point(110, 110), clickCount: 2)
        #expect(state.isEditingText)
        #expect(EditorCursor.at(point(110, 110), in: state) == .iBeam)
        #expect(EditorCursor.at(point(700, 400), in: state) == .arrow)
    }

    @Test("the ring follows the width chosen for the tool, each tool has its own")
    func brushFollowsTheWidth() {
        let state = state(tool: .mosaic)
        state.setWidth(.thick)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 48))
        state.setWidth(.thin)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 16))

        // The pen has its own width: thick is 8 points, and 8 is the least ring there is.
        state.selectTool(.pen)
        state.setWidth(.thick)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 8))
        state.userZoomed(to: 2)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 16))
        // And the mosaic still has the thin brush it was left with.
        state.selectTool(.mosaic)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 32))
    }

    @Test("the ring is as wide as the line is on the screen, so it follows the zoom, up to 120")
    func brushFollowsTheZoom() {
        let state = state(tool: .mosaic)
        state.userZoomed(to: 0.5)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 14))
        state.userZoomed(to: 2)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 56))
        state.userZoomed(to: 8)
        #expect(EditorCursor.at(point(50, 50), in: state) == .brush(diameter: 120))
    }

    @Test("the ring is the same wherever the mouse is: it is the cursor of the tool")
    func brushIsTheSameEverywhere() {
        let state = state(tool: .mosaic)
        #expect(
            EditorCursor.at(point(50, 50), in: state) == EditorCursor.at(point(700, 400), in: state)
        )
        // Even where the image ends: the cursor over the border is the same, a stroke is clamped.
        #expect(
            EditorCursor.at(point(-10, -10), in: state)
                == EditorCursor.at(point(900, 600), in: state))
    }

    @Test("each cursor is the system cursor it is named after")
    func systemCursors() {
        // Compared first and reported as a flag: describing an `NSCursor` in a failure message
        // takes the test process down in a process with no window server.
        let arrow = EditorCursor.arrow.cursor === NSCursor.arrow
        let crosshair = EditorCursor.crosshair.cursor === NSCursor.crosshair
        let horizontal = EditorCursor.resizeHorizontal.cursor === NSCursor.resizeLeftRight
        let vertical = EditorCursor.resizeVertical.cursor === NSCursor.resizeUpDown
        let hand = EditorCursor.openHand.cursor === NSCursor.openHand
        // The I-beam is left out: with no window server it is the very object the arrow is, so
        // comparing it could not fail. What it looks like over the text tool is for the L4 steps.
        #expect(arrow)
        #expect(crosshair)
        #expect(horizontal)
        #expect(vertical)
        #expect(hand)
    }

    @Test("on the handles of the selected annotation the cursor says which way they pull")
    func handles() {
        let state = stateWithSelectedRectangle()
        #expect(state.selection != nil)
        #expect(state.tool == .select)

        #expect(EditorCursor.at(point(200, 100), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(200, 200), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(100, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(300, 150), in: state) == .resizeHorizontal)
        // The corners pull along a diagonal: one runs from the top left to the bottom right, the
        // other from the top right to the bottom left.
        #expect(EditorCursor.at(point(100, 100), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(300, 200), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(300, 100), in: state) == .resizeTopRightBottomLeft)
        #expect(EditorCursor.at(point(100, 200), in: state) == .resizeTopRightBottomLeft)
        // Not on a handle: the middle, and a stretch of the edge between two handles.
        #expect(EditorCursor.at(point(200, 150), in: state) == .arrow)
        #expect(EditorCursor.at(point(150, 100), in: state) == .arrow)
    }

    @Test("every shape with eight handles has the same cursors on them")
    func everyBox() {
        for tool in [EditorTool.rectangle, .ellipse, .spotlight] {
            let state = state(tool: tool)
            state.pointerDown(at: point(100, 100))
            state.pointerDragged(to: point(300, 200), constrained: false)
            state.pointerUp(at: point(300, 200), constrained: false)
            #expect(state.selection != nil, "\(tool)")

            #expect(
                EditorCursor.at(point(100, 100), in: state) == .resizeTopLeftBottomRight, "\(tool)")
            #expect(
                EditorCursor.at(point(300, 200), in: state) == .resizeTopLeftBottomRight, "\(tool)")
            #expect(
                EditorCursor.at(point(300, 100), in: state) == .resizeTopRightBottomLeft, "\(tool)")
            #expect(
                EditorCursor.at(point(100, 200), in: state) == .resizeTopRightBottomLeft, "\(tool)")
            #expect(EditorCursor.at(point(200, 100), in: state) == .resizeVertical, "\(tool)")
            #expect(EditorCursor.at(point(300, 150), in: state) == .resizeHorizontal, "\(tool)")
        }
    }

    @Test(
        "a diagonal is the cursor of the corner of a window that macOS 15 has, and a cross before")
    func diagonals() {
        // The cursors are not compared, as the others are in `systemCursors`: this is about which
        // corner each one asks the system for. Each is made, which a system cursor can do in a
        // process with no window server, and which is all that can be told of it here.
        if #available(macOS 15, *) {
            #expect(EditorCursor.resizeTopLeftBottomRight.framePosition == .topLeft)
            #expect(EditorCursor.resizeTopRightBottomLeft.framePosition == .topRight)
            let others: [EditorCursor] = [
                .arrow, .crosshair, .iBeam, .openHand, .resizeHorizontal, .resizeVertical,
                .brush(diameter: 8),
            ]
            for other in others {
                #expect(other.framePosition == nil)
            }
        }
        _ = EditorCursor.resizeTopLeftBottomRight.cursor
        _ = EditorCursor.resizeTopRightBottomLeft.cursor
    }

    @Test("the handles of what is selected come before the tool, and go with the selection")
    func handlesBeforeTheTool() {
        let state = stateWithDrawnRectangle()
        #expect(state.tool == .rectangle)
        #expect(state.selection != nil)
        #expect(EditorCursor.at(point(200, 100), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(200, 150), in: state) == .crosshair)

        // Another tool lets go of the selection, and with it the handles.
        state.selectTool(.ellipse)
        #expect(EditorCursor.at(point(200, 100), in: state) == .crosshair)
    }

    @Test("a handle is 7 points of the screen wide, which is more image when zoomed out")
    func reachFollowsTheZoom() {
        // The handle in the middle of the left edge is at (100, 150).
        let zoomedOut = stateWithSelectedRectangle(zoom: 0.5)
        // 7 points of the screen are 14 points of the image at 50%.
        #expect(EditorCursor.at(point(100, 164), in: zoomedOut) == .resizeHorizontal)
        #expect(EditorCursor.at(point(100, 166), in: zoomedOut) == .arrow)

        // and 3.5 at 200%.
        let zoomedIn = stateWithSelectedRectangle(zoom: 2)
        #expect(EditorCursor.at(point(100, 153), in: zoomedIn) == .resizeHorizontal)
        #expect(EditorCursor.at(point(100, 154), in: zoomedIn) == .arrow)
    }

    // MARK: The crop

    /// The crop tool with the selection from (100, 100) to (300, 200) made.
    private func stateWithCropSelection(zoom: CGFloat? = nil) -> EditorState {
        let state = state(tool: .crop)
        state.pointerDown(at: point(100, 100))
        state.pointerDragged(to: point(300, 200), constrained: false)
        state.pointerUp(at: point(300, 200), constrained: false)
        if let zoom { state.userZoomed(to: zoom) }
        return state
    }

    @Test("with the crop tool the cursor is the cross, and an open hand inside the selection")
    func cropCursors() {
        let state = state(tool: .crop)
        #expect(EditorCursor.at(point(50, 50), in: state) == .crosshair)
        #expect(EditorCursor.at(point(200, 150), in: state) == .crosshair)

        let chosen = stateWithCropSelection()
        #expect(chosen.cropSelection == CGRect(x: 100, y: 100, width: 200, height: 100))
        #expect(EditorCursor.at(point(200, 150), in: chosen) == .openHand)
        #expect(EditorCursor.at(point(120, 180), in: chosen) == .openHand)
        #expect(EditorCursor.at(point(50, 50), in: chosen) == .crosshair)
        #expect(EditorCursor.at(point(500, 400), in: chosen) == .crosshair)
    }

    @Test("on the handles of the selection the cursor says which way they pull, as for a shape")
    func cropHandles() {
        let state = stateWithCropSelection()
        // The corners.
        #expect(EditorCursor.at(point(100, 100), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(300, 200), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(300, 100), in: state) == .resizeTopRightBottomLeft)
        #expect(EditorCursor.at(point(100, 200), in: state) == .resizeTopRightBottomLeft)
        // The middles of the sides.
        #expect(EditorCursor.at(point(200, 100), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(200, 200), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(100, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(300, 150), in: state) == .resizeHorizontal)
        // A handle reaches out of the selection too.
        #expect(EditorCursor.at(point(306, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(308, 150), in: state) == .crosshair)
    }

    @Test("a handle of the crop is 7 points of the screen wide, as every handle is")
    func cropReachFollowsTheZoom() {
        // The handle in the middle of the right side is at (300, 150).
        let zoomedOut = stateWithCropSelection(zoom: 0.5)
        #expect(EditorCursor.at(point(300, 164), in: zoomedOut) == .resizeHorizontal)
        #expect(EditorCursor.at(point(314, 150), in: zoomedOut) == .resizeHorizontal)
        #expect(EditorCursor.at(point(316, 150), in: zoomedOut) == .crosshair)
        let zoomedIn = stateWithCropSelection(zoom: 2)
        #expect(EditorCursor.at(point(303, 150), in: zoomedIn) == .resizeHorizontal)
        #expect(EditorCursor.at(point(304, 150), in: zoomedIn) == .crosshair)
    }

    @Test("another tool has no selection of the crop, so no hand and no handles of it")
    func cropGoesWithTheTool() {
        let state = stateWithCropSelection()
        state.selectTool(.arrow)
        #expect(EditorCursor.at(point(200, 150), in: state) == .crosshair)
        #expect(EditorCursor.at(point(300, 150), in: state) == .crosshair)
        state.selectTool(.select)
        #expect(EditorCursor.at(point(200, 150), in: state) == .arrow)
    }

    @Test("an arrow has its two ends")
    func arrowEnds() {
        let state = state(tool: .arrow)
        state.pointerDown(at: point(100, 100))
        state.pointerDragged(to: point(300, 200), constrained: false)
        state.pointerUp(at: point(300, 200), constrained: false)

        // Nothing is selected once another tool is chosen, so there is no handle...
        state.selectTool(.select)
        #expect(EditorCursor.at(point(300, 200), in: state) == .arrow)

        // ...until a click on the line selects the arrow again.
        state.pointerDown(at: point(200, 150))
        state.pointerUp(at: point(200, 150), constrained: false)
        #expect(state.selection != nil)
        #expect(EditorCursor.at(point(300, 200), in: state) == .crosshair)
        #expect(EditorCursor.at(point(103, 99), in: state) == .crosshair)
        #expect(EditorCursor.at(point(200, 150), in: state) == .arrow)
    }
}
