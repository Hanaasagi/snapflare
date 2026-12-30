import CoreGraphics
import Testing

@testable import SnapFlare

/// The crop flow sits in the canvas's coordinates, not the picture's (F-024): the crop is drawn
/// in a context translated by the canvas offset, so the flow must apply the same offset or it
/// lands shifted (and off-screen near an edge).
@MainActor
@Suite("EditorCanvasCropFlow")
struct EditorCanvasCropFlowTests {
    @Test("the crop flow rect applies the canvas offset, not picture coordinates")
    func canvasCoordinates() {
        let picture = CGRect(x: 0, y: 0, width: 800, height: 500)
        let chosen = CGRect(x: 100, y: 80, width: 300, height: 200)
        let rect = EditorCanvasView.cropFlowRect(for: chosen, picture: picture)
        let offset = EditorCanvasGeometry.offset(forPicture: picture)
        #expect(rect == chosen.offsetBy(dx: offset.dx, dy: offset.dy))
        #expect(rect != chosen)
        #expect(EditorCanvasView.cropFlowRect(for: nil, picture: picture) == .zero)
    }
}
