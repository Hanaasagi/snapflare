import CoreGraphics
import Testing

@testable import SnapFlare

/// The figure of an arrow (M11.12, F-005): one place works out the shaft, the head, the paths, the
/// box and the hit for either style. The stroked one is what an arrow always was; the tapered one
/// is a band that grows from a thin tail to a wide neck, with a head whose back is cut in.
@Suite("ArrowFigure")
struct ArrowFigureTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func figure(
        from start: CGPoint = CGPoint(x: 0, y: 0), to end: CGPoint = CGPoint(x: 200, y: 0),
        control: CGPoint? = nil, width: CGFloat = 4, style: ArrowStyle = .tapered
    ) throws -> ArrowFigure {
        try #require(
            ArrowFigure(start: start, control: control, end: end, lineWidth: width, style: style))
    }

    @Test("the tapered numbers are the reference proportions for our three widths")
    func metrics() {
        let expected: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (2, 22, 22, 3, 0.5), (4, 26, 30, 5.6, 1), (8, 52, 60, 11.2, 2),
        ]
        for (width, length, headWidth, neck, tail) in expected {
            let taper = ArrowFigure.Taper.metrics(lineWidth: width, span: 400)
            #expect(abs(taper.headLength - length) < 1e-9, "\(width)")
            #expect(abs(taper.headWidth - headWidth) < 1e-9, "\(width)")
            #expect(abs(taper.neckHalf - neck) < 1e-9, "\(width)")
            #expect(abs(taper.tailHalf - tail) < 1e-9, "\(width)")
            #expect(abs(taper.indent - length * 0.14) < 1e-9, "\(width)")
            #expect(abs(taper.neckDistance - length * 0.86) < 1e-9, "\(width)")
        }
    }

    @Test("an arrow shorter than the head shrinks the whole set of numbers together")
    func shortArrow() {
        let full = ArrowFigure.Taper.metrics(lineWidth: 4, span: 400)
        let small = ArrowFigure.Taper.metrics(lineWidth: 4, span: 13)
        #expect(abs(small.headLength - 13) < 1e-9)
        #expect(abs(small.headWidth / full.headWidth - 0.5) < 1e-9)
        #expect(abs(small.neckHalf / full.neckHalf - 0.5) < 1e-9)
        #expect(abs(small.tailHalf / full.tailHalf - 0.5) < 1e-9)
        // A span of no length keeps the full numbers: there is no arrow to shrink.
        #expect(ArrowFigure.Taper.metrics(lineWidth: 4, span: 0) == full)
    }

    @Test("the tapered head is five points with its back cut in towards the tip")
    func headShape() throws {
        let f = try figure()
        #expect(f.head.count == 5)
        #expect(f.head[0] == point(200, 0))
        // The back corners are 26 from the tip and 15 to each side; the neck is 22.36 from the tip
        // and 5.6 to each side, so it is nearer the tip: that is the notch.
        #expect(abs(f.head[1].x - 174) < 1e-6)
        #expect(abs(f.head[1].y - 15) < 1e-6)
        #expect(abs(f.head[4].y + 15) < 1e-6)
        #expect(abs(f.head[2].x - 177.64) < 1e-6)
        #expect(abs(f.head[2].y - 5.6) < 1e-6)
        #expect(f.head[2].x > f.head[1].x)
        // The stroked head is the triangle it always was: 22 long for a medium line.
        let stroked = try figure(style: .stroked)
        #expect(stroked.head.count == 3)
        #expect(abs(stroked.head[0].x - stroked.shaft.end.x - 22) < 1e-6)
    }

    @Test("the band ends exactly on the two neck points, so there is no seam")
    func bandMeetsHead() throws {
        for control in [nil, point(100, 120), point(260, 90)] {
            let f = try figure(control: control)
            let outline = f.outline
            // The neck points are in the outline, and each once.
            for neck in [f.head[2], f.head[3]] {
                let matches = outline.filter {
                    abs($0.x - neck.x) < 1e-9 && abs($0.y - neck.y) < 1e-9
                }
                #expect(matches.count == 1, "\(String(describing: control))")
            }
            // The shaft ends at the middle of the neck.
            let middle = CGPoint(
                x: (f.head[2].x + f.head[3].x) / 2, y: (f.head[2].y + f.head[3].y) / 2)
            #expect(abs(f.shaft.end.x - middle.x) < 1e-6)
            #expect(abs(f.shaft.end.y - middle.y) < 1e-6)
        }
    }

    @Test("the band grows from the tail to the neck")
    func bandWidth() throws {
        let f = try figure()
        #expect(abs(f.halfWidth(at: 0) - 1) < 1e-9)
        #expect(abs(f.halfWidth(at: 1) - 5.6) < 1e-9)
        #expect(abs(f.halfWidth(at: 0.5) - 3.3) < 1e-9)
        // A stroked shaft is the same width all along, and is stroked rather than filled.
        let stroked = try figure(style: .stroked)
        #expect(stroked.halfWidth(at: 0) == stroked.halfWidth(at: 1))
        #expect(stroked.strokeWidth == 4)
        #expect(f.strokeWidth == 0)
    }

    @Test("the hit is the band and the head, and the notch is not part of it")
    func hit() throws {
        let f = try figure()
        // On the axis: the band, then the head up to the neck.
        #expect(f.distance(to: point(100, 0)) == 0)
        #expect(f.distance(to: point(190, 0)) == 0)
        // The notch is off the axis, behind the neck line at 177.64 and beside the band: a point
        // there is outside, while the same height nearer the tip is inside. That is the concavity.
        let notch = f.distance(to: point(176, 8))
        #expect(notch > 0.5)
        #expect(notch < 1)
        #expect(f.distance(to: point(179, 8)) == 0)
        // Across the band halfway along it, where it is 3.3 wide.
        #expect(f.distance(to: point(100, 3)) == 0)
        #expect(f.distance(to: point(100, 5)) > 0)
        // Far away.
        #expect(f.distance(to: point(100, 60)) > 50)
        // The wide back corners are painted, just inside the slanted edge.
        #expect(f.distance(to: point(174.5, 14)) == 0)
        #expect(f.distance(to: point(175, 12)) > 0)
    }

    @Test("the box holds the band and the head, bent as well as straight")
    func bounds() throws {
        let straight = try figure()
        #expect(straight.bounds.minX <= 0)
        #expect(straight.bounds.maxX >= 200)
        #expect(straight.bounds.maxY >= 15)
        let bent = try figure(control: point(100, 120))
        #expect(bent.bounds.maxY >= 60)
        #expect(bent.bounds.maxX >= bent.head[0].x)
        #expect(bent.bounds.minY <= bent.head[0].y)
        #expect(bent.bounds.maxY >= bent.head[0].y)
        // A stroked arrow keeps half its line round the curve and the head.
        let stroked = try figure(style: .stroked)
        #expect(stroked.bounds.maxY >= stroked.curve.bounds.maxY + 2)
    }

    @Test("an arrow of no length has no figure, in either style")
    func noLength() {
        for style in ArrowStyle.allCases {
            #expect(
                ArrowFigure(
                    start: point(5, 5), control: nil, end: point(5, 5), lineWidth: 4, style: style)
                    == nil)
        }
    }

    @Test("only an arrow has a figure, and it takes the style of the annotation")
    func annotationFigure() throws {
        var arrow = Annotation(
            id: 1, kind: .arrow, start: point(0, 0), end: point(200, 0), style: AnnotationStyle())
        #expect(try #require(arrow.arrowFigure).style == .stroked)
        arrow.style.arrowStyle = .tapered
        #expect(try #require(arrow.arrowFigure).style == .tapered)
        arrow.bend = point(100, 120)
        #expect(try #require(arrow.arrowFigure).curve.control == point(100, 120))
        let line = Annotation(
            id: 2, kind: .line, start: point(0, 0), end: point(200, 0), style: arrow.style)
        #expect(line.arrowFigure == nil)
    }
}
