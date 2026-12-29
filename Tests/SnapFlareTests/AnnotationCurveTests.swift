import CoreGraphics
import Testing

@testable import SnapFlare

/// Where a bent arrow is, what the mouse hits and what has to be drawn again (M11.11, F-005): the
/// box is the curve's own, the painted box holds the head as well, the hit is along the curve and
/// not along the chord, and a line is untouched by all of it.
@Suite("AnnotationCurve")
struct AnnotationCurveTests {
    private let image = CGRect(x: 0, y: 0, width: 400, height: 200)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func arrow(
        bend: CGPoint?, kind: AnnotationKind = .arrow, width: AnnotationWidth = .medium
    ) -> Annotation {
        var made = Annotation(
            id: 1, kind: kind, start: point(10, 25), end: point(190, 25),
            style: AnnotationStyle(color: .green, width: width))
        made.bend = bend
        return made
    }

    @Test("the box of a bent arrow is its curve's, not the line between its ends")
    func box() {
        let bent = arrow(bend: point(100, 120))
        let box = bent.box
        #expect(box.minX == 10)
        #expect(box.maxX == 190)
        #expect(box.minY == 25)
        // The handle is at 120, the curve reaches halfway: 72.5.
        #expect(abs(box.maxY - 72.5) < 1e-9)
        // A straight one is the two ends, as it always was.
        let straight = arrow(bend: nil).box
        #expect(straight == CGRect(x: 10, y: 25, width: 180, height: 0))
        // A line never bends.
        #expect(arrow(bend: point(100, 120), kind: .line).box == straight)
    }

    @Test("the painted box holds the curve, the head and half the width")
    func paintedBounds() throws {
        let bent = arrow(bend: point(100, 120))
        let painted = bent.paintedBounds
        let head = try #require(bent.arrowHead)
        #expect(painted.minX <= min(bent.start.x, head.first.x, head.second.x) - 2)
        #expect(painted.maxY >= bent.box.maxY + 2)
        #expect(painted.maxX >= head.tip.x + 2)
        // It is larger than the box of the two ends, which is what a straight arrow has.
        #expect(painted.height > arrow(bend: nil).paintedBounds.height)
        // The control point itself is outside what is painted: the curve does not reach it.
        #expect(painted.maxY < 120)
    }

    @Test("the mouse hits the curve, and not the chord it left")
    func hit() {
        let bent = arrow(bend: point(100, 120))
        // On the arc, which is at 72.5 in the middle.
        #expect(bent.isHit(at: point(100, 72.5), tolerance: 0))
        #expect(bent.isHit(at: point(100, 76), tolerance: 2))
        // The chord is 47.5 away from the arc there: not hit with the reach of the mouse.
        #expect(!bent.isHit(at: point(100, 25), tolerance: 6))
        // Half the width to each side, as a straight arrow: a medium line is 4 wide.
        #expect(bent.isHit(at: point(100, 74.4), tolerance: 0))
        #expect(!bent.isHit(at: point(100, 74.6), tolerance: 0))
        // A thin line is harder to hit.
        let thin = arrow(bend: point(100, 120), width: .thin)
        #expect(thin.isHit(at: point(100, 73.4), tolerance: 0))
        #expect(!thin.isHit(at: point(100, 73.6), tolerance: 0))
    }

    @Test("the head is hit where the shaft is not, and the tip is the tip")
    func hitHead() throws {
        let bent = arrow(bend: point(100, 120))
        let head = try #require(bent.arrowHead)
        let inside = point(
            (head.tip.x + head.first.x + head.second.x) / 3,
            (head.tip.y + head.first.y + head.second.y) / 3)
        #expect(bent.isHit(at: inside, tolerance: 0))
        #expect(bent.isHit(at: head.tip, tolerance: 0))
        // Further along the direction of arrival there is nothing.
        let beyond = point(head.tip.x + 12, head.tip.y - 4)
        #expect(!bent.isHit(at: beyond, tolerance: 2))
    }

    @Test("a line with a control point is hit and boxed as the straight line it is")
    func lineUnchanged() {
        let withValue = arrow(bend: point(100, 120), kind: .line)
        let plain = arrow(bend: nil, kind: .line)
        #expect(withValue.box == plain.box)
        #expect(withValue.paintedBounds == plain.paintedBounds)
        #expect(withValue.arrowHead == nil)
        #expect(withValue.arrowTrim == nil)
        for p in [point(100, 25), point(100, 72.5), point(50, 25), point(10, 25)] {
            #expect(withValue.isHit(at: p, tolerance: 6) == plain.isHit(at: p, tolerance: 6))
        }
    }

    @Test("what has to be drawn again holds the old curve and the new one")
    func redraw() {
        let before = arrow(bend: point(100, 60))
        let after = arrow(bend: point(100, 140))
        let region = AnnotationRedraw.region(from: before, to: after)
        #expect(!region.isNull)
        #expect(!region.isInfinite)
        #expect(region.contains(before.paintedBounds))
        #expect(region.contains(after.paintedBounds))
        // Bending a straight arrow, and straightening it again, are the same kind of change.
        let straight = arrow(bend: nil)
        #expect(AnnotationRedraw.region(from: straight, to: after).contains(after.paintedBounds))
        #expect(AnnotationRedraw.region(from: after, to: straight).contains(after.paintedBounds))
        // Nothing changed is nothing to draw.
        #expect(AnnotationRedraw.region(from: before, to: before).isNull)
    }

    @Test("a bent arrow is drawn where its arc is, even when the chord is outside the clip")
    func culling() throws {
        let shot = Shot(
            image: TestImages.flat(width: 200, height: 100, red: 1, green: 1, blue: 1), scale: 1)
        let context = try #require(
            CGContext(
                data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(shot.image, in: CGRect(x: 0, y: 0, width: 200, height: 100))
        context.translateBy(x: 0, y: 100)
        context.scaleBy(x: 1, y: -1)
        // A window that the chord (y = 25) is nowhere near, but the arc (y = 72.5) goes through.
        context.clip(to: CGRect(x: 90, y: 60, width: 20, height: 20))
        Renderer.draw(
            [arrow(bend: point(100, 120))], in: context, mosaics: MosaicEffects(shot: shot))
        let picture = RenderedImage(try #require(context.makeImage()))
        var painted = 0
        for column in 90..<110 {
            for row in 60..<80 {
                let pixel = picture.pixel(column: column, row: row)
                if !pixel.isWhite { painted += 1 }
            }
        }
        #expect(painted > 0)
    }
}
