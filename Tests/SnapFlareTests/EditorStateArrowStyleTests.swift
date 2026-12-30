import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// Choosing the style of an arrow (M11.12, F-005): the card sets it on what is selected, or on the
/// next arrow when nothing is; one choice is one step of the history; a copy keeps it; and the
/// memory carries it to the next window.
@MainActor
@Suite("EditorStateArrowStyle")
struct EditorStateArrowStyleTests {
    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// An arrow across the middle, selected, with the arrow tool still on.
    private func drawn() -> EditorState {
        let state = state()
        state.selectTool(.arrow)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(350, 100), constrained: false)
        return state
    }

    @Test("a new arrow is the stroked one, and the card changes the selected arrow")
    func choose() throws {
        let state = drawn()
        let made = try #require(state.annotations.last)
        #expect(made.style.arrowStyle == .stroked)
        state.setArrowStyle(.tapered)
        #expect(try #require(state.annotations.last).style.arrowStyle == .tapered)
        // The tool draws the next one the same way.
        #expect(state.toolStyle(of: .arrow).arrowStyle == .tapered)
        // And back.
        state.setArrowStyle(.stroked)
        #expect(try #require(state.annotations.last).style.arrowStyle == .stroked)
    }

    @Test("one choice is one step of the history, and a copy keeps the style")
    func historyAndCopy() throws {
        let state = drawn()
        state.setArrowStyle(.tapered)
        state.undo()
        #expect(try #require(state.annotations.last).style.arrowStyle == .stroked)
        state.redo()
        #expect(try #require(state.annotations.last).style.arrowStyle == .tapered)
        state.copySelection()
        state.paste()
        #expect(try #require(state.annotations.last).style.arrowStyle == .tapered)
    }

    @Test("with nothing selected the choice is for the next arrow")
    func nothingSelected() {
        let state = state()
        state.selectTool(.arrow)
        state.setArrowStyle(.tapered)
        #expect(state.toolStyle(of: .arrow).arrowStyle == .tapered)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(350, 100), constrained: false)
        #expect(state.annotations.last?.style.arrowStyle == .tapered)
    }

    @Test("a line has no style of an arrow, and choosing one does not touch it")
    func lineHasNone() throws {
        let state = state()
        state.selectTool(.line)
        state.pointerDown(at: point(50, 100))
        state.pointerUp(at: point(350, 100), constrained: false)
        let before = try #require(state.annotations.last)
        state.setArrowStyle(.tapered)
        #expect(try #require(state.annotations.last) == before)
        #expect(AnnotationKind.line.usesArrowStyle == false)
        #expect(AnnotationKind.arrow.usesArrowStyle)
    }

    @Test("the memory carries the style to the next window")
    func memory() {
        let stored = EditorStyleMemory.stored(
            AnnotationStyle(color: .blue, arrowStyle: .tapered))
        #expect(stored["arrowStyle"] as? String == "tapered")
        let read = EditorStyleMemory.style(from: stored)
        #expect(read.arrowStyle == .tapered)
        #expect(read.color == .blue)
        // Something it does not know is the factory value, and its neighbours are kept.
        let odd = EditorStyleMemory.stored(AnnotationStyle(arrowStyle: .tapered))
        var broken = odd
        broken["arrowStyle"] = "swirly"
        let fixed = EditorStyleMemory.style(from: broken)
        #expect(fixed.arrowStyle == .stroked)
        #expect(EditorStyleMemory.style(from: [:]).arrowStyle == .stroked)
    }
}
