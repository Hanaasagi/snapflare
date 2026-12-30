import CoreGraphics
import Testing

@testable import SnapFlare

/// The spotlight (F-005, M10.1): a box that is left as it is while the rest of the picture is
/// darkened. Here are what the kind has, how it is made, where it is, what the mouse hits and
/// takes hold of, how it changes, and what of the picture is drawn again when it does. How it is
/// drawn is in `RendererSpotlightTests`.
@Suite("AnnotationSpotlight")
struct AnnotationSpotlightTests {
    private let bounds = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 100 × 50 at (10, 10).
    private func spotlight(
        from start: CGPoint? = nil, to end: CGPoint? = nil, dim: SpotlightDim = .medium
    ) -> Annotation {
        Annotation(
            id: 1, kind: .spotlight, start: start ?? point(10, 10), end: end ?? point(110, 60),
            style: AnnotationStyle(dim: dim))
    }

    private func make(
        from start: CGPoint, to end: CGPoint, constrained: Bool = false,
        kind: AnnotationKind = .spotlight
    ) -> Annotation? {
        AnnotationCreation.make(
            id: 1, kind: kind, style: AnnotationStyle(), from: start, to: end,
            constrained: constrained, within: bounds)
    }

    // MARK: The kind and its dim

    @Test("a spotlight has a dim and nothing else of the style")
    func whatASpotlightUses() {
        let kind = AnnotationKind.spotlight
        #expect(kind.usesDim)
        #expect(!kind.usesColor && !kind.usesWidth && !kind.canFill && !kind.hasBackground)
        #expect(!kind.usesEffect && !kind.usesTextSize && !kind.isStroke)
        #expect(kind.rawValue == "spotlight")
        #expect(AnnotationKind.allCases.filter(\.usesDim) == [.spotlight])
    }

    @Test("the dim is a black layer of 10 to 90 percent, and the three words of old are 35, 55, 75")
    func dims() {
        #expect(SpotlightDim.range == 10...90)
        #expect(SpotlightDim.presets == [.weak, .medium, .strong])
        #expect(SpotlightDim.presets.map(\.percent) == [35, 55, 75])
        #expect(SpotlightDim.presets.map(\.opacity) == [0.35, 0.55, 0.75])
        #expect(SpotlightDim(percent: 10).opacity == 0.1)
        #expect(SpotlightDim(percent: 90).opacity == 0.9)
    }

    @Test("a dim outside the range is the nearest end of it")
    func clampingTheDim() {
        #expect(SpotlightDim(percent: 0).percent == 10)
        #expect(SpotlightDim(percent: -4).percent == 10)
        #expect(SpotlightDim(percent: 9).percent == 10)
        #expect(SpotlightDim(percent: 91).percent == 90)
        #expect(SpotlightDim(percent: 1000).percent == 90)
        #expect(SpotlightDim(percent: 62).percent == 62)
    }

    @Test("the corners of the hole are 6 points round, or half the short side of a small box")
    func corners() {
        #expect(SpotlightLook.cornerRadius == 6)
        #expect(SpotlightLook.cornerRadius(for: CGRect(x: 0, y: 0, width: 100, height: 50)) == 6)
        #expect(SpotlightLook.cornerRadius(for: CGRect(x: 0, y: 0, width: 12, height: 80)) == 6)
        #expect(SpotlightLook.cornerRadius(for: CGRect(x: 0, y: 0, width: 80, height: 8)) == 4)
        #expect(SpotlightLook.cornerRadius(for: CGRect(x: 0, y: 0, width: 3, height: 3)) == 1.5)
    }

    @Test("a new style dims by the medium step, and another dim is another style")
    func defaultDim() {
        #expect(AnnotationStyle().dim == .medium)
        #expect(AnnotationStyle(dim: .strong) != AnnotationStyle())
        #expect(spotlight(dim: .weak) != spotlight(dim: .strong))
        #expect(spotlight(dim: .weak).with(id: 9).style.dim == .weak)
    }

    // MARK: Making it

    @Test("a drag in any direction makes a box, with its corners at the top left and bottom right")
    func drag() throws {
        let corners = [
            (point(10, 10), point(110, 60)), (point(110, 60), point(10, 10)),
            (point(110, 10), point(10, 60)), (point(10, 60), point(110, 10)),
        ]
        for (from, to) in corners {
            let made = try #require(make(from: from, to: to))
            #expect(made.kind == .spotlight)
            #expect(made.start == point(10, 10) && made.end == point(110, 60), "\(from) \(to)")
        }
    }

    @Test("it is made as a rectangle is: a click makes nothing, and a thin drag a box of three")
    func click() throws {
        #expect(make(from: point(50, 50), to: point(52, 52)) == nil)
        #expect(make(from: point(50, 50), to: point(50, 50)) == nil)
        let thin = try #require(make(from: point(50, 50), to: point(150, 50)))
        #expect(thin.box == CGRect(x: 50, y: 50, width: 100, height: 3))
        // The same as the rectangle, in every case.
        for end in [point(52, 52), point(150, 51), point(53, 90)] {
            let rectangle = make(from: point(50, 50), to: end, kind: .rectangle)
            #expect((make(from: point(50, 50), to: end) == nil) == (rectangle == nil), "\(end)")
        }
    }

    @Test("with shift it is a square, as large as the drag and the image leave room for")
    func square() throws {
        let made = try #require(make(from: point(50, 40), to: point(150, 60), constrained: true))
        // 100 across and 20 down: the side would be 100, and the image has 60 points below.
        #expect(made.box == CGRect(x: 50, y: 40, width: 60, height: 60))
    }

