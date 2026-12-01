import CoreGraphics
import Testing

@testable import SnapFlare

/// Which of the rectangles the automatic mosaic found still need a region (F-103): not the ones
/// that mosaics of the user cover already.
@Suite("RegionCoverage")
struct RegionCoverageTests {
    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// 100 × 20 at (50, 50): the size of a line of text of a phone number.
    private var line: CGRect { rect(50, 50, 100, 20) }

    private func region(_ box: CGRect, id: Annotation.ID = 1) -> Annotation {
        Annotation(
            id: id, kind: .region, start: box.origin, end: CGPoint(x: box.maxX, y: box.maxY),
            style: AnnotationStyle(), isAuto: false)
    }

    /// A level stroke of the brush of a mosaic from `startX` to `endX`, `y` down.
    private func mosaic(from startX: CGFloat, to endX: CGFloat, y: CGFloat) -> Annotation {
        let points = stride(from: startX, through: endX, by: 5).map { CGPoint(x: $0, y: y) }
        return Annotation(
            id: 2, kind: .mosaic, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points, style: AnnotationStyle(width: .medium))
    }

    private func shape(_ kind: AnnotationKind, over box: CGRect) -> Annotation {
        Annotation(
            id: 3, kind: kind, start: box.origin, end: CGPoint(x: box.maxX, y: box.maxY),
            style: AnnotationStyle(color: .red, isFilled: true))
    }

    private func uncovered(_ found: [CGRect], by annotations: [Annotation]) -> [CGRect] {
        RegionCoverage.uncovered(found, by: annotations)
    }

    // MARK: What is kept

    @Test("with nothing on the picture every rectangle is kept, in the order it came")
    func nothingCovers() {
        let found = [rect(10, 10, 80, 20), rect(10, 50, 100, 20), rect(200, 30, 40, 20)]
        #expect(uncovered(found, by: []) == found)
    }

    @Test("an arrow, a rectangle, an ellipse, a pen line and a text do not cover anything")
    func onlyMosaicsCover() {
        let over = line.insetBy(dx: -10, dy: -10)
        let annotations = [
            shape(.rectangle, over: over), shape(.ellipse, over: over),
            Annotation(
                id: 4, kind: .arrow, start: CGPoint(x: 40, y: 60), end: CGPoint(x: 160, y: 60),
                style: AnnotationStyle()),
            Annotation(
                id: 5, kind: .pen, start: CGPoint(x: 40, y: 60), end: CGPoint(x: 160, y: 60),
                points: [CGPoint(x: 40, y: 60), CGPoint(x: 160, y: 60)], style: AnnotationStyle()),
            shape(.text, over: over),
        ]
        #expect(uncovered([line], by: annotations) == [line])
    }

    @Test("a rectangle with no area is not worth a region")
    func emptyRectangles() {
        let found = [rect(10, 10, 0, 20), rect(10, 10, 50, 0), line]
        #expect(uncovered(found, by: []) == [line])
    }

    // MARK: What a region covers

    @Test("a region over nine tenths of a rectangle covers it, and one over seven tenths does not")
    func regionShare() {
        let nine = region(rect(50, 50, 90, 20))
        let seven = region(rect(50, 50, 70, 20))
        #expect(uncovered([line], by: [nine]).isEmpty)
        #expect(uncovered([line], by: [seven]) == [line])
    }

    @Test("the share is of the area: a region over the full width and half the height is half")
    func regionShareIsOfTheArea() {
        // From y = 40 to y = 60 is the upper half of the line, which is from y = 50 to y = 70.
        let upperHalf = region(rect(40, 40, 120, 20))
        #expect(uncovered([line], by: [upperHalf]) == [line])
        // From y = 40 to y = 68 is nine tenths of it.
        let most = region(rect(40, 40, 120, 28))
        #expect(uncovered([line], by: [most]).isEmpty)
    }

    @Test("a region that is somewhere else covers nothing")
    func faraway() {
        #expect(uncovered([line], by: [region(rect(300, 300, 100, 20))]) == [line])
    }

    @Test("regions together cover what none of them covers alone")
    func regionsTogether() {
        let left = region(rect(50, 50, 55, 20), id: 1)
        let right = region(rect(105, 50, 45, 20), id: 2)
        #expect(uncovered([line], by: [left]) == [line])
        #expect(uncovered([line], by: [left, right]).isEmpty)
    }

    // MARK: What a stroke of a mosaic covers

    @Test("a mosaic that goes over a line of text covers it")
    func strokeOverTheLine() {
        // The brush is 28 points wide, from y = 46 to y = 74 round the middle of the line.
        #expect(uncovered([line], by: [mosaic(from: 40, to: 160, y: 60)]).isEmpty)
    }

    @Test("a mosaic that goes along the edge of the line, or over a third of it, does not")
    func strokeBesideTheLine() {
        // The brush reaches down to y = 54 only: a fifth of the height of the line.
        #expect(uncovered([line], by: [mosaic(from: 40, to: 160, y: 40)]) == [line])
        // The right height, but only the first third of the width: the round end of the stroke
        // reaches 14 points past x = 70.
        #expect(uncovered([line], by: [mosaic(from: 40, to: 70, y: 60)]) == [line])
    }

    // MARK: Rectangles that cover each other

    @Test("of two rectangles that are on top of each other only the first is kept")
    func rectanglesCoverEachOther() {
        let inside = line.insetBy(dx: 4, dy: 1)
        #expect(uncovered([line, inside], by: []) == [line])
    }

    @Test("two rectangles that only touch are both kept")
    func rectanglesBesideEachOther() {
        let next = rect(150, 50, 100, 20)
        #expect(uncovered([line, next], by: []) == [line, next])
    }

    @Test("a rectangle that is bigger than the one before it is kept as well")
    func biggerRectangleAfterwards() {
        let big = line.insetBy(dx: -30, dy: -30)
        #expect(uncovered([line, big], by: []) == [line, big])
    }

    @Test("a rectangle is judged against the regions and the first ones together")
    func firstOnesAndRegions() {
        let found = [rect(10, 10, 100, 20), rect(10, 10, 100, 20), rect(10, 50, 100, 20)]
        let covered = region(rect(0, 45, 120, 30))
        #expect(uncovered(found, by: [covered]) == [found[0]])
    }

    @Test("a rectangle as big as a page is judged as well as a line of text")
    func pageSized() {
        let page = rect(0, 0, 4000, 3000)
        #expect(uncovered([page], by: [region(page)]).isEmpty)
        #expect(uncovered([page], by: [region(rect(0, 0, 2000, 3000))]) == [page])
    }

    @Test("a rectangle is covered from 80 per cent of its area on")
    func threshold() {
        #expect(RegionCoverage.threshold == 0.8)
    }
}
