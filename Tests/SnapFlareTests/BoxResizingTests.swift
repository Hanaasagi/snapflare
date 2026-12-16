import CoreGraphics
import Testing

@testable import SnapFlare

/// Changing the size of a box with a handle while ⇧ keeps its proportions and ⌥ keeps its
/// middle (M10.7). The box is the one the drag began with: every step of a drag is worked out
/// from it, so pressing or letting go of a key in the middle of a drag leaves nothing behind.
@Suite("BoxResizing")
struct BoxResizingTests {
    /// 100 × 50 at (100, 100): the proportions are 2 : 1 and the middle is (150, 125).
    private let box = CGRect(x: 100, y: 100, width: 100, height: 50)
    private let image = CGRect(x: 0, y: 0, width: 800, height: 500)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func resized(
        _ handle: AnnotationHandle, to point: CGPoint, proportional: Bool = false,
        fromCenter: Bool = false, within bounds: CGRect? = nil
    ) -> CGRect {
        BoxResizing.resized(
            box, by: handle, to: point, within: bounds ?? image, proportional: proportional,
            fromCenter: fromCenter)
    }

    private func expectRect(
        _ actual: CGRect, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let expected = CGRect(x: x, y: y, width: width, height: height)
        let close =
            abs(actual.minX - x) < 1e-9 && abs(actual.minY - y) < 1e-9
            && abs(actual.width - width) < 1e-9 && abs(actual.height - height) < 1e-9
        #expect(close, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
    }

    // MARK: No key

    @Test("with no key held the box is resized as it always was")
    func plain() {
        for handle in [
            AnnotationHandle.topLeft, .topRight, .bottomRight, .bottomLeft, .top, .right, .bottom,
            .left,
        ] {
            for target in [point(250, 175), point(120, 90), point(60, 300), point(-20, 700)] {
                let corners = AnnotationSpan.resized(box, by: handle, to: target, within: image)
                let expected = CGRect(
                    x: corners.topLeft.x, y: corners.topLeft.y,
                    width: corners.bottomRight.x - corners.topLeft.x,
                    height: corners.bottomRight.y - corners.topLeft.y)
                #expect(resized(handle, to: target) == expected, "\(handle) to \(target)")
            }
        }
    }

    @Test("the handles of a line and of a text are not a box's: the box stays")
    func notBoxHandles() {
        for handle in [AnnotationHandle.start, .end, .textSize] {
            #expect(resized(handle, to: point(300, 300), proportional: true) == box)
            #expect(resized(handle, to: point(300, 300), fromCenter: true) == box)
        }
    }

    // MARK: ⌥, from the middle

    @Test("⌥ on a corner: the middle stays, and the opposite corner goes to the other side of it")
    func centeredCorner() {
        expectRect(resized(.bottomRight, to: point(230, 160), fromCenter: true), 70, 90, 160, 70)
        expectRect(resized(.topLeft, to: point(70, 90), fromCenter: true), 70, 90, 160, 70)
        expectRect(resized(.topRight, to: point(230, 90), fromCenter: true), 70, 90, 160, 70)
        expectRect(resized(.bottomLeft, to: point(70, 160), fromCenter: true), 70, 90, 160, 70)
    }

    @Test("⌥ taken past the middle makes the box that size on the other side: no turning over")
    func centeredPastTheMiddle() {
        expectRect(resized(.bottomRight, to: point(140, 120), fromCenter: true), 140, 120, 20, 10)
    }

    @Test("⌥ keeps the box in the image, as far as the middle has room on each side")
    func centeredLimits() {
        // The middle is 150 from the left edge and 125 from the top: that is the room.
        expectRect(resized(.bottomRight, to: point(900, 600), fromCenter: true), 0, 0, 300, 250)
        // Not shorter than 3 on either side.
        expectRect(resized(.bottomRight, to: point(150, 125), fromCenter: true), 148.5, 123.5, 3, 3)
    }

    @Test("⌥ on an edge: that direction only, from the middle; the other direction is left alone")
    func centeredEdge() {
        expectRect(resized(.right, to: point(230, 999), fromCenter: true), 70, 100, 160, 50)
        expectRect(resized(.left, to: point(70, 0), fromCenter: true), 70, 100, 160, 50)
        expectRect(resized(.top, to: point(999, 80), fromCenter: true), 100, 80, 100, 90)
        expectRect(resized(.bottom, to: point(0, 170), fromCenter: true), 100, 80, 100, 90)
    }

    // MARK: ⇧, in proportion

    @Test(
        "⇧ on a corner: the opposite corner stays, and the box is the size the mouse is along the diagonal"
    )
    func proportionalCorner() {
        // 150 along and 75 down is exactly 1.5 times the box.
        expectRect(
            resized(.bottomRight, to: point(250, 175), proportional: true), 100, 100, 150, 75)
        // Off the diagonal the part of the mouse along it counts: (100, 150) from the corner is
        // 1.4 times the diagonal.
        expectRect(
            resized(.bottomRight, to: point(200, 250), proportional: true), 100, 100, 140, 70)
        // The other corners, with the opposite one staying: half the box from the bottom right.
        expectRect(resized(.topLeft, to: point(150, 125), proportional: true), 150, 125, 50, 25)
        expectRect(resized(.topRight, to: point(150, 125), proportional: true), 100, 125, 50, 25)
        expectRect(resized(.bottomLeft, to: point(150, 125), proportional: true), 150, 100, 50, 25)
    }