    @Test("it is kept inside the image")
    func clamped() throws {
        let made = try #require(make(from: point(-30, -30), to: point(300, 300)))
        #expect(made.box == CGRect(x: 0, y: 0, width: 200, height: 100))
    }

    // MARK: Where it is, and what the mouse hits

    @Test("it has no line: what it paints is its box, whatever width the style has")
    func noLine() {
        for width in AnnotationWidth.allCases {
            var annotation = spotlight()
            annotation.style.width = width
            #expect(annotation.lineWidth == 0, "\(width)")
            #expect(annotation.paintedBounds == annotation.box, "\(width)")
        }
        #expect(spotlight().box == CGRect(x: 10, y: 10, width: 100, height: 50))
        #expect(spotlight().arrowFigure == nil)
    }

    @Test("it is hit on its edge, inside it and outside it, and not in the middle or further off")
    func hitting() {
        let box = spotlight()
        #expect(box.distance(to: point(10, 35)) == 0)
        #expect(box.isHit(at: point(14, 35), tolerance: 6))
        #expect(box.isHit(at: point(5, 35), tolerance: 6))
        #expect(!box.isHit(at: point(60, 35), tolerance: 6))
        #expect(!box.isHit(at: point(-20, 35), tolerance: 6))
        // The distance is to the edge, and the edge has no width: the middle is 25 from the
        // nearest edges, and a point 4 inside the edge is 4 from it.
        #expect(box.distance(to: point(60, 35)) == 25)
        #expect(box.distance(to: point(14, 35)) == 4)
        #expect(box.distance(to: point(5, 35)) == 5)
        // A filled style does not make it solid: it has no fill.
        var filled = box
        filled.style.isFilled = true
        #expect(!filled.isHit(at: point(60, 35), tolerance: 6))
    }

    // MARK: Changing it

    @Test("it moves as a box does, and stops at the edge of the image")
    func moving() {
        let moved = spotlight().moved(by: CGSize(width: 30, height: 20), within: bounds)
        #expect(moved.start == point(40, 30) && moved.end == point(140, 80))
        let stopped = spotlight().moved(by: CGSize(width: 500, height: 500), within: bounds)
        #expect(stopped.start == point(100, 50) && stopped.end == point(200, 100))
        #expect(stopped.style == spotlight().style)
    }

    @Test("a corner moves two edges and a side one, and past the opposite edge it turns over")
    func resizing() {
        let corner = spotlight().resized(.bottomRight, to: point(150, 90), within: bounds)
        #expect(corner.start == point(10, 10) && corner.end == point(150, 90))
        let side = spotlight().resized(.left, to: point(40, 999), within: bounds)
        #expect(side.start == point(40, 10) && side.end == point(110, 60))
        let over = spotlight().resized(.right, to: point(5, 35), within: bounds)
        #expect(over.start == point(5, 10) && over.end == point(10, 60))
        // Never thinner than three points.
        let thin = spotlight().resized(.right, to: point(11, 35), within: bounds)
        #expect(thin.box.width == 3)
        // The handles of a line do nothing to a box.
        #expect(spotlight().resized(.end, to: point(150, 90), within: bounds) == spotlight())
    }

    // MARK: What is drawn again

    @Test("the first spotlight that is drawn, and the last that goes, change all of the picture")
    func firstAndLast() {
        let everything = CGRect(x: 0, y: 0, width: 100_000, height: 100_000)
        let box = spotlight()
        #expect(AnnotationRedraw.region(from: nil, to: box).contains(everything))
        #expect(AnnotationRedraw.region(from: box, to: nil).contains(everything))
    }

    @Test(
        "the canvas draws itself all over again when a spotlight begins or ends, and not as it grows"
    )
    @MainActor
    func canvasRegion() throws {
        let canvas = CGRect(origin: .zero, size: bounds.size)
            .offsetBy(dx: EditorGeometry.canvasPadding, dy: EditorGeometry.canvasPadding)
        let box = spotlight()
        let begins = try #require(
            EditorCanvasView.dirtyRect(from: nil, to: box, magnification: 1))
        #expect(begins.contains(canvas))
        let ends = try #require(EditorCanvasView.dirtyRect(from: box, to: nil, magnification: 1))
        #expect(ends.contains(canvas))

        var grown = box
        grown.end = point(150, 80)
        let grows = try #require(
            EditorCanvasView.dirtyRect(from: box, to: grown, magnification: 1))
        #expect(!grows.contains(canvas))
        let padding = EditorGeometry.canvasPadding
        let both = box.paintedBounds.union(grown.paintedBounds)
        #expect(grows.contains(both.offsetBy(dx: padding, dy: padding)))
    }

    @Test("a spotlight that moves or grows changes where it was and where it is, and no more")
    func moves() {
        let old = spotlight()
        var new = old
        new.end = point(150, 80)
        #expect(
            AnnotationRedraw.region(from: old, to: new)
                == old.paintedBounds.union(new.paintedBounds))
        #expect(AnnotationRedraw.region(from: old, to: old).isNull)
    }

    @Test("the others change their own box only, and nothing is nothing")
    func others() {
        let rectangle = Annotation(
            id: 2, kind: .rectangle, start: point(10, 10), end: point(60, 40),
            style: AnnotationStyle())
        #expect(AnnotationRedraw.region(from: nil, to: rectangle) == rectangle.paintedBounds)
        #expect(AnnotationRedraw.region(from: rectangle, to: nil) == rectangle.paintedBounds)
        let line = Annotation(
            id: 3, kind: .line, start: point(10, 10), end: point(60, 40), style: AnnotationStyle())
        #expect(AnnotationRedraw.region(from: nil, to: line) == line.paintedBounds)
        #expect(AnnotationRedraw.region(from: nil, to: nil).isNull)
    }
}
