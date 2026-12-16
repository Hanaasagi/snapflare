import CoreGraphics
import Testing

@testable import SnapFlare

/// The marks round a region (M10.7, the frame family): an L shaped bracket on each corner and a
/// short bar on the middle of each edge, all of it outside what is chosen, and the places the
/// mouse takes hold of them. The region of a capture, the region of the quick edit and the
/// choice of a crop all have these, so that a region always looks like one.
@Suite("FrameChrome")
struct FrameChromeTests {
    /// 200 × 150 at (100, 100).
    private let region = CGRect(x: 100, y: 100, width: 200, height: 150)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func expectOutline(
        _ actual: [CGPoint], _ expected: [CGPoint],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(actual.count == expected.count, sourceLocation: sourceLocation)
        for (a, e) in zip(actual, expected) {
            #expect(
                abs(a.x - e.x) < 1e-9 && abs(a.y - e.y) < 1e-9, "\(actual) is not \(expected)",
                sourceLocation: sourceLocation)
        }
    }

    private func expectRect(
        _ actual: CGRect?, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        guard let actual else {
            Issue.record("no rect", sourceLocation: sourceLocation)
            return
        }
        #expect(
            abs(actual.minX - x) < 1e-9 && abs(actual.minY - y) < 1e-9
                && abs(actual.width - width) < 1e-9 && abs(actual.height - height) < 1e-9,
            "\(actual) is not (\(x), \(y), \(width), \(height))", sourceLocation: sourceLocation)
    }

    // MARK: Brackets

    @Test("a bracket is an L 3 points thick with arms of 14, outside the corner of the region")
    func brackets() {
        let chrome = FrameChrome(region: region, unit: 1)
        #expect(chrome.brackets.map(\.handle) == [.topLeft, .topRight, .bottomRight, .bottomLeft])
        expectOutline(
            chrome.brackets[0].outline,
            [
                point(97, 97), point(114, 97), point(114, 100), point(100, 100), point(100, 114),
                point(97, 114),
            ])
        expectOutline(
            chrome.brackets[1].outline,
            [
                point(303, 97), point(286, 97), point(286, 100), point(300, 100), point(300, 114),
                point(303, 114),
            ])
        expectOutline(
            chrome.brackets[2].outline,
            [
                point(303, 253), point(286, 253), point(286, 250), point(300, 250),
                point(300, 236), point(303, 236),
            ])
        expectOutline(
            chrome.brackets[3].outline,
            [
                point(97, 253), point(114, 253), point(114, 250), point(100, 250), point(100, 236),
                point(97, 236),
            ])
    }

    @Test("the arms are a third of the short side when that is less than 14")
    func shortArms() {
        // 30 × 30: arms of 10.
        let chrome = FrameChrome(region: CGRect(x: 100, y: 100, width: 30, height: 30), unit: 1)
        #expect(chrome.brackets[0].outline[1] == point(110, 97))
        #expect(chrome.brackets[0].outline[4] == point(100, 110))
        // The arm is never shorter than the bracket is thick.
        let tiny = FrameChrome(region: CGRect(x: 100, y: 100, width: 6, height: 6), unit: 1)
        #expect(tiny.brackets[0].outline[1] == point(103, 97))
    }

    @Test("the one the mouse is on, or presses, is 4.5 points thick, and the others stay 3")
    func activeBracket() {
        let chrome = FrameChrome(region: region, unit: 1, active: .bottomRight)
        expectOutline(
            chrome.brackets[2].outline,
            [
                point(304.5, 254.5), point(286, 254.5), point(286, 250), point(300, 250),
                point(300, 236), point(304.5, 236),
            ])
        expectOutline(
            chrome.brackets[0].outline,
            FrameChrome(region: region, unit: 1).brackets[0].outline)
    }

    @Test("the marks are as large as a screen point, not as an image point")
    func marksFollowTheZoom() {
        let chrome = FrameChrome(region: region, unit: 0.5)
        // 14 points of the screen are 7, and 3 are 1.5.
        expectOutline(
            chrome.brackets[0].outline,
            [
                point(98.5, 98.5), point(107, 98.5), point(107, 100), point(100, 100),
                point(100, 107), point(98.5, 107),
            ])
    }

    // MARK: Bars

    @Test("a bar is 22 long and 3 thick, on the middle of each edge, outside it")
    func bars() {
        let chrome = FrameChrome(region: region, unit: 1)
        #expect(chrome.bars.map(\.handle) == [.top, .right, .bottom, .left])
        expectRect(chrome.bars[0].rect, 189, 97, 22, 3)
        expectRect(chrome.bars[1].rect, 300, 164, 3, 22)
        expectRect(chrome.bars[2].rect, 189, 250, 22, 3)
        expectRect(chrome.bars[3].rect, 97, 164, 3, 22)
    }

    @Test("the bars are there when the short side is 56 points or more, all four or none")
    func barsNeedRoom() {
        let wide = CGRect(x: 0, y: 0, width: 300, height: 56)
        #expect(FrameChrome(region: wide, unit: 1).bars.count == 4)
        let low = CGRect(x: 0, y: 0, width: 300, height: 55.5)
        #expect(FrameChrome(region: low, unit: 1).bars.isEmpty)
        // Points of the screen: at 200% a region of 28 image points is 56 on the screen.
        let small = CGRect(x: 0, y: 0, width: 40, height: 28)
        #expect(FrameChrome(region: small, unit: 0.5).bars.count == 4)
        #expect(FrameChrome(region: small, unit: 1).bars.isEmpty)
    }

    @Test("the bar the mouse is on is 4.5 thick")
    func activeBar() {
        let chrome = FrameChrome(region: region, unit: 1, active: .top)
        expectRect(chrome.bars[0].rect, 189, 95.5, 22, 4.5)
        expectRect(chrome.bars[1].rect, 300, 164, 3, 22)
    }

    // MARK: At the edge of the screen

    @Test("marks that would be off the screen are drawn inside, a side at a time")
    func atTheLimit() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 600)
        let chrome = FrameChrome(
            region: CGRect(x: 0, y: 0, width: 200, height: 150), unit: 1, limits: screen)
        // The top left corner touches two edges of the screen: both arms inside.
        expectOutline(
            chrome.brackets[0].outline,
            [point(0, 0), point(14, 0), point(14, 3), point(3, 3), point(3, 14), point(0, 14)])
        // The top right corner touches the top only: the vertical arm is outside, the
        // horizontal one inside.
        expectOutline(
            chrome.brackets[1].outline,
            [
                point(203, 0), point(186, 0), point(186, 3), point(200, 3), point(200, 14),
                point(203, 14),
            ])
        // The bars: the top one inside, the left one inside, the right and the bottom outside.
        expectRect(chrome.bars[0].rect, 89, 0, 22, 3)
        expectRect(chrome.bars[1].rect, 200, 64, 3, 22)
        expectRect(chrome.bars[2].rect, 89, 150, 22, 3)
        expectRect(chrome.bars[3].rect, 0, 64, 3, 22)
    }

    @Test("a mark that has room for its thickness, and no more, is still outside")
    func atTheLimitExactly() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 600)
        // 3 points from every side of the screen, which is the thickness of a mark: just room.
        let snug = FrameChrome(
            region: CGRect(x: 3, y: 3, width: 794, height: 594), unit: 1, limits: screen)
        expectOutline(
            snug.brackets[0].outline,
            [point(0, 0), point(17, 0), point(17, 3), point(3, 3), point(3, 17), point(0, 17)])
        expectOutline(
            snug.brackets[2].outline,
            [
                point(800, 600), point(783, 600), point(783, 597), point(797, 597), point(797, 583),
                point(800, 583),
            ])
        // Half a point less room, and the marks of that side go inside the region.
        let tight = FrameChrome(
            region: CGRect(x: 2.5, y: 2.5, width: 795, height: 595), unit: 1, limits: screen)
        expectOutline(
            tight.brackets[0].outline,
            [
                point(2.5, 2.5), point(16.5, 2.5), point(16.5, 5.5), point(5.5, 5.5),
                point(5.5, 16.5), point(2.5, 16.5),
            ])
        expectOutline(
            tight.brackets[2].outline,
            [
                point(797.5, 597.5), point(783.5, 597.5), point(783.5, 594.5),
                point(794.5, 594.5), point(794.5, 583.5), point(797.5, 583.5),
            ])
    }

    @Test("a region that is as large as the screen has everything inside")
    func wholeScreen() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 600)
        let chrome = FrameChrome(region: screen, unit: 1, limits: screen)
        expectOutline(
            chrome.brackets[2].outline,
            [
                point(800, 600), point(786, 600), point(786, 597), point(797, 597), point(797, 586),
                point(800, 586),
            ])
    }

    // MARK: Taking hold

    @Test("a corner is taken in a square of 24, 8 inside the region and 16 outside it")
    func cornerZones() {
        let chrome = FrameChrome(region: region, unit: 1)
        #expect(chrome.grab(at: point(100, 100)) == .topLeft)
        #expect(chrome.grab(at: point(84, 84)) == .topLeft)
        #expect(chrome.grab(at: point(108, 108)) == .topLeft)
        #expect(chrome.grab(at: point(83.5, 90)) == nil)
        #expect(chrome.grab(at: point(109, 109)) == nil)
        #expect(chrome.grab(at: point(316, 84)) == .topRight)
        #expect(chrome.grab(at: point(292, 108)) == .topRight)
        #expect(chrome.grab(at: point(316, 266)) == .bottomRight)
        #expect(chrome.grab(at: point(292, 242)) == .bottomRight)
        #expect(chrome.grab(at: point(84, 266)) == .bottomLeft)
        #expect(chrome.grab(at: point(108, 242)) == .bottomLeft)
    }

    @Test("an edge is taken in a band of 14, 10 outside the region and 4 inside it")
    func edgeBands() {
        let chrome = FrameChrome(region: region, unit: 1)
        #expect(chrome.grab(at: point(200, 90)) == .top)
        #expect(chrome.grab(at: point(200, 104)) == .top)
        #expect(chrome.grab(at: point(200, 89.5)) == nil)
        #expect(chrome.grab(at: point(200, 104.5)) == nil)
        #expect(chrome.grab(at: point(310, 175)) == .right)
        #expect(chrome.grab(at: point(296, 175)) == .right)
        #expect(chrome.grab(at: point(200, 260)) == .bottom)
        #expect(chrome.grab(at: point(200, 246)) == .bottom)
        #expect(chrome.grab(at: point(90, 175)) == .left)
        #expect(chrome.grab(at: point(104, 175)) == .left)
        // The inside of the region is not an edge.
        #expect(chrome.grab(at: point(200, 175)) == nil)
    }

    @Test("a corner wins over an edge where the two meet")
    func cornerBeforeEdge() {
        let chrome = FrameChrome(region: region, unit: 1)
        #expect(chrome.grab(at: point(95, 105)) == .topLeft)
        #expect(chrome.grab(at: point(105, 95)) == .topLeft)
        #expect(chrome.grab(at: point(95, 120)) == .left)
        #expect(chrome.grab(at: point(120, 120)) == nil)
        #expect(chrome.grab(at: point(130, 95)) == .top)
    }

    @Test("a small region has smaller places to take, a third of its short side at most")
    func smallRegion() {
        let small = FrameChrome(region: CGRect(x: 100, y: 100, width: 30, height: 30), unit: 1)
        // The corner square is 10: 3.33 inside and 6.67 outside.
        #expect(small.grab(at: point(94, 94)) == .topLeft)
        #expect(small.grab(at: point(102, 102)) == .topLeft)
        #expect(small.grab(at: point(92, 92)) == nil)
        #expect(small.grab(at: point(104, 104)) == nil)
        // The band is as narrow: 4.17 outside, 1.67 inside.
        #expect(small.grab(at: point(115, 96)) == .top)
        #expect(small.grab(at: point(115, 95)) == nil)
        #expect(small.grab(at: point(115, 102)) == nil)
    }

    @Test("the places are of the screen: they are half as large in image points at 200%")
    func zonesFollowTheZoom() {
        let chrome = FrameChrome(region: region, unit: 0.5)
        #expect(chrome.grab(at: point(92, 92)) == .topLeft)
        #expect(chrome.grab(at: point(91.5, 100)) == nil)
        #expect(chrome.grab(at: point(104, 104)) == .topLeft)
        #expect(chrome.grab(at: point(104.5, 104.5)) == nil)
        #expect(chrome.grab(at: point(200, 95)) == .top)
        #expect(chrome.grab(at: point(200, 94.5)) == nil)
        #expect(chrome.grab(at: point(200, 102)) == .top)
        #expect(chrome.grab(at: point(200, 102.5)) == nil)
    }
}
