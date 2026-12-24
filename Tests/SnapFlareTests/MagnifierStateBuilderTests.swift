import CoreGraphics
import Testing

@testable import SnapFlare

@MainActor
@Suite("MagnifierStateBuilder")
struct MagnifierStateBuilderTests {
    private let main = FrozenDisplay(
        info: DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 400, height: 600)),
        shot: Shot(image: TestImages.redBlue(width: 400, height: 600), scale: 1))
    private let second = FrozenDisplay(
        info: DisplayInfo(id: 2, frame: CGRect(x: 100, y: 0, width: 400, height: 600)),
        shot: Shot(image: TestImages.redBlue(width: 400, height: 600), scale: 1))

    @Test("no pointer, no card")
    func noPointer() {
        let states = MagnifierStateBuilder.states(
            pointer: nil, drag: nil, displays: [main], colorFormat: .hex, ratio: .free,
            purpose: .screenshot)
        #expect(states.isEmpty)
    }

    @Test("the card is on the display under the pointer")
    func pointerDisplay() {
        let states = MagnifierStateBuilder.states(
            pointer: CGPoint(x: 450, y: 300), drag: nil, displays: [main, second],
            colorFormat: .hex, ratio: .free, purpose: .screenshot)
        #expect(states.count == 1)
        #expect(states[2] != nil)
        #expect(states[2]?.isDragging == false)
    }

    @Test("while dragging, the card stays on the drag's display even if the pointer leaves it")
    func dragStaysOnStartDisplay() throws {
        let drag = SelectionModel.DragSnapshot(
            display: main, start: CGPoint(x: 50, y: 50),
            rect: CGRect(x: 50, y: 50, width: 10, height: 10))
        let states = MagnifierStateBuilder.states(
            pointer: CGPoint(x: 450, y: 300), drag: drag, displays: [main, second],
            colorFormat: .hex, ratio: .free, purpose: .screenshot)
        #expect(states.count == 1)
        let state = states[1]
        #expect(state != nil)
        #expect(state?.isDragging == true)
        let frame = try #require(state?.cardFrame)
        #expect(frame.minX >= 0)
        #expect(frame.maxX <= main.frame.width)
    }
}
