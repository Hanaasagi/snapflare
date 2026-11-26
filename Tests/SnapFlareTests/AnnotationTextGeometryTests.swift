import CoreGraphics
import Testing

@testable import SnapFlare

/// Where a text is, what the mouse hits of it and how it moves (F-005, M3.2b). The box of a text
/// is its `start` and `end`: they are measured from the words when those change, so none of this
/// needs a font, and the tests below give boxes by hand.
@Suite("AnnotationTextGeometry")
struct AnnotationTextGeometryTests {
    private let image = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A text with a box of 60 × 30 at (10, 10).
    private func note(
        from start: CGPoint? = nil, to end: CGPoint? = nil, width: AnnotationWidth = .medium,
        filled: Bool = false
    ) -> Annotation {
        Annotation(
            id: 5, kind: .text, start: start ?? point(10, 10), end: end ?? point(70, 40),
            text: "Hello", style: AnnotationStyle(color: .red, width: width, isFilled: filled))
    }

    private func expectDistance(
        _ annotation: Annotation, _ x: CGFloat, _ y: CGFloat, is expected: CGFloat
    ) {
        let distance = annotation.distance(to: point(x, y))
        #expect(
            abs(distance - expected) < 1e-9, "(\(x), \(y)) is \(distance) away, not \(expected)")
    }

    // MARK: Box

    @Test("the box of a text is the rectangle from its start to its end")
    func box() {
        #expect(note().box == CGRect(x: 10, y: 10, width: 60, height: 30))
    }

    @Test("what is painted of a text is its box, whatever the size, and not a point more")
    func paintedBounds() {
        for width in AnnotationWidth.allCases {
            for filled in [false, true] {
                let text = note(width: width, filled: filled)
                #expect(text.paintedBounds == text.box, "\(width) \(filled)")
            }
        }
    }

    // MARK: Hitting

    @Test("the mouse is on a text anywhere in its box, with the background or without it")
    func hitInside() {
        for filled in [false, true] {
            let text = note(filled: filled)
            expectDistance(text, 40, 25, is: 0)
            expectDistance(text, 11, 11, is: 0)
            expectDistance(text, 10, 10, is: 0)
            expectDistance(text, 70, 40, is: 0)
        }
    }

    @Test("outside the box it is the distance to the box, and the reach of the mouse comes after")
    func hitOutside() {
        let text = note()
        expectDistance(text, 76, 25, is: 6)
        expectDistance(text, 40, 3, is: 7)
        expectDistance(text, 74, 44, is: hypot(4, 4))
        #expect(text.isHit(at: point(76, 25), tolerance: 6))
        #expect(!text.isHit(at: point(76.5, 25), tolerance: 6))
    }

    @Test("a text has no handles")
    func noHandles() {
        let text = note()
        #expect(text.handlePositions.isEmpty)
        #expect(text.handle(at: point(10, 10), radius: 1000) == nil)
        #expect(text.handle(at: point(70, 40), radius: 1000) == nil)
    }

    // MARK: Moving and resizing

    @Test("a text moves by what the mouse moved, the words and the look with it")
    func move() {
        let moved = note(filled: true).moved(by: CGSize(width: 20, height: 10), within: image)
        #expect(moved.start == point(30, 20))
        #expect(moved.end == point(90, 50))
        #expect(moved.text == "Hello")
        #expect(moved.style == note(filled: true).style)
        #expect(moved.id == 5)
    }

    @Test("moving a text keeps its top left corner in the image; the box may hang past the edge")
    func moveStopsAtTheEdge() {
        let moved = note().moved(by: CGSize(width: 500, height: 500), within: image)
        #expect(moved.start == point(200, 100))
        #expect(moved.box.size == CGSize(width: 60, height: 30))
        #expect(moved.end == point(260, 130))

        let back = note().moved(by: CGSize(width: -500, height: -500), within: image)
        #expect(back.start == point(0, 0))
        #expect(back.box.size == CGSize(width: 60, height: 30))
    }

    @Test("a text wider or taller than the image keeps its corner; only the corner is clamped")
    func moveWhenLargerThanTheImage() {
        let wide = note(from: point(30, 10), to: point(330, 40))
        #expect(wide.moved(by: .zero, within: image).start == point(30, 10))
        #expect(wide.moved(by: CGSize(width: 50, height: 0), within: image).start == point(80, 10))
        #expect(wide.moved(by: CGSize(width: -50, height: 0), within: image).start == point(0, 10))

        let tall = note(from: point(10, 20), to: point(70, 160))
        #expect(tall.moved(by: .zero, within: image).start == point(10, 20))
        #expect(tall.moved(by: CGSize(width: 0, height: 30), within: image).start == point(10, 50))
        #expect(
            tall.moved(by: CGSize(width: 0, height: 500), within: image).start == point(10, 100))
    }

    @Test("keeping a text only pulls its top left corner in; hanging past the edge is left alone")
    func kept() {
        let inside = note()
        #expect(inside.kept(within: image) == inside)

        let pastRight = note(from: point(170, 10), to: point(230, 40))
        #expect(pastRight.kept(within: image) == pastRight)

        let pastBottom = note(from: point(10, 90), to: point(70, 120))
        #expect(pastBottom.kept(within: image) == pastBottom)

        let pastLeft = note(from: point(-5, -8), to: point(55, 22))
        #expect(pastLeft.kept(within: image).start == point(0, 0))
        #expect(pastLeft.kept(within: image).box.size == CGSize(width: 60, height: 30))
    }

    @Test("a text cannot be resized: whatever handle is pulled, it stays as it is")
    func resize() {
        let text = note()
        let handles: [AnnotationHandle] = [
            .topLeft, .topRight, .bottomRight, .bottomLeft, .top, .right, .bottom, .left, .start,
            .end,
        ]
        for handle in handles {
            #expect(text.resized(handle, to: point(150, 80), within: image) == text, "\(handle)")
        }
    }

    // MARK: Drawing it and redrawing it

    @Test("a drag with a text tool makes nothing: a text is made by typing")
    func dragMakesNothing() {
        let made = AnnotationCreation.make(
            id: 1, kind: .text, style: AnnotationStyle(), from: point(10, 10), to: point(90, 60),
            constrained: false, within: image)
        #expect(made == nil)
        let squared = AnnotationCreation.make(
            id: 1, kind: .text, style: AnnotationStyle(), from: point(10, 10), to: point(90, 60),
            constrained: true, within: image)
        #expect(squared == nil)
    }

    @Test("when a text appears, grows or goes, what is drawn again is its box, and both boxes")
    func redraw() {
        let small = note()
        let grown = note(to: point(120, 40))
        #expect(AnnotationRedraw.region(from: nil, to: small) == small.box)
        #expect(AnnotationRedraw.region(from: small, to: nil) == small.box)
        #expect(AnnotationRedraw.region(from: small, to: grown) == small.box.union(grown.box))
        #expect(AnnotationRedraw.region(from: small, to: small).isNull)
    }
}
