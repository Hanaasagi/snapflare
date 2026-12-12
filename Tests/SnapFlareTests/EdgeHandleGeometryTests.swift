import CoreGraphics
import Testing

@testable import SnapFlare

/// The lens of the handle (F-005, M10.3): where its curve is, what is on it, and that what is
/// drawn and what is under the pointer are the same thing. It is arithmetic on a frame; how it
/// looks is for the previews of the handle.
@Suite("EdgeHandleGeometry")
struct EdgeHandleGeometryTests {
    /// The lens of a window of 548 points: 26 deep, with the straight side at x = 100.
    private let lens = EdgeHandleGeometry(frame: CGRect(x: 74, y: 10, width: 26, height: 548))

    @Test("the lens is 26 points deep, and the strip that calls the handle up is 12 wide")
    func numbers() {
        #expect(EdgeHandleGeometry.depth == 26)
        #expect(EdgeHandleGeometry.triggerWidth == 12)
        // The strip is not wider than the lens: the pointer that is brought to the lens is
        // already in it.
        #expect(EdgeHandleGeometry.triggerWidth < EdgeHandleGeometry.depth)
    }

    // MARK: How deep

    @Test("the curve is on the edge at both ends, and as deep as the frame is wide in the middle")
    func depthAtTheEndsAndTheMiddle() {
        #expect(lens.depth(atY: 10) == 0)
        #expect(lens.depth(atY: 558) == 0)
        #expect(lens.depth(atY: 284) == 26)
    }

    @Test("a quarter of the way along, the curve is three quarters of the way in")
    func depthAtAQuarter() {
        #expect(lens.depth(atY: 10 + 548 / 4) == 19.5)
        #expect(lens.depth(atY: 558 - 548 / 4) == 19.5)
    }

    @Test("the curve is the same from the top as from the bottom, and deepest at the middle")
    func depthSymmetric() {
        var last: CGFloat = -1
        for step in stride(from: 0, through: 274, by: 2) {
            let fromTop = lens.depth(atY: 10 + CGFloat(step))
            let fromBottom = lens.depth(atY: 558 - CGFloat(step))
            #expect(abs(fromTop - fromBottom) < 0.000_001, "\(step)")
            #expect(fromTop >= last, "\(step)")
            last = fromTop
        }
    }

    @Test("outside the frame, the lens is not there at all")
    func depthOutside() {
        #expect(lens.depth(atY: 9.9) == 0)
        #expect(lens.depth(atY: 558.1) == 0)
        #expect(lens.depth(atY: -1000) == 0)
        #expect(lens.depth(atY: .infinity) == 0)
    }

    // MARK: What is on it

    @Test("the straight side is on the lens, all along it, and nothing past it is")
    func straightSide() {
        for y in stride(from: 10.0, through: 558, by: 17) {
            #expect(lens.contains(CGPoint(x: 100, y: y)), "\(y)")
            #expect(!lens.contains(CGPoint(x: 100.001, y: y)), "\(y)")
            #expect(!lens.contains(CGPoint(x: 140, y: y)), "\(y)")
        }
    }

    @Test(
        "in the middle, every point from the curve to the straight side is on it, and none beyond")
    func middle() {
        #expect(lens.contains(CGPoint(x: 74, y: 284)))
        #expect(lens.contains(CGPoint(x: 87, y: 284)))
        #expect(!lens.contains(CGPoint(x: 73.99, y: 284)))
        #expect(!lens.contains(CGPoint(x: 30, y: 284)))
    }

    @Test(
        "near the ends the lens is thin: a point that is farther from the edge than the curve is, is not on it"
    )
    func nearTheEnds() {
        // 5% of the way along: 4 × 26 × 0.05 × 0.95 = 4.94 points deep.
        let y: CGFloat = 10 + 548 * 0.05
        #expect(lens.contains(CGPoint(x: 100 - 4.9, y: y)))
        #expect(!lens.contains(CGPoint(x: 100 - 5.0, y: y)))
        // On the line of the edge's end, the lens is one point.
        #expect(lens.contains(CGPoint(x: 100, y: 10)))
        #expect(!lens.contains(CGPoint(x: 99.9, y: 10)))
        #expect(lens.contains(CGPoint(x: 100, y: 558)))
        #expect(!lens.contains(CGPoint(x: 99.9, y: 558)))
    }

