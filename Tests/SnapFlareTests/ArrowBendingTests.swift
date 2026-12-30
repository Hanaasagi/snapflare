import CoreGraphics
import Testing

@testable import SnapFlare

/// Bending an arrow with its middle handle and keeping the arc while an end is dragged (M11.11,
/// F-005). The handle is kept between the ends and inside the image, ⇧ makes the arc symmetric,
/// letting go near the line makes it straight again, and an end takes the arc with it.
@Suite("ArrowBending")
struct ArrowBendingTests {
    private let image = CGRect(x: 0, y: 0, width: 400, height: 200)
    private let start = CGPoint(x: 50, y: 100)
    private let end = CGPoint(x: 350, y: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func control(
        at p: CGPoint, symmetric: Bool = false, unit: CGFloat = 1
    ) -> CGPoint? {
        ArrowBending.control(from: start, to: end, handleAt: p, symmetric: symmetric, unit: unit)
    }

    private func arrow(bend: CGPoint?) -> Annotation {
        var made = Annotation(
            id: 1, kind: .arrow, start: start, end: end, style: AnnotationStyle())
        made.bend = bend
        return made
    }

    @Test("the handle goes where the mouse is, and the arc reaches half of it")
    func followsTheMouse() throws {
        let control = try #require(control(at: point(200, 160)))
        #expect(control == point(200, 160))
        let curve = try #require(arrow(bend: control).curve)
        #expect(curve.point(at: 0.5) == point(200, 130))
    }

    @Test("nothing is clamped: the handle goes past the ends and makes a hook")
    func notClampedAlongTheChord() throws {
        let past = try #require(control(at: point(500, 160)))
        #expect(past == point(500, 160))
        let before = try #require(control(at: point(-100, 160)))
        #expect(before == point(-100, 160))
        // The curve reaches past the tip and comes back: the head points the way it arrives.
        let bent = arrow(bend: point(500, 160))
        let curve = try #require(bent.curve)
        #expect(curve.bounds.maxX > bent.end.x)
        let figure = try #require(bent.arrowFigure)
        let head = (tip: figure.head[0], base: figure.shaft.end)
        #expect(head.base.x > head.tip.x)
        // Right on the line, however far along, is still straight.
        #expect(control(at: point(900, 100)) == nil)
    }

    @Test("letting go near the line makes the arrow straight again")
    func snapsToStraight() throws {
        #expect(control(at: point(200, 103)) == nil)
        #expect(control(at: point(200, 97)) == nil)
        let far = try #require(control(at: point(200, 104)))
        #expect(far == point(200, 104))
        // Anywhere along the line, not only at its middle.
        #expect(control(at: point(300, 102)) == nil)
        // At 200% the same four points of the screen are two of the image.
        let zoomed = try #require(control(at: point(200, 103), unit: 0.5))
        #expect(zoomed == point(200, 103))
        #expect(control(at: point(200, 101), unit: 0.5) == nil)
    }

    @Test("with shift the arc is the same on both sides")
    func symmetric() throws {
        let right = try #require(control(at: point(300, 160), symmetric: true))
        #expect(right == point(200, 160))
        let left = try #require(control(at: point(80, 40), symmetric: true))
        #expect(left == point(200, 40))
    }

    @Test("the arc can be pulled as deep as the mouse goes, out of the picture if it likes")
    func arcAsDeepAsTheMouse() throws {
        // Nothing shortens the way across: 900 down is 450 of arc.
        let deep = try #require(control(at: point(200, 1000)))
        #expect(deep == point(200, 1000))
        let curve = try #require(arrow(bend: deep).curve)
        #expect(curve.point(at: 0.5) == point(200, 550))
        // The picture is 200 tall, so most of it is outside and is cut when it is drawn.
        #expect(curve.bounds.maxY > image.maxY)
        #expect(!image.contains(curve.bounds))
    }

    @Test("an arrow of no length has nothing to bend")
    func degenerate() {
        #expect(
            ArrowBending.control(
                from: point(10, 10), to: point(10, 10), handleAt: point(20, 20), symmetric: false,
                unit: 1) == nil)
        #expect(
            ArrowBending.control(
                from: point(10, 10), to: point(11, 10), handleAt: point(20, 20), symmetric: false,
                unit: 1) == nil)
    }

    @Test("dragging an end leaves the control point where it is, so the arc changes")
    func endDragReshapesTheArc() throws {
        let bent = arrow(bend: point(200, 160))
        let shorter = bent.resized(.end, to: point(200, 100), within: image)
        #expect(shorter.end == point(200, 100))
        // The control point has not moved, so the arc is twice as deep for its chord.
        let bend = try #require(shorter.bend)
        #expect(bend == point(200, 160))
        let before = try #require(bent.curve)
        let after = try #require(shorter.curve)
        #expect(before.point(at: 0.5) == point(200, 130))
        #expect(after.point(at: 0.5) == point(162.5, 130))
        // With ⇧ and ⌥ too, and with the tail: the ends are decided as they always were.
        let snapped = bent.resized(.end, to: point(200, 180), within: image, proportional: true)
        #expect(snapped.bend == point(200, 160))
        let centered = bent.resized(.end, to: point(200, 100), within: image, fromCenter: true)
        #expect(centered.bend == point(200, 160))
        let tail = bent.resized(.start, to: point(150, 60), within: image)
        #expect(tail.bend == point(200, 160))
        // A straight arrow stays straight: there is no control point to leave anywhere.
        #expect(arrow(bend: nil).resized(.end, to: point(200, 100), within: image).bend == nil)
    }

    @Test("an end taken past the control point makes a hook, and the head follows the curve")
    func hook() throws {
        let bent = arrow(bend: point(200, 160))
        let hooked = bent.resized(.end, to: point(110, 130), within: image)
        let curve = try #require(hooked.curve)
        // The curve goes past the tip and comes back to it: that is the hook.
        #expect(curve.bounds.maxX > hooked.end.x + 20)
        let figure = try #require(hooked.arrowFigure)
        let head = (tip: figure.head[0], base: figure.shaft.end)
        #expect(head.tip == point(110, 130))
        // It points the way the curve arrives — up and to the left — so its back is down and right.
        #expect(head.base.x > head.tip.x)
        #expect(head.base.y > head.tip.y)
    }

    @Test("moving an arrow moves its control point with it")
    func moving() {
        let bent = arrow(bend: point(200, 160))
        let moved = bent.moved(by: CGSize(width: 20, height: -30), within: image)
        #expect(moved.bend == point(220, 130))
        #expect(moved.start == point(70, 70))
        #expect(moved.end == point(370, 70))
        // It stops at the edge by what is painted, which is the curve, not the chord.
        let far = bent.moved(by: CGSize(width: 0, height: 200), within: image)
        #expect(far.box.maxY <= image.maxY)
        #expect(far.bend != nil)
    }

    @Test("the middle handle bends the arrow through the annotation itself")
    func resizing() {
        let straight = arrow(bend: nil)
        let bent = straight.resized(.bend, to: point(200, 160), within: image)
        #expect(bent.bend == point(200, 160))
        #expect(bent.start == start)
        #expect(bent.end == end)
        // And back again.
        #expect(bent.resized(.bend, to: point(200, 102), within: image).bend == nil)
        // ⇧ through the same call.
        #expect(
            straight.resized(.bend, to: point(300, 160), within: image, proportional: true).bend
                == point(200, 160))
        // ⌥ does nothing to this handle.
        #expect(
            straight.resized(.bend, to: point(300, 160), within: image, fromCenter: true).bend
                == point(300, 160))
    }

    @Test("a line is never bent, not even by its own handle")
    func lineIsNotBent() {
        var line = Annotation(id: 2, kind: .line, start: start, end: end, style: AnnotationStyle())
        #expect(line.resized(.bend, to: point(200, 160), within: image).bend == nil)
        line.bend = point(200, 160)
        #expect(line.curve == nil)
        // An end drag does not keep a value it should not have.
        #expect(line.resized(.end, to: point(200, 100), within: image).bend == nil)
    }
}
