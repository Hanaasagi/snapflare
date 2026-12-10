import CoreGraphics
import Testing

@testable import SnapFlare

/// How a line is drawn (F-005, M10.1): a stroke with round ends in the color of its style, as
/// thick as its width says, and no head. It is drawn on a white screenshot of 100 × 50 points at
/// two pixels to the point, so a point is two pixels and a medium line eight pixels thick.
@Suite("RendererLine")
struct RendererLineTests {
    private func shot() -> Shot {
        Shot(image: TestImages.flat(width: 200, height: 100, red: 1, green: 1, blue: 1), scale: 2)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func line(
        from start: CGPoint, to end: CGPoint, color: AnnotationColor = .green,
        width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: 1, kind: .line, start: start, end: end,
            style: AnnotationStyle(color: color, width: width))
    }

    private func rendered(_ annotations: [Annotation]) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot(), annotations: annotations))
        return RenderedImage(result.image)
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    private func isWhite(_ pixel: RenderedImage.Pixel) -> Bool { pixel.isWhite }

    /// How many pixels, from the top, of `column` are of the color of the palette's green.
    private func thickness(_ picture: RenderedImage, column: Int) -> Int {
        (0..<picture.height).filter { isGreen(picture.pixel(column: column, row: $0)) }.count
    }

    @Test("a line is drawn between its two ends, in the color of its style")
    func drawn() throws {
        let picture = try rendered([line(from: point(10, 25), to: point(90, 25))])
        // The middle of it, which is at 50 pixels down.
        #expect(isGreen(picture.pixel(column: 100, row: 50)))
        #expect(isGreen(picture.pixel(column: 30, row: 50)))
        #expect(isGreen(picture.pixel(column: 170, row: 50)))
        // Nothing above and below, and nothing before and after.
        #expect(isWhite(picture.pixel(column: 100, row: 36)))
        #expect(isWhite(picture.pixel(column: 100, row: 64)))
        #expect(isWhite(picture.pixel(column: 10, row: 50)))
        #expect(isWhite(picture.pixel(column: 190, row: 50)))
    }

    @Test("it takes the color of its style")
    func color() throws {
        let picture = try rendered([line(from: point(10, 25), to: point(90, 25), color: .black)])
        let pixel = picture.pixel(column: 100, row: 50)
        #expect(pixel.red <= 3 && pixel.green <= 3 && pixel.blue <= 3 && pixel.alpha == 255)
    }

    @Test("it is 2, 4 or 8 points thick, which is 4, 8 and 16 pixels here")
    func thicknesses() throws {
        var found: [Int] = []
        for width in AnnotationWidth.allCases {
            let picture = try rendered([line(from: point(10, 25), to: point(90, 25), width: width)])
            found.append(thickness(picture, column: 100))
        }
        #expect(zip(found, [4, 8, 16]).allSatisfy { abs($0 - $1) <= 1 }, "\(found)")
    }

    @Test("the ends are round and there is no head: it is as thick at the end as in the middle")
    func ends() throws {
        let picture = try rendered([line(from: point(10, 25), to: point(90, 25))])
        // A medium line has a round end that reaches 2 points past it: 4 pixels.
        #expect(isGreen(picture.pixel(column: 182, row: 50)))
        #expect(isGreen(picture.pixel(column: 18, row: 50)))
        #expect(isWhite(picture.pixel(column: 187, row: 50)))
        #expect(isWhite(picture.pixel(column: 13, row: 50)))
        // Just before the tip an arrow would have its head: three times as thick.
        #expect(abs(thickness(picture, column: 170) - thickness(picture, column: 100)) <= 1)
        #expect(thickness(picture, column: 170) == thickness(picture, column: 30))
    }

    @Test("a slanted line goes from one corner of its box to the other, and not along the others")
    func slanted() throws {
        let picture = try rendered([line(from: point(10, 10), to: point(90, 40))])
        #expect(isGreen(picture.pixel(column: 100, row: 50)))
        #expect(isWhite(picture.pixel(column: 180, row: 20)))
        #expect(isWhite(picture.pixel(column: 20, row: 80)))
    }

    @Test("a line is drawn over what was drawn before it and under what is drawn after it")
    func order() throws {
        let over = Annotation(
            id: 2, kind: .rectangle, start: point(40, 15), end: point(60, 35),
            style: AnnotationStyle(color: .black, isFilled: true))
        let first = try rendered([over, line(from: point(10, 25), to: point(90, 25))])
        #expect(isGreen(first.pixel(column: 100, row: 50)))
        let second = try rendered([line(from: point(10, 25), to: point(90, 25)), over])
        #expect(second.pixel(column: 100, row: 50).isDark)
    }
}
