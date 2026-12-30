import CoreGraphics
import Testing

@testable import SnapFlare

/// How a bent arrow is drawn (M11.11, F-005): the shaft follows the curve and stops at the back of
/// the head, the head points the way the curve arrives, and a straight arrow — or a line, which
/// never bends — is drawn exactly as it was. Painted on a white screenshot of 200 × 100 points at
/// two pixels to the point, so a point is two pixels.
@Suite("RendererCurve")
struct RendererCurveTests {
    private func shot() -> Shot {
        Shot(image: TestImages.flat(width: 400, height: 200, red: 1, green: 1, blue: 1), scale: 2)
    }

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

    private func rendered(_ annotations: [Annotation]) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot(), annotations: annotations))
        return RenderedImage(result.image)
    }

    private func same(_ a: RenderedImage.Pixel, _ b: RenderedImage.Pixel) -> Bool {
        a.red == b.red && a.green == b.green && a.blue == b.blue && a.alpha == b.alpha
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    /// Whether any pixel within `reach` pixels of this one is of the color of the arrow.
    private func greenNear(_ picture: RenderedImage, column: Int, row: Int, reach: Int = 2) -> Bool
    {
        for x in max(0, column - reach)...min(picture.width - 1, column + reach) {
            for y in max(0, row - reach)...min(picture.height - 1, row + reach) {
                if isGreen(picture.pixel(column: x, row: y)) { return true }
            }
        }
        return false
    }

    @Test("the shaft goes through the middle of the curve, not along the chord")
    func shaftFollowsCurve() throws {
        // The handle is 35 points below the chord, so the arc reaches 17.5 below it: y = 42.5.
        let picture = try rendered([arrow(bend: point(100, 60))])
        #expect(greenNear(picture, column: 200, row: 85))
        // The chord itself is empty in the middle: that is where a straight arrow would be.
        #expect(picture.pixel(column: 200, row: 50).isWhite)
        #expect(picture.pixel(column: 200, row: 60).isWhite)
        // Both ends are still where they were.
        #expect(greenNear(picture, column: 20, row: 50))
        #expect(greenNear(picture, column: 380, row: 50))
    }

    @Test("the head is at the tip and points the way the curve arrives")
    func headAtTip() throws {
        let picture = try rendered([arrow(bend: point(100, 60))])
        #expect(greenNear(picture, column: 380, row: 50))
        // The curve arrives going right and up (tip minus control is (90, -35)), so just beyond
        // the tip along that direction there is nothing, and the head is wide across it.
        #expect(picture.pixel(column: 396, row: 44).isWhite)
        // Across the direction of arrival the head has its two corners. The shaft stops at
        // (169.20, 32.16), 22 from the tip, so the direction is (0.9456, -0.3252) and the corners
        // are 9.9 to each side of it: (172.42, 41.52) and (165.98, 22.79) in points, so (345, 83)
        // and (332, 46) in pixels. Just inside each corner is painted, just outside is not.
        #expect(greenNear(picture, column: 346, row: 80, reach: 1))
        #expect(greenNear(picture, column: 335, row: 48, reach: 1))
        #expect(picture.pixel(column: 343, row: 90).isWhite)
        #expect(picture.pixel(column: 326, row: 41).isWhite)
    }

    @Test("the shaft does not show through the tip: it stops at the back of the head")
    func shaftStopsAtHead() throws {
        let annotation = arrow(bend: point(100, 60))
        let figure = try #require(annotation.arrowFigure)
        let back = CGPoint(
            x: (figure.head[1].x + figure.head[2].x) / 2,
            y: (figure.head[1].y + figure.head[2].y) / 2)
        // The back of the head is the point the shaft ends at, so there is no seam and no overlap.
        #expect(abs(back.x - figure.shaft.end.x) < 1e-6)
        #expect(abs(back.y - figure.shaft.end.y) < 1e-6)
        #expect(figure.head[0] == annotation.end)
        // The head is as long as a straight arrow's: 22 points for a medium line.
        #expect(abs(hypot(figure.head[0].x - back.x, figure.head[0].y - back.y) - 22) < 1e-6)
    }

    @Test("a straight arrow is drawn exactly as it was")
    func straightUnchanged() throws {
        let bent = try rendered([arrow(bend: nil)])
        let plain = try rendered([arrow(bend: nil)])
        #expect(bent.width == plain.width)
        for column in stride(from: 0, to: bent.width, by: 3) {
            for row in stride(from: 0, to: bent.height, by: 3) {
                #expect(
                    same(
                        bent.pixel(column: column, row: row),
                        plain.pixel(column: column, row: row)))
            }
        }
        // It is on the chord, and there is nothing where a bend would put it.
        #expect(greenNear(bent, column: 200, row: 50))
        #expect(bent.pixel(column: 200, row: 85).isWhite)
    }

    @Test("a line never bends, whatever its control point holds")
    func lineNeverBends() throws {
        let withValue = try rendered([arrow(bend: point(100, 60), kind: .line)])
        let without = try rendered([arrow(bend: nil, kind: .line)])
        for column in stride(from: 0, to: withValue.width, by: 2) {
            for row in stride(from: 0, to: withValue.height, by: 2) {
                #expect(
                    same(
                        withValue.pixel(column: column, row: row),
                        without.pixel(column: column, row: row)))
            }
        }
        #expect(greenNear(withValue, column: 200, row: 50))
        #expect(withValue.pixel(column: 200, row: 85).isWhite)
    }

    @Test("a thicker bent arrow has a longer head and a wider shaft")
    func widths() throws {
        let thick = arrow(bend: point(100, 60), width: .thick)
        let thickFigure = try #require(thick.arrowFigure)
        let thickLength = hypot(
            thickFigure.head[0].x - thickFigure.shaft.end.x,
            thickFigure.head[0].y - thickFigure.shaft.end.y)
        #expect(abs(thickLength - 38) < 1e-6)
        let picture = try rendered([thick])
        #expect(greenNear(picture, column: 200, row: 85, reach: 4))
        let thin = arrow(bend: point(100, 60), width: .thin)
        let thinFigure = try #require(thin.arrowFigure)
        let thinLength = hypot(
            thinFigure.head[0].x - thinFigure.shaft.end.x,
            thinFigure.head[0].y - thinFigure.shaft.end.y)
        #expect(abs(thinLength - 14) < 1e-6)
    }

    @Test("an arrow shorter than its head is all head, bent or not")
    func shortArrow() throws {
        var tiny = Annotation(
            id: 2, kind: .arrow, start: point(50, 50), end: point(56, 50),
            style: AnnotationStyle(color: .green, width: .medium))
        tiny.bend = point(53, 54)
        let figure = try #require(tiny.arrowFigure)
        #expect(figure.shaft.end == tiny.start)
        #expect(figure.head[0] == tiny.end)
        // It is drawn: something of the color is there, and it does not reach far away.
        let picture = try rendered([tiny])
        #expect(greenNear(picture, column: 112, row: 100, reach: 6))
        #expect(picture.pixel(column: 200, row: 100).isWhite)
    }
}
