import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("ArrowHead")
struct ArrowHeadTests {
    private func expectClose(_ point: CGPoint, _ x: CGFloat, _ y: CGFloat) {
        #expect(abs(point.x - x) < 1e-9 && abs(point.y - y) < 1e-9, "\(point) is not (\(x), \(y))")
    }

    @Test("the head of a horizontal arrow is a triangle that is 22 points long for a medium line")
    func horizontal() throws {
        let head = try #require(
            ArrowHead(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 10), lineWidth: 4))
        expectClose(head.tip, 110, 10)
        // 22 points back from the tip, and 9.9 (0.45 of 22) to each side.
        expectClose(head.base, 88, 10)
        expectClose(head.first, 88, 19.9)
        expectClose(head.second, 88, 0.1)
    }

    @Test("the head of a diagonal arrow is turned with it")
    func diagonal() throws {
        // From (0, 0) to (30, 40): 50 long, the direction is (0.6, 0.8).
        let head = try #require(
            ArrowHead(from: .zero, to: CGPoint(x: 30, y: 40), lineWidth: 4))
        expectClose(head.base, 16.8, 22.4)
        expectClose(head.first, 8.88, 28.34)
        expectClose(head.second, 24.72, 16.46)
    }

    @Test("a thicker line has a longer head: 14, 22 and 38 points")
    func lengthFollowsTheWidth() throws {
        for (width, expected) in [(2, 14), (4, 22), (8, 38)] as [(CGFloat, CGFloat)] {
            let head = try #require(
                ArrowHead(from: .zero, to: CGPoint(x: 200, y: 0), lineWidth: width))
            #expect(abs((head.tip.x - head.base.x) - expected) < 1e-9)
        }
    }

    @Test("an arrow shorter than its head is all head")
    func shortArrow() throws {
        let head = try #require(
            ArrowHead(from: .zero, to: CGPoint(x: 10, y: 0), lineWidth: 4))
        expectClose(head.base, 0, 0)
        expectClose(head.first, 0, 4.5)
        expectClose(head.second, 0, -4.5)
    }

    @Test("an arrow of no length has no head")
    func noLength() {
        #expect(
            ArrowHead(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 5, y: 5), lineWidth: 4) == nil)
    }
}
