import CoreGraphics
import Testing

@testable import SnapFlare

/// The highlighter in the editing of a selection in place (M12.7, F-014): the tool is on the bar,
/// the band is painted inside the selection, and ⇧ makes it straight there too.
@MainActor
@Suite("QuickEditHighlight")
struct QuickEditHighlightTests {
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

    @Test("the highlighter is on the bar, right after the pen")
    func toolOnTheBar() throws {
        let tools = QuickEditController.tools
        #expect(tools.contains(.highlight))
        let pen = try #require(tools.firstIndex(of: .pen))
        #expect(tools[pen + 1] == .highlight)
    }

    @Test("a drag paints a band whose points stay inside the selection")
    func dragClamped() throws {
        let controller = make()
        controller.state.selectTool(.highlight)
        controller.pointerDown(at: CGPoint(x: 320, y: 300))
        controller.pointerDragged(to: CGPoint(x: 900, y: 320))
        controller.pointerUp(at: CGPoint(x: 900, y: 320))
        let made = try #require(controller.state.annotations.last)
        #expect(made.kind == .highlight)
        // A point clamped to the far edge is on it, and `contains` leaves the far edges out.
        #expect(
            made.points.allSatisfy {
                $0.x >= selection.minX && $0.x <= selection.maxX
                    && $0.y >= selection.minY && $0.y <= selection.maxY
            })
        #expect(controller.state.selectedAnnotation == nil)
    }

    @Test("with shift the band is straight inside the selection")
    func straight() throws {
        let controller = make()
        controller.state.selectTool(.highlight)
        controller.pointerDown(at: CGPoint(x: 320, y: 300))
        controller.pointerDragged(to: CGPoint(x: 600, y: 330), constrained: true)
        controller.pointerUp(at: CGPoint(x: 600, y: 330), constrained: true)
        let made = try #require(controller.state.annotations.last)
        #expect(made.points.count == 2)
        #expect(made.points[0].y == made.points[1].y)
    }
}
