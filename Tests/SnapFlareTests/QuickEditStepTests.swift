import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The step counter in the editing of a selection in place (M12.3, F-014): the tool is on the bar,
/// a press puts a marker down inside the selection, the count runs through the real editor state,
/// and confirming carries the numbers with the annotations.
@MainActor
@Suite("QuickEditStep")
struct QuickEditStepTests {
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)

    private func make() -> QuickEditController {
        QuickEditController(
            display: display,
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: selection, visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667),
            memory: nil, scheduler: ManualScheduler())
    }

    private func place(_ controller: QuickEditController, at point: CGPoint) {
        controller.pointerDown(at: point)
        controller.pointerUp(at: point)
    }

    @Test("the step tool is on the bar, without the crop")
    func toolOnTheBar() {
        #expect(QuickEditController.tools.contains(.step))
        #expect(!QuickEditController.tools.contains(.crop))
    }

    @Test("a press inside the selection puts a marker down, and the count runs")
    func place() {
        let controller = make()
        controller.state.selectTool(.step)
        place(controller, at: CGPoint(x: 400, y: 300))
        place(controller, at: CGPoint(x: 500, y: 300))
        #expect(controller.state.annotations.map(\.number) == [1, 2])
        #expect(controller.state.annotations.allSatisfy { $0.kind == .step })
    }

    @Test("a drag pulls an arrow out, kept inside the selection")
    func dragClamped() throws {
        let controller = make()
        controller.state.selectTool(.step)
        controller.pointerDown(at: CGPoint(x: 400, y: 300))
        controller.pointerDragged(to: CGPoint(x: 900, y: 300))
        controller.pointerUp(at: CGPoint(x: 900, y: 300))
        let made = try #require(controller.state.annotations.last)
        #expect(made.end.x <= selection.maxX)
        #expect(made.end.x > made.start.x)
    }

    @Test("confirming carries the numbers with the annotations")
    func confirm() throws {
        let controller = make()
        let box = QuickEditResultBox()
        controller.onFinish = { box.results.append($0) }
        controller.state.selectTool(.step)
        place(controller, at: CGPoint(x: 400, y: 300))
        place(controller, at: CGPoint(x: 500, y: 300))
        controller.confirm()
        guard case .confirmed(_, let annotations, _)? = box.results.first else {
            Issue.record("not confirmed")
            return
        }
        #expect(annotations.map(\.number) == [1, 2])
    }
}
