import CoreGraphics
import Testing

@testable import SnapFlare

/// The placement of the hover tooltip (M12.5): above the control, centered, flipping below when
/// there is no room above and clamping into the screen. Pure, so no window is needed.
@Suite("ToolTipGeometry")
struct ToolTipGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 1000)
    private let tip = CGSize(width: 80, height: 24)

    @Test("above the control, centered on it")
    func above() {
        let anchor = CGRect(x: 100, y: 100, width: 28, height: 24)
        let origin = ToolTipGeometry.origin(for: tip, anchor: anchor, screen: screen)
        #expect(origin == CGPoint(x: 74, y: 130))
    }

    @Test("flips below when there is no room above")
    func below() {
        let anchor = CGRect(x: 100, y: 970, width: 28, height: 24)
        let origin = ToolTipGeometry.origin(for: tip, anchor: anchor, screen: screen)
        #expect(origin == CGPoint(x: 74, y: 940))
    }

    @Test("clamps to the left edge")
    func left() {
        let anchor = CGRect(x: 0, y: 100, width: 28, height: 24)
        let origin = ToolTipGeometry.origin(for: tip, anchor: anchor, screen: screen)
        #expect(origin.x == 0)
    }

    @Test("clamps to the right edge")
    func right() {
        let anchor = CGRect(x: 990, y: 100, width: 28, height: 24)
        let origin = ToolTipGeometry.origin(for: tip, anchor: anchor, screen: screen)
        #expect(origin.x == 920)
    }

    @Test("a tip wider than the screen starts at the left edge")
    func widerThanScreen() {
        let anchor = CGRect(x: 500, y: 100, width: 28, height: 24)
        let origin = ToolTipGeometry.origin(
            for: CGSize(width: 1200, height: 24), anchor: anchor, screen: screen)
        #expect(origin.x == 0)
    }

    @Test("when neither side has room, stays above clamped vertically")
    func tallControl() {
        let small = CGRect(x: 0, y: 0, width: 1000, height: 200)
        let anchor = CGRect(x: 100, y: 0, width: 28, height: 200)
        let origin = ToolTipGeometry.origin(for: tip, anchor: anchor, screen: small)
        #expect(origin == CGPoint(x: 74, y: 176))
    }

    @Test("the gap is six points")
    func gap() {
        #expect(ToolTipGeometry.gap == 6)
    }

    @Test("a global frame becomes a screen rect, y flipped about the content's top")
    func screenRect() {
        let global = CGRect(x: 10, y: 20, width: 28, height: 24)
        let content = CGRect(x: 100, y: 200, width: 800, height: 600)
        let rect = ToolTipGeometry.screenRect(global: global, content: content)
        #expect(rect == CGRect(x: 110, y: 756, width: 28, height: 24))
    }
}
