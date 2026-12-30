import CoreGraphics
import Testing

@testable import SnapFlare

/// How the two styles of an arrow are painted (M11.12, F-005): the stroked one is a line of even
/// width with a triangle, the tapered one is a band that grows from a thin tail to a wide neck
/// with a head whose back is cut in. Both on a white screenshot of 200 × 100 points at two pixels
/// to the point.
@Suite("RendererArrowStyle")
struct RendererArrowStyleTests {
    private func shot() -> Shot {
        Shot(image: TestImages.flat(width: 400, height: 200, red: 1, green: 1, blue: 1), scale: 2)
    }

    private func arrow(_ style: ArrowStyle, bend: CGPoint? = nil) -> Annotation {
        var made = Annotation(
            id: 1, kind: .arrow, start: CGPoint(x: 10, y: 25), end: CGPoint(x: 190, y: 25),
            style: AnnotationStyle(color: .green, width: .medium, arrowStyle: style))
        made.bend = bend
        return made
    }

    private func rendered(_ annotations: [Annotation]) throws -> RenderedImage {
        let result = try #require(Renderer.render(shot(), annotations: annotations))
        return RenderedImage(result.image)
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    /// How many pixels of the column are of the color of the arrow: how wide it is there.
    private func thickness(_ picture: RenderedImage, column: Int) -> Int {
        (0..<picture.height).filter { isGreen(picture.pixel(column: column, row: $0)) }.count
    }

    @Test("a tapered arrow grows from a thin tail to a wide neck")
    func taperGrows() throws {
        let picture = try rendered([arrow(.tapered)])
        let tail = thickness(picture, column: 30)
        let neck = thickness(picture, column: 320)
        // The tail is 2 points wide (4 pixels), the neck 11.2 (22 pixels).
        #expect(tail > 0)
        #expect(tail <= 6)
        #expect(neck >= 20)
        #expect(neck > tail * 3)
    }

    @Test("a stroked arrow is the same width all along its shaft")
    func strokedIsEven() throws {
        let picture = try rendered([arrow(.stroked)])
        let tail = thickness(picture, column: 30)
        let middle = thickness(picture, column: 200)
        #expect(tail == middle)
        // A medium line is 4 points wide: 8 pixels.
        #expect(abs(tail - 8) <= 1)
    }

    @Test("the two styles paint different pictures, and both reach the tip")
    func stylesDiffer() throws {
        let stroked = try rendered([arrow(.stroked)])
        let tapered = try rendered([arrow(.tapered)])
        var different = 0
        for column in stride(from: 0, to: stroked.width, by: 2) {
            for row in stride(from: 0, to: stroked.height, by: 2) {
                let a = stroked.pixel(column: column, row: row)
                let b = tapered.pixel(column: column, row: row)
                if a.red != b.red || a.green != b.green || a.blue != b.blue { different += 1 }
            }
        }
        #expect(different > 100)
        for picture in [stroked, tapered] {
            #expect(isGreen(picture.pixel(column: 370, row: 50)))
        }
    }

    @Test("a tapered arrow bends like a stroked one")
    func taperedBends() throws {
        let picture = try rendered([arrow(.tapered, bend: CGPoint(x: 100, y: 60))])
        // The arc reaches halfway to the handle: y = 42.5, so row 85.
        var painted = 0
        for column in 180...220 {
            for row in 78...92 where isGreen(picture.pixel(column: column, row: row)) {
                painted += 1
            }
        }
        #expect(painted > 20)
        // The chord it left is empty in the middle.
        #expect(picture.pixel(column: 200, row: 50).isWhite)
    }

    @Test("a line is not touched by the style of an arrow")
    func lineUnchanged() throws {
        var line = arrow(.tapered)
        line = Annotation(
            id: 1, kind: .line, start: line.start, end: line.end, style: line.style)
        let withStyle = try rendered([line])
        var plain = line
        plain.style.arrowStyle = .stroked
        let without = try rendered([plain])
        for column in stride(from: 0, to: withStyle.width, by: 2) {
            for row in stride(from: 0, to: withStyle.height, by: 2) {
                let a = withStyle.pixel(column: column, row: row)
                let b = without.pixel(column: column, row: row)
                #expect(a.red == b.red && a.green == b.green && a.blue == b.blue)
            }
        }
    }
}
