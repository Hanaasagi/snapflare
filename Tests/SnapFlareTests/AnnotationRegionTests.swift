import CoreGraphics
import Testing

@testable import SnapFlare

/// The region the automatic mosaic puts on a screenshot (F-103): a box with the picture under it
/// covered, which the user moves, resizes, changes the effect of and deletes like any other
/// annotation. It is the program's own, to be cleared with one button, until the user touches it.
@Suite("AnnotationRegion")
struct AnnotationRegionTests {
    private let image = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 100 × 50 at (10, 10), pixelated strongly.
    private func region(
        id: Annotation.ID = 1, isAuto: Bool = true,
        from start: CGPoint = CGPoint(x: 10, y: 10), to end: CGPoint = CGPoint(x: 110, y: 60)
    ) -> Annotation {
        Annotation(
            id: id, kind: .region, start: start, end: end,
            style: AnnotationStyle(effect: .pixelate, strength: .strong), isAuto: isAuto)
    }

    private let handles: [AnnotationHandle] = [
        .topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left,
    ]

    // MARK: What a region is

    @Test("a region has an effect and a strength, and none of the rest of the style")
    func whatItUses() {
        let kind = AnnotationKind.region
        #expect(kind.usesEffect)
        #expect(!kind.usesColor)
        #expect(!kind.usesWidth)
        #expect(!kind.usesTextSize)
        #expect(!kind.canFill)
        #expect(!kind.hasBackground)
        // It is made of two corners, not of a path.
        #expect(!kind.isStroke)
    }

    @Test("an annotation is the user's, unless the automatic mosaic made it")
    func isAutoIsOffByDefault() {
        let arrow = Annotation(
            id: 1, kind: .arrow, start: .zero, end: point(30, 40), style: AnnotationStyle())
        #expect(!arrow.isAuto)
        #expect(region(isAuto: true) != region(isAuto: false))
    }

    @Test("a region is its box: nothing is painted outside it, and every point inside is on it")
    func box() {
        let region = region()
        #expect(region.box == CGRect(x: 10, y: 10, width: 100, height: 50))
        #expect(region.paintedBounds == region.box)

        #expect(region.distance(to: point(60, 35)) == 0)
        #expect(region.distance(to: point(10, 10)) == 0)
        #expect(region.distance(to: point(120, 35)) == 10)
        #expect(region.isHit(at: point(60, 35), tolerance: 0))
        #expect(!region.isHit(at: point(120, 35), tolerance: 5))
    }

    @Test("the corners may be given in any order")
    func cornersInAnyOrder() {
        let turned = region(from: point(110, 60), to: point(10, 10))
        #expect(turned.box == region().box)
    }

    @Test("a region has the eight handles of a rectangle, in the same order")
    func handlesAreThoseOfARectangle() {
        let rectangle = Annotation(
            id: 2, kind: .rectangle, start: point(10, 10), end: point(110, 60),
            style: AnnotationStyle())
        let region = region().handlePositions
        let expected = rectangle.handlePositions
        #expect(region.count == 8)
        #expect(region.map { $0.handle } == expected.map { $0.handle })
        #expect(region.map { $0.position } == expected.map { $0.position })
    }

    @Test("a region resizes as a rectangle does, from every handle")
    func resizesAsARectangle() {
        let rectangle = Annotation(
            id: 2, kind: .rectangle, start: point(10, 10), end: point(110, 60),
            style: AnnotationStyle())
        let target = point(150, 80)
        for handle in handles {
            let resized = region(isAuto: false).resized(handle, to: target, within: image)
            let expected = rectangle.resized(handle, to: target, within: image)
            #expect(resized.start == expected.start, "\(handle)")
            #expect(resized.end == expected.end, "\(handle)")
            #expect(resized.kind == .region)
        }
    }

    @Test("no drag with a tool makes a region")
    func noToolMakesOne() {
        for constrained in [false, true] {
            let made = AnnotationCreation.make(
                id: 3, kind: .region, style: AnnotationStyle(), from: point(10, 10),
                to: point(90, 60), constrained: constrained, within: image)
            #expect(made == nil, "constrained: \(constrained)")
        }
    }

    // MARK: Whose it is

    @Test("a region the program put in is the user's from the moment it is moved")
    func movingTakesIt() {
        let moved = region().moved(by: CGSize(width: 5, height: 0), within: image)
        #expect(moved.start == point(15, 10))
        #expect(!moved.isAuto)
    }

    @Test("a move that goes nowhere takes nothing: no distance, or a region stopped at the edge")
    func movingNowhereTakesNothing() {
        #expect(region().moved(by: .zero, within: image).isAuto)

        let atTheRight = region(from: point(100, 10), to: point(200, 60))
        let stopped = atTheRight.moved(by: CGSize(width: 30, height: 0), within: image)
        #expect(stopped.start == point(100, 10))
        #expect(stopped.isAuto)
    }

    @Test("putting a region back inside the image takes it only if it had to move")
    func keptTakesItOnlyWhenItMoves() {
        #expect(region().kept(within: image).isAuto)

        let outside = region(from: point(150, 10), to: point(250, 60))
        let kept = outside.kept(within: image)
        #expect(kept.start == point(100, 10))
        #expect(!kept.isAuto)
    }

    @Test("a region the program put in is the user's from the moment it is resized")
    func resizingTakesIt() {
        let resized = region().resized(.right, to: point(150, 35), within: image)
        #expect(resized.end.x == 150)
        #expect(!resized.isAuto)
    }

    @Test("a handle dragged to where it already is changes nothing, and takes nothing")
    func resizingNowhereTakesNothing() {
        for handle in handles {
            let position = region().handlePositions.first { $0.handle == handle }?.position
            let same = region().resized(handle, to: position ?? .zero, within: image)
            #expect(same == region(), "\(handle)")
        }
    }

    @Test("a copy of a region under another identity is the user's, in all else the same")
    func copyIsTheUsers() {
        let original = region(id: 1)
        let copy = original.with(id: 7)
        #expect(copy.id == 7)
        #expect(copy.kind == .region)
        #expect(!copy.isAuto)
        #expect(copy.start == original.start && copy.end == original.end)
        #expect(copy.style == original.style)
    }
}