    @Test("above the top and under the bottom of the edge nothing is on the lens")
    func beyondTheEnds() {
        #expect(!lens.contains(CGPoint(x: 100, y: 9.9)))
        #expect(!lens.contains(CGPoint(x: 100, y: 558.1)))
        #expect(!lens.contains(CGPoint(x: 90, y: 9.9)))
        #expect(!lens.contains(CGPoint(x: 90, y: 558.1)))
    }

    @Test("a lens with no width or no height has nothing on it")
    func degenerate() {
        let none = [
            CGRect(x: 0, y: 0, width: 0, height: 100), CGRect(x: 0, y: 0, width: 26, height: 0),
            CGRect(x: 0, y: 0, width: 0, height: 0),
        ]
        for frame in none {
            let geometry = EdgeHandleGeometry(frame: frame)
            #expect(!geometry.contains(CGPoint(x: 0, y: 0)), "\(frame)")
            #expect(!geometry.contains(CGPoint(x: 13, y: 50)), "\(frame)")
            #expect(geometry.depth(atY: 50) == 0, "\(frame)")
        }
    }

    @Test("the frame can be anywhere, the lens is the same relative to it")
    func moved() {
        let there = EdgeHandleGeometry(frame: CGRect(x: 800, y: -300, width: 26, height: 548))
        for (x, y) in [(13.0, 274.0), (25.0, 100.0), (1.0, 10.0), (0.2, 274.0), (13, 540)] {
            let here = lens.contains(CGPoint(x: 74 + x, y: 10 + y))
            #expect(there.contains(CGPoint(x: 800 + x, y: -300 + y)) == here, "\(x), \(y)")
        }
    }

    // MARK: Drawn and pressed are the same

    /// The point of the curve a fraction `along` of the way from the top, worked out from the
    /// quadratic curve that is drawn and not from the formula of `depth`.
    private func drawn(_ along: CGFloat) -> CGPoint {
        let start = CGPoint(x: 100, y: 10)
        let control = CGPoint(x: 100 - 2 * 26, y: 284)
        let end = CGPoint(x: 100, y: 558)
        let a = (1 - along) * (1 - along)
        let b = 2 * along * (1 - along)
        let c = along * along
        return CGPoint(
            x: a * start.x + b * control.x + c * end.x, y: a * start.y + b * control.y + c * end.y)
    }

    @Test(
        "the curve is where the formula says: a point just inside it is on the lens, one just outside is not"
    )
    func curveAndFormulaAgree() {
        for along in stride(from: 0.02, through: 0.98, by: 0.02) {
            let point = drawn(CGFloat(along))
            #expect(lens.contains(CGPoint(x: point.x + 0.01, y: point.y)), "\(along)")
            #expect(!lens.contains(CGPoint(x: point.x - 0.01, y: point.y)), "\(along)")
        }
    }

    @Test("the path of the lens holds the points that the formula says, and no others")
    func pathAndFormulaAgree() {
        let path = lens.lens()
        var checked = 0
        for x in stride(from: 70.0, through: 104, by: 0.5) {
            for y in stride(from: 5.0, through: 563, by: 3.5) {
                let point = CGPoint(x: x, y: y)
                // The edge itself is the one place where the two may differ by a hair.
                if abs(lens.depth(atY: y) - (100 - x)) < 0.05 { continue }
                if x > 99.95 { continue }
                #expect(path.contains(point) == lens.contains(point), "\(point)")
                checked += 1
            }
        }
        #expect(checked > 3_000)
    }

    @Test("the curve starts at the top end of the edge and ends at the bottom end of it")
    func curveEnds() {
        let curve = lens.curve()
        let box = curve.boundingBoxOfPath

        #expect(abs(box.minY - 10) < 0.000_001)
        #expect(abs(box.maxY - 558) < 0.000_001)
        #expect(abs(box.maxX - 100) < 0.000_001)
        // The curve itself goes 26 in, and not as far as the point that bends it.
        #expect(abs(box.minX - 74) < 0.000_001)
        #expect(curve.currentPoint == CGPoint(x: 100, y: 558))
    }

    @Test("the lens is the curve closed by the straight side, which is the line of the edge")
    func lensIsClosed() {
        let box = lens.lens().boundingBoxOfPath

        #expect(abs(box.minX - 74) < 0.000_001)
        #expect(abs(box.maxX - 100) < 0.000_001)
        #expect(abs(box.height - 548) < 0.000_001)
    }
}