    @Test("⇧ keeps the proportions of the box the drag began with, not 1 : 1")
    func proportionalKeepsTheRatio() {
        for target in [point(250, 175), point(333, 140), point(130, 180), point(60, 60)] {
            let result = resized(.bottomRight, to: target, proportional: true)
            #expect(abs(result.width / result.height - 2) < 1e-9, "\(target): \(result)")
        }
    }

    @Test("⇧ taken past the opposite corner turns the box over, in proportion")
    func proportionalTurnsOver() {
        // (-50, -50) from the corner is -0.6 of the diagonal: 60 × 30 on the other side.
        expectRect(resized(.bottomRight, to: point(50, 50), proportional: true), 40, 70, 60, 30)
    }

    @Test("⇧ is not smaller than 3 on the side that is shorter, and does not leave the image")
    func proportionalLimits() {
        // Right at the corner: the short side is 3, and the long side 6.
        expectRect(resized(.bottomRight, to: point(100, 100), proportional: true), 100, 100, 6, 3)
        // 7 times the box is as far as the width goes: 700 from 100 to the edge at 800.
        expectRect(
            resized(.bottomRight, to: point(5000, 5000), proportional: true), 100, 100, 700, 350)
        // Turned over towards the top left, the room is 100 to the left and 100 above: 1 time.
        expectRect(resized(.bottomRight, to: point(-500, -500), proportional: true), 0, 50, 100, 50)
    }

    @Test("⇧ on an edge: the opposite edge stays and the other direction follows, round the middle")
    func proportionalEdge() {
        // 150 wide is 1.5 times the box, so 75 high round the middle at 125.
        expectRect(resized(.right, to: point(250, 0), proportional: true), 100, 87.5, 150, 75)
        expectRect(resized(.left, to: point(50, 0), proportional: true), 50, 87.5, 150, 75)
        // 100 high is twice the box, so 200 wide round the middle at 150.
        expectRect(resized(.bottom, to: point(0, 200), proportional: true), 50, 100, 200, 100)
        expectRect(resized(.top, to: point(0, 50), proportional: true), 50, 50, 200, 100)
    }

    @Test("⇧ on an edge taken past the opposite edge turns it over, in proportion")
    func proportionalEdgeTurnsOver() {
        expectRect(resized(.right, to: point(50, 0), proportional: true), 50, 112.5, 50, 25)
    }

    @Test("⇧ on an edge is kept in the image in the other direction too")
    func proportionalEdgeLimits() {
        // The width could go to 700, but the height round the middle at 125 is at most 250.
        expectRect(resized(.right, to: point(790, 0), proportional: true), 100, 0, 500, 250)
        // And the smallest is 3 on the side that is shorter.
        expectRect(resized(.right, to: point(100, 0), proportional: true), 100, 123.5, 6, 3)
    }

    // MARK: ⇧ and ⌥

    @Test("⇧ and ⌥ together: in proportion, round the middle")
    func both() {
        // (100, 50) from the middle is twice the half diagonal: 200 × 100 round (150, 125).
        expectRect(
            resized(.bottomRight, to: point(250, 175), proportional: true, fromCenter: true), 50,
            75,
            200, 100)
        expectRect(
            resized(.topLeft, to: point(50, 75), proportional: true, fromCenter: true), 50, 75, 200,
            100)
        // An edge: 100 from the middle is a width of 200, so a height of 100.
        expectRect(
            resized(.right, to: point(250, 0), proportional: true, fromCenter: true), 50, 75, 200,
            100)
        expectRect(
            resized(.top, to: point(0, 75), proportional: true, fromCenter: true), 50, 75, 200, 100)
    }

    @Test("⇧ and ⌥ stay inside the image, as far as the middle has room on each side")
    func bothLimits() {
        // The middle has 150 to the left edge and 125 to the top: three times the half diagonal
        // before the width reaches the edge, and five before the height does.
        expectRect(
            resized(.bottomRight, to: point(5000, 5000), proportional: true, fromCenter: true), 0,
            50,
            300, 150)
    }

    @Test("⇧ and ⌥ taken to the middle leave the shortest box there can be, round the middle")
    func bothMinimum() {
        // 2 : 1, so the shorter side is the height, and it is the least a side can be.
        let least = AnnotationSpan.minimum
        for handle in [AnnotationHandle.bottomRight, .topLeft] {
            let taken = resized(handle, to: point(150, 125), proportional: true, fromCenter: true)
            expectRect(taken, 150 - least, 125 - least / 2, 2 * least, least)
        }
    }

    @Test("a drag is worked out from the box it began with: the same point gives the same box")
    func fromTheStart() {
        let target = point(230, 160)
        let first = resized(.bottomRight, to: target, proportional: true, fromCenter: true)
        _ = resized(.bottomRight, to: point(400, 300), proportional: true, fromCenter: true)
        #expect(resized(.bottomRight, to: target, proportional: true, fromCenter: true) == first)
    }
}
