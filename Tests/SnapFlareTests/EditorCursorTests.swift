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
        // A text that is done is a thing on the canvas, and the select tool has the four arrows
        // there, as over any annotation: a press takes hold of it.
        #expect(EditorCursor.at(point(110, 110), in: state) == .move)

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

        // The frame is 6 points out from the line of the rectangle: 2 for the line, which is 4
        // points wide, and 4 of gap. The corners of it have the handles, and the edges are the
        // strips between the frame and the line.
        #expect(EditorCursor.at(point(200, 94), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(200, 206), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(94, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(306, 150), in: state) == .resizeHorizontal)
        // The corners pull along a diagonal: one runs from the top left to the bottom right, the
        // other from the top right to the bottom left.
        #expect(EditorCursor.at(point(94, 94), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(306, 206), in: state) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(306, 94), in: state) == .resizeTopRightBottomLeft)
        #expect(EditorCursor.at(point(94, 206), in: state) == .resizeTopRightBottomLeft)
        // Not on a handle: the middle, which is the image, and the line of the rectangle itself,
        // where a press takes hold of the rectangle and carries it.
        #expect(EditorCursor.at(point(200, 150), in: state) == .arrow)
        #expect(EditorCursor.at(point(150, 100), in: state) == .move)
    }

    @Test("every shape with a box has the same cursors on its handles and its edges")
    func everyBox() {
        // How far the frame is from the box: a rectangle and an ellipse have a line 4 points wide,
        // so 2 points of it are outside the box, and then the gap of 4; a spotlight has no line,
        // and the gap is 2.
        for (tool, out) in [(EditorTool.rectangle, 6), (.ellipse, 6), (.spotlight, 2)]
            as [(
                EditorTool, CGFloat
            )]
        {
            let state = state(tool: tool)
            state.pointerDown(at: point(100, 100))
            state.pointerDragged(to: point(300, 200), constrained: false)
            state.pointerUp(at: point(300, 200), constrained: false)
            #expect(state.selection != nil, "\(tool)")

            let (left, top, right, bottom) = (100 - out, 100 - out, 300 + out, 200 + out)
            #expect(
                EditorCursor.at(point(left, top), in: state) == .resizeTopLeftBottomRight,
                "\(tool)")
            #expect(
                EditorCursor.at(point(right, bottom), in: state) == .resizeTopLeftBottomRight,
                "\(tool)")
            #expect(
                EditorCursor.at(point(right, top), in: state) == .resizeTopRightBottomLeft,
                "\(tool)")
            #expect(
                EditorCursor.at(point(left, bottom), in: state) == .resizeTopRightBottomLeft,
                "\(tool)")
            #expect(EditorCursor.at(point(200, top), in: state) == .resizeVertical, "\(tool)")
            #expect(EditorCursor.at(point(right, 150), in: state) == .resizeHorizontal, "\(tool)")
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
                .arrow, .crosshair, .iBeam, .openHand, .closedHand, .move, .resizeHorizontal,
                .resizeVertical, .brush(diameter: 8), .band(height: 20),
            ]
            for other in others {
                #expect(other.framePosition == nil)
            }
        }
        _ = EditorCursor.resizeTopLeftBottomRight.cursor
        _ = EditorCursor.resizeTopRightBottomLeft.cursor
    }

    @Test(
        "with the highlighter the cursor is the footprint of the band, as tall as the band is on the screen"
    )
    func bandFootprint() {
        let state = state(tool: .highlight)
        #expect(EditorCursor.at(point(50, 50), in: state) == .band(height: 20))
        state.setHighlightWidth(HighlightWidth(points: 64))
        #expect(EditorCursor.at(point(50, 50), in: state) == .band(height: 64))
        // More than a cursor can be: the same cap as the ring has.
        state.userZoomed(to: 2)
        #expect(EditorCursor.at(point(50, 50), in: state) == .band(height: 120))
        _ = EditorCursor.band(height: 20).cursor
    }

    @Test("the handles of what is selected come before the tool, and go with the selection")
    func handlesBeforeTheTool() {
        let state = stateWithDrawnRectangle()
        #expect(state.tool == .rectangle)
        #expect(state.selection != nil)
        #expect(EditorCursor.at(point(200, 94), in: state) == .resizeVertical)
        #expect(EditorCursor.at(point(200, 150), in: state) == .crosshair)

        // Another tool lets go of the selection, and with it the handles.
        state.selectTool(.ellipse)
        #expect(EditorCursor.at(point(200, 94), in: state) == .crosshair)
    }

    @Test("a handle takes hold 8 points of the screen away, which is more image when zoomed out")
    func reachFollowsTheZoom() {
        // At 50% a point of the screen is 2 of the image: the frame is 8 points out from the line
        // of the rectangle, 2 for the line and 4 of gap, so its top left corner is at (90, 90).
        let zoomedOut = stateWithSelectedRectangle(zoom: 0.5)
        // 8 points of the screen are 16 points of the image: above the corner, where no edge is.
        #expect(EditorCursor.at(point(90, 74.1), in: zoomedOut) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(90, 73.9), in: zoomedOut) == .arrow)

        // And 4 at 200%, where the corner is at (96, 96).
        let zoomedIn = stateWithSelectedRectangle(zoom: 2)
        #expect(EditorCursor.at(point(96, 92.1), in: zoomedIn) == .resizeTopLeftBottomRight)
        #expect(EditorCursor.at(point(96, 91.9), in: zoomedIn) == .arrow)
    }

    // MARK: Over an annotation that is not selected (M10.7)

    /// Draws with `tool` through `points`, as the mouse does, and lets go of the selection that
    /// a shape gets, so that what is under the mouse is an annotation like any other.
    private func stateWithAnnotation(_ tool: EditorTool, through points: [CGPoint])
        -> EditorState
    {
        let state = state(tool: tool)
        state.pointerDown(at: points[0])
        for next in points.dropFirst() {
            state.pointerDragged(to: next, constrained: false)
        }
        state.pointerUp(at: points[points.count - 1], constrained: false)
        state.escape()
        #expect(state.selection == nil)
        return state
    }

    @Test(
        "the select tool over any kind of annotation has the four arrows, and over nothing the arrow"
    )
    func moveOverAnnotations() {
        // For each: how it is drawn, a point on it, and a point that is not.
        struct Case {
            let tool: EditorTool
            let through: [CGPoint]
            let on: CGPoint
            let off: CGPoint
        }
        let cases = [
            // A line is hit along it, and so is an arrow.
            Case(
                tool: .arrow, through: [point(100, 100), point(300, 100)], on: point(200, 100),
                off: point(200, 150)),
            Case(
                tool: .line, through: [point(100, 100), point(300, 200)], on: point(200, 150),
                off: point(200, 100)),
            // A shape that is not solid is hit by its line, and not by its middle.
            Case(
                tool: .rectangle, through: [point(100, 100), point(300, 200)], on: point(200, 100),
                off: point(200, 150)),
            Case(
                tool: .ellipse, through: [point(100, 100), point(300, 200)], on: point(200, 100),
                off: point(200, 150)),
            // A spotlight is hit by its edge.
            Case(
                tool: .spotlight, through: [point(100, 100), point(300, 200)], on: point(200, 100),
                off: point(200, 150)),
            // A stroke is hit along its path.
            Case(
                tool: .pen, through: [point(100, 100), point(200, 100), point(300, 100)],
                on: point(250, 100), off: point(250, 150)),
            Case(
                tool: .mosaic, through: [point(100, 100), point(200, 100), point(300, 100)],
                on: point(250, 100), off: point(250, 150)),
        ]
        for each in cases {
            let state = stateWithAnnotation(each.tool, through: each.through)
            #expect(!state.annotations.isEmpty, "\(each.tool)")
            state.selectTool(.select)
            #expect(EditorCursor.at(each.on, in: state) == .move, "\(each.tool) on it")
            #expect(EditorCursor.at(each.off, in: state) == .arrow, "\(each.tool) off it")

            // With a tool that draws, a press draws and does not take hold: no hint of it.
            state.selectTool(each.tool)
            #expect(EditorCursor.at(each.on, in: state) != .move, "\(each.tool) with its tool")
        }
    }

    @Test("a solid shape is hit by its middle, and a text by its box")
    func moveOverSolidAndText() {
        let solid = state(tool: .rectangle)
        solid.setFilled(true)
        solid.pointerDown(at: point(100, 100))
        solid.pointerDragged(to: point(300, 200), constrained: false)
        solid.pointerUp(at: point(300, 200), constrained: false)
        solid.escape()
        solid.selectTool(.select)
        #expect(EditorCursor.at(point(200, 150), in: solid) == .move)
        #expect(EditorCursor.at(point(350, 150), in: solid) == .arrow)

        let words = state(tool: .text)
        words.pointerDown(at: point(100, 100))
        words.textChanged(to: "Hello")
        words.endTextEditing()
        words.escape()
        words.selectTool(.select)
        #expect(EditorCursor.at(point(110, 110), in: words) == .move)
        #expect(EditorCursor.at(point(110, 300), in: words) == .arrow)
    }

    @Test(
        "the annotation that is selected has the four arrows over itself, and a handle's own cursor"
    )
    func moveOverTheSelected() {
        let state = stateWithSelectedRectangle()
        #expect(EditorCursor.at(point(200, 100), in: state) == .move)
        // The handle is on the frame, outside the line, and has its own.
        #expect(EditorCursor.at(point(94, 94), in: state) == .resizeTopLeftBottomRight)
        // A moved mouse is not a pressed one: the cursor is not the closed hand over an annotation.
        #expect(EditorCursor.at(point(200, 100), in: state) != .closedHand)
    }

    @Test("the handle of a text pulls along a diagonal")
    func textSizeHandle() {
        let state = state(tool: .text)
        state.pointerDown(at: point(100, 100))
        state.textChanged(to: "Hello")
        state.endTextEditing()
        let text = state.selectedAnnotation
        #expect(text != nil)
        let box = text?.box ?? .zero
        // On the corner of the frame, which is 2 points out from the box.
        #expect(
            EditorCursor.at(point(box.maxX + 2, box.maxY + 2), in: state)
                == .resizeTopLeftBottomRight)
        // The other corners have no handle: a text is not stretched.
        #expect(EditorCursor.at(point(box.minX - 2, box.minY - 2), in: state) == .iBeam)
    }

    @Test("the four arrows are a cursor of their own")
    func moveIsTheCursorOfItsOwn() {
        // Compared first and reported as a flag, as in `systemCursors`.
        let ours = EditorCursor.move.cursor === MoveCursor.cursor
        let theArrow = EditorCursor.move.cursor === NSCursor.arrow
        let theHand = EditorCursor.move.cursor === NSCursor.openHand
        #expect(ours)
        #expect(!theArrow)
        #expect(!theHand)
    }

    // MARK: The crop

    /// The crop tool with the selection from (100, 100) to (300, 200), or to `corner`, made.
    private func stateWithCropSelection(
        zoom: CGFloat? = nil, to corner: CGPoint = CGPoint(x: 300, y: 200)
    ) -> EditorState {
        let state = state(tool: .crop)
        state.pointerDown(at: point(100, 100))
        state.pointerDragged(to: corner, constrained: false)
        state.pointerUp(at: corner, constrained: false)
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
        // The band of an edge reaches 10 points out of the selection, and 4 into it.
        #expect(EditorCursor.at(point(309, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(311, 150), in: state) == .crosshair)
        #expect(EditorCursor.at(point(297, 150), in: state) == .resizeHorizontal)
        #expect(EditorCursor.at(point(295, 150), in: state) == .openHand)
    }

    @Test("the band of an edge of the crop is 10 points of the screen out, as every mark is")
    func cropReachFollowsTheZoom() {
        // A selection that is large enough at every zoom, so that its places are not made
        // smaller: it is 400 by 300, and the right side is at x = 500.
        let corner = point(500, 400)
        let zoomedOut = stateWithCropSelection(zoom: 0.5, to: corner)
        // 10 points of the screen are 20 of the image at 50%.
        #expect(EditorCursor.at(point(519.9, 250), in: zoomedOut) == .resizeHorizontal)
        #expect(EditorCursor.at(point(520.1, 250), in: zoomedOut) == .crosshair)
        // And 5 at 200%.
        let zoomedIn = stateWithCropSelection(zoom: 2, to: corner)
        #expect(EditorCursor.at(point(504.9, 250), in: zoomedIn) == .resizeHorizontal)
        #expect(EditorCursor.at(point(505.1, 250), in: zoomedIn) == .crosshair)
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

        // Nothing is selected once another tool is chosen, so there is no handle, and the arrow
        // itself has the four arrows...
        state.selectTool(.select)
        #expect(EditorCursor.at(point(300, 200), in: state) == .move)

        // ...until a click on the line selects the arrow again.
        state.pointerDown(at: point(200, 150))
        state.pointerUp(at: point(200, 150), constrained: false)
        #expect(state.selection != nil)
        #expect(EditorCursor.at(point(300, 200), in: state) == .crosshair)
        #expect(EditorCursor.at(point(103, 99), in: state) == .crosshair)
        // A handle is 20 points wide, 10 to each side, and then it is the line again.
        #expect(EditorCursor.at(point(109.9, 100), in: state) == .crosshair)
        // The middle of the line is the bend handle now (M11.11); a quarter along it is the body.
        #expect(EditorCursor.at(point(200, 150), in: state) == .crosshair)
        #expect(EditorCursor.at(point(150, 125), in: state) == .move)
        #expect(EditorCursor.at(point(200, 100), in: state) == .arrow)
    }

    @Test("the middle handle of an arrow pulls any way, as its ends do (M11.11)")
    func bendHandle() {
        #expect(EditorCursor.cursor(for: .bend) == .crosshair)
        #expect(EditorCursor.cursor(for: .bend) == EditorCursor.cursor(for: .start))
    }
}
