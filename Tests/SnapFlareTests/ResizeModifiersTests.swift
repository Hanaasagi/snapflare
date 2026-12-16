import CoreGraphics
import Testing

@testable import SnapFlare

/// ⇧ and ⌥ while the handle of an annotation is dragged (M10.7), and the handle that gives a text
/// another size. Both are worked out from the annotation the drag began with.
@Suite("ResizeModifiers")
struct ResizeModifiersTests {
    private let image = CGRect(x: 0, y: 0, width: 800, height: 500)

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func length(_ dx: CGFloat, _ dy: CGFloat) -> CGFloat { hypot(dx, dy) }

    private func annotation(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: start, end: end,
            style: AnnotationStyle(color: .red, width: .medium))
    }

    private func expect(
        _ actual: CGPoint, _ x: CGFloat, _ y: CGFloat,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(
            abs(actual.x - x) < 1e-9 && abs(actual.y - y) < 1e-9, "\(actual) is not (\(x), \(y))",
            sourceLocation: sourceLocation)
    }

    // MARK: A box

    @Test("a shape is resized in proportion, or from the middle, through its box")
    func shape() {
        let rectangle = annotation(.rectangle, from: point(100, 100), to: point(200, 150))
        let proportional = rectangle.resized(
            .bottomRight, to: point(250, 175), within: image, proportional: true)
        expect(proportional.start, 100, 100)
        expect(proportional.end, 250, 175)

        let centered = rectangle.resized(
            .bottomRight, to: point(230, 160), within: image, fromCenter: true)
        expect(centered.start, 70, 90)
        expect(centered.end, 230, 160)

        // An ellipse and a spotlight are boxes too.
        for kind in [AnnotationKind.ellipse, .spotlight] {
            let other = annotation(kind, from: point(100, 100), to: point(200, 150)).resized(
                .right, to: point(250, 0), within: image, proportional: true)
            expect(other.start, 100, 87.5)
            expect(other.end, 250, 162.5)
        }
    }

    @Test("with no key held it is the resize there always was, to the digit")
    func noKey() {
        let rectangle = annotation(.rectangle, from: point(10.3, 20.7), to: point(110.9, 60.1))
        for handle in [AnnotationHandle.topLeft, .bottomRight, .top, .left] {
            let plain = rectangle.resized(handle, to: point(77.7, 33.3), within: image)
            let keys = rectangle.resized(
                handle, to: point(77.7, 33.3), within: image, proportional: false,
                fromCenter: false)
            #expect(plain == keys)
        }
    }

    @Test("a region that is resized with a key is no longer the automatic mosaic's")
    func autoRegion() {
        var region = annotation(.region, from: point(100, 100), to: point(200, 150))
        region.isAuto = true
        #expect(
            region.resized(.right, to: point(250, 0), within: image, proportional: true).isAuto
                == false)
        // A handle taken to where it already is leaves it as it was.
        #expect(
            region.resized(.bottomRight, to: point(200, 150), within: image, fromCenter: true)
                .isAuto)
    }

    @Test("a text and a stroke are not resized by a key either")
    func noResize() {
        let text = annotation(.text, from: point(100, 100), to: point(200, 130))
        #expect(
            text.resized(.bottomRight, to: point(300, 300), within: image, proportional: true)
                == text)
        let stroke = Annotation(
            id: 1, kind: .pen, start: point(1, 1), end: point(9, 9),
            points: [point(1, 1), point(9, 9)], style: AnnotationStyle())
        #expect(
            stroke.resized(.bottomRight, to: point(300, 300), within: image, fromCenter: true)
                == stroke)
    }

    // MARK: A line

    @Test("⇧ puts the end on the nearest multiple of 45° from the other end, as long as the drag")
    func lineSnapped() {
        let arrow = annotation(.arrow, from: point(100, 100), to: point(200, 100))
        let level = arrow.resized(.end, to: point(250, 130), within: image, proportional: true)
        let reach = length(150, 30)
        expect(level.start, 100, 100)
        expect(level.end, 100 + reach, 100)

        let diagonal = arrow.resized(.end, to: point(200, 190), within: image, proportional: true)
        let side = length(100, 90) * 0.5.squareRoot()
        expect(diagonal.end, 100 + side, 100 + side)

        // The start is the end that moves, and the other one stays.
        let backwards = arrow.resized(.start, to: point(40, 130), within: image, proportional: true)
        expect(backwards.end, 200, 100)
        expect(backwards.start, 200 - length(160, 30), 100)
    }

    @Test("⌥ moves the other end to the other side of the middle")
    func lineCentered() {
        let line = annotation(.line, from: point(100, 100), to: point(200, 100))
        let result = line.resized(.end, to: point(250, 100), within: image, fromCenter: true)
        // The middle is (150, 100).
        expect(result.end, 250, 100)
        expect(result.start, 50, 100)

        let turned = line.resized(.start, to: point(150, 160), within: image, fromCenter: true)
        expect(turned.start, 150, 160)
        expect(turned.end, 150, 40)
    }

    @Test("⇧ and ⌥ together: the angle is a multiple of 45° from the middle")
    func lineBoth() {
        let line = annotation(.arrow, from: point(100, 100), to: point(200, 100))
        let result = line.resized(
            .end, to: point(250, 130), within: image, proportional: true, fromCenter: true)
        let reach = length(100, 30)
        expect(result.end, 150 + reach, 100)
        expect(result.start, 150 - reach, 100)
    }

    @Test("a line that is resized with a key does not leave the image, either end of it")
    func lineLimits() {
        let line = annotation(.line, from: point(100, 100), to: point(200, 100))
        // From the middle, 150, the other end would be at -490: both go as far as 150 allows.
        let centered = line.resized(.end, to: point(790, 100), within: image, fromCenter: true)
        expect(centered.start, 0, 100)
        expect(centered.end, 300, 100)

        // Snapped to a diagonal at the edge of the image: the line is cut to what fits.
        let corner = annotation(.line, from: point(700, 400), to: point(750, 450))
        let snapped = corner.resized(.end, to: point(900, 700), within: image, proportional: true)
        #expect(snapped.end.x <= image.maxX && snapped.end.y <= image.maxY)
    }

    @Test("a line that is resized with a key is not shorter than a drag has to be")
    func lineStaysLong() {
        let line = annotation(.line, from: point(100, 100), to: point(200, 100))
        let short = line.resized(.end, to: point(100, 100), within: image, proportional: true)
        #expect(abs(hypot(short.end.x - short.start.x, short.end.y - short.start.y) - 3) < 1e-9)
        // From the middle the two ends together are the 3 points.
        let centered = line.resized(.end, to: point(150, 100), within: image, fromCenter: true)
        #expect(
            abs(hypot(centered.end.x - centered.start.x, centered.end.y - centered.start.y) - 3)
                < 1e-9)
        expect(centered.end, 151.5, 100)
        expect(centered.start, 148.5, 100)
    }

    @Test("a line at a key that is not an end of it stays as it is")
    func lineWrongHandle() {
        let line = annotation(.line, from: point(100, 100), to: point(200, 100))
        #expect(line.resized(.topLeft, to: point(0, 0), within: image, proportional: true) == line)
    }

    // MARK: The size of a text

    @Test("the size of a text is the nearest of the eight to what the mouse asks for")
    func nearestSize() {
        #expect(TextSize.nearest(toPoints: 12) == .pt12)
        #expect(TextSize.nearest(toPoints: 0) == .pt12)
        #expect(TextSize.nearest(toPoints: 15.9) == .pt16)
        #expect(TextSize.nearest(toPoints: 21) == .pt24)
        #expect(TextSize.nearest(toPoints: 29) == .pt24)
        #expect(TextSize.nearest(toPoints: 31) == .pt36)
        #expect(TextSize.nearest(toPoints: 50) == .pt48)
        #expect(TextSize.nearest(toPoints: 200) == .pt96)
        // Between two, the smaller.
        #expect(TextSize.nearest(toPoints: 14) == .pt12)
    }

    @Test("the mouse at the corner of the box keeps the size, twice as far is twice the size")
    func textSizeFollowsTheDiagonal() {
        let box = CGRect(x: 10, y: 10, width: 100, height: 30)
        // At the corner of the box, and a little off it, where the handle is: the same size.
        #expect(TextSizeDrag.size(at: point(110, 40), of: box, from: .pt24) == .pt24)
        #expect(TextSizeDrag.size(at: point(114, 44), of: box, from: .pt24) == .pt24)
        // (200, 60) from the top left is twice the diagonal: 48.
        #expect(TextSizeDrag.size(at: point(210, 70), of: box, from: .pt24) == .pt48)
        // Half of it: 12.
        #expect(TextSizeDrag.size(at: point(60, 25), of: box, from: .pt24) == .pt12)
        // Past the top left corner: the smallest. Far away: the largest.
        #expect(TextSizeDrag.size(at: point(-100, -100), of: box, from: .pt24) == .pt12)
        #expect(TextSizeDrag.size(at: point(5000, 5000), of: box, from: .pt24) == .pt96)
        // The size it began with is what the ratio counts from, so a large text goes further.
        #expect(TextSizeDrag.size(at: point(210, 70), of: box, from: .pt48) == .pt96)
    }

    @Test("the size is how far the mouse is along the diagonal, not how far it is from the corner")
    func textSizeIsAlongTheDiagonal() {
        let box = CGRect(x: 10, y: 10, width: 100, height: 30)
        // 100 points from the bottom right corner, at a right angle to the diagonal: no further
        // along it, so the same size, though the mouse is nearly 1.4 times as far from the top
        // left corner as the bottom right corner is.
        #expect(TextSizeDrag.size(at: point(81.265, 135.783), of: box, from: .pt24) == .pt24)
        // As far from the top left corner as the bottom right corner is, but straight up and
        // away from the diagonal: behind the top left corner as far as the diagonal goes, so the
        // smallest.
        #expect(TextSizeDrag.size(at: point(10, -94.4), of: box, from: .pt24) == .pt12)
    }

    @Test("a box with no size has nothing to scale: the size stays")
    func textSizeOfNothing() {
        let nothing = CGRect(x: 10, y: 10, width: 0, height: 0)
        #expect(TextSizeDrag.size(at: point(200, 200), of: nothing, from: .pt36) == .pt36)
    }
}
