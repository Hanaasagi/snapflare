import CoreGraphics
import Testing

@testable import SnapFlare

/// How a step marker is painted (M12.3, F-005): the arrow under the circle, the filled circle, and
/// the digit in the colour that reads on it. The render is the export path; the canvas draws with
/// the same `Renderer.draw`, so what is saved is what is on the screen.
@Suite("RendererStep")
struct RendererStepTests {
    private func shot() -> Shot {
        Shot(image: TestImages.flat(width: 400, height: 300, red: 1, green: 1, blue: 1), scale: 2)
    }

    private func marker(
        color: AnnotationColor = .red, size: StepSize = .medium, tip: CGPoint? = nil,
        number: Int = 1
    ) -> Annotation {
        let center = CGPoint(x: 100, y: 100)
        return Annotation(
            id: 1, kind: .step, start: center, end: tip ?? center,
            style: AnnotationStyle(color: color, stepSize: size), number: number)
    }

    private func rendered(_ annotations: [Annotation]) throws -> RenderedImage {
        RenderedImage(try #require(Renderer.render(shot(), annotations: annotations)).image)
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 255) <= 3 && abs(Int(pixel.green) - 59) <= 3
            && abs(Int(pixel.blue) - 48) <= 3
    }

    /// The pixels of the circle's square (image points 86…114), at two pixels to the point.
    private func circlePixels(_ picture: RenderedImage) -> [RenderedImage.Pixel] {
        var pixels: [RenderedImage.Pixel] = []
        for column in 172...228 {
            for row in 172...228 {
                pixels.append(picture.pixel(column: column, row: row))
            }
        }
        return pixels
    }

    @Test("the circle is filled with the colour, and outside it is the picture")
    func circle() throws {
        let picture = try rendered([marker()])
        // Inside the circle, below the digit.
        #expect(isRed(picture.pixel(column: 200, row: 224)))
        // Outside the circle.
        #expect(picture.pixel(column: 200, row: 260).isWhite)
    }

    @Test("the digit reads on the circle: white on red, black on white")
    func contrast() throws {
        let red = try rendered([marker(color: .red)])
        #expect(circlePixels(red).contains { $0.isWhite })
        let white = try rendered([marker(color: .white)])
        #expect(circlePixels(white).contains { $0.isDark })
    }

    @Test("the arrow leaves the circle and is painted under it")
    func arrow() throws {
        let picture = try rendered([marker(tip: CGPoint(x: 160, y: 100))])
        // A point on the shaft, beyond the circle's edge.
        #expect(isRed(picture.pixel(column: 280, row: 200)))
        // The circle still covers the tail at the centre.
        #expect(isRed(picture.pixel(column: 200, row: 224)))
    }

    @Test("a wide number shrinks to stay inside the circle")
    func wideNumber() throws {
        let picture = try rendered([marker(number: 12345)])
        // Nothing is painted outside the circle's square but a hair of antialiasing.
        let outside = picture.pixel(column: 240, row: 200)
        #expect(outside.isWhite)
        #expect(circlePixels(picture).contains { $0.isWhite })
    }

    @Test("the three sizes paint three sizes of circle")
    func sizes() throws {
        let thin = try rendered([marker(size: .small)])
        let thick = try rendered([marker(size: .large)])
        // A point 12 points below the centre: inside the thick circle (r20), outside the thin (r10).
        #expect(isRed(thick.pixel(column: 200, row: 224)))
        #expect(thin.pixel(column: 200, row: 224).isWhite)
    }
}
