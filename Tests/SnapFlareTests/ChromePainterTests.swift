import CoreGraphics
import Testing

@testable import SnapFlare

/// What `ChromePainter` draws: the pixels of the frame, the thin line, the handles, the brackets
/// and the line of a region. Everything is drawn on a mid gray with an accent color that is not
/// in the picture, so that a pixel that is that color can only be the selection. The shapes are
/// put on half points so that a one-point line covers whole pixels.
@Suite("ChromePainter")
struct ChromePainterTests {
    private let accent = CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    private var style: ChromePainter.Style { ChromePainter.Style(accent: accent) }

    /// Renders what `draw` puts on a 200 × 150 picture of mid gray. The geometry is the
    /// editor's: the origin at the top left and `y` down, so that row `r` of the pixels is `y`
    /// between `r` and `r + 1`.
    private func render(_ draw: (CGContext) -> Void) -> RenderedImage {
        let width = 200
        let height = 150
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(context)
        return RenderedImage(context.makeImage()!)
    }

    private func isAccent(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.green > 200 && pixel.red < 60 && pixel.blue < 60
    }

    private func isLight(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red > 200 && pixel.green > 200 && pixel.blue > 200
    }

    /// Nothing was drawn there: the mid gray of the picture.
    private func isBackground(_ pixel: RenderedImage.Pixel) -> Bool {
        abs(Int(pixel.red) - 128) < 4 && abs(Int(pixel.green) - 128) < 4
            && abs(Int(pixel.blue) - 128) < 4
    }

    private func isDarkened(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red < 110 && pixel.red > 40
    }

    private func annotation(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint, points: [CGPoint] = []
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: start, end: end, points: points,
            style: AnnotationStyle(color: .red, width: .medium))
    }

    private func line(from start: CGPoint, to end: CGPoint) -> Annotation {
        annotation(.line, from: start, to: end)
    }

    // MARK: The object family

    @Test("a frame is one point of the accent color with a white halo on both sides")
    func frame() {
        // The box is 100 by 60 at 50.5, 40.5; the frame is 2 points of the stroke and 4 of
        // gap further out, so its top edge is at 34.5.
        let box = annotation(
            .rectangle, from: CGPoint(x: 50.5, y: 40.5), to: CGPoint(x: 150.5, y: 100.5))
        let chrome = ObjectChrome(of: box, unit: 1)
        let image = render {
            ChromePainter.draw(chrome, unit: 1, style: style, in: $0)
        }
        #expect(isAccent(image.pixel(column: 100, row: 34)))
        #expect(isLight(image.pixel(column: 100, row: 33)))
        #expect(isLight(image.pixel(column: 100, row: 35)))
        #expect(isBackground(image.pixel(column: 100, row: 32)))
        #expect(isBackground(image.pixel(column: 100, row: 37)))
        // The inside of the box is not touched.
        #expect(isBackground(image.pixel(column: 100, row: 70)))
    }

    @Test("the thin line of a line is the accent color alone, without a white edge")
    func thinLine() {
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 20.5, y: 75.5), to: CGPoint(x: 180.5, y: 75.5)), unit: 1)
        let image = render {
            ChromePainter.draw(chrome, unit: 1, style: style, in: $0)
        }
        #expect(isAccent(image.pixel(column: 100, row: 75)))
        #expect(isBackground(image.pixel(column: 100, row: 74)))
        #expect(isBackground(image.pixel(column: 100, row: 76)))
    }

    @Test("the width of the thin line is the constant, in points of the screen")
    func thinLineWidth() {
        // Two points on screen when the picture is at 50%, so two rows: one point is `unit`.
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 20, y: 76), to: CGPoint(x: 180, y: 76)), unit: 2)
        let image = render {
            ChromePainter.draw(chrome, unit: 2, style: style, in: $0)
        }
        #expect(SelectionChrome.hairlineWidth == 1)
        #expect(isAccent(image.pixel(column: 100, row: 75)))
        #expect(isAccent(image.pixel(column: 100, row: 76)))
        #expect(isBackground(image.pixel(column: 100, row: 74)))
        #expect(isBackground(image.pixel(column: 100, row: 77)))
    }

    @Test("with Increase Contrast the thin line is thicker")
    func thinLineWithContrast() {
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 20, y: 76), to: CGPoint(x: 180, y: 76)), unit: 1)
        let strong = ChromePainter.Style(accent: accent, increasesContrast: true)
        let image = render {
            ChromePainter.draw(chrome, unit: 1, style: strong, in: $0)
        }
        #expect(isAccent(image.pixel(column: 100, row: 75)))
        #expect(isAccent(image.pixel(column: 100, row: 76)))
        #expect(isBackground(image.pixel(column: 100, row: 74)))
        #expect(isBackground(image.pixel(column: 100, row: 77)))
    }

    @Test("a stroke has the thin line along its path and no handles")
    func stroke() {
        let pen = annotation(
            .pen, from: CGPoint(x: 20.5, y: 40.5), to: CGPoint(x: 60.5, y: 100.5),
            points: [
                CGPoint(x: 20.5, y: 40.5), CGPoint(x: 60.5, y: 40.5), CGPoint(x: 60.5, y: 100.5),
            ])
        let chrome = ObjectChrome(of: pen, unit: 1)
        let image = render {
            ChromePainter.draw(chrome, unit: 1, style: style, in: $0)
        }
        #expect(chrome.handles.isEmpty)
        #expect(isAccent(image.pixel(column: 40, row: 40)))
        #expect(isAccent(image.pixel(column: 60, row: 80)))
        // No white disc where the stroke starts.
        #expect(!isLight(image.pixel(column: 21, row: 41)))
    }

    @Test("a handle is a white disc with a ring of the accent color")
    func disc() {
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 20.5, y: 75.5), to: CGPoint(x: 180.5, y: 75.5)), unit: 1)
        let image = render {
            ChromePainter.draw(chrome, unit: 1, style: style, in: $0)
        }
        #expect(isLight(image.pixel(column: 180, row: 75)))
        #expect(isAccent(image.pixel(column: 184, row: 75)))
        #expect(isBackground(image.pixel(column: 189, row: 75)))
    }

    @Test("the handle that the mouse is on is larger, and filled while it is pressed")
    func discStates() {
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 20.5, y: 75.5), to: CGPoint(x: 180.5, y: 75.5)), unit: 1)
        func size(active: AnnotationHandle?, pressed: Bool) -> Int {
            let image = render {
                ChromePainter.draw(
                    chrome, active: active, isPressed: pressed, unit: 1, style: style, in: $0)
            }
            let rows = 60..<90
            return rows.filter {
                let pixel = image.pixel(column: 180, row: $0)
                return isLight(pixel) || isAccent(pixel)
            }.count
        }
        let resting = size(active: nil, pressed: false)
        let hovered = size(active: .end, pressed: false)
        #expect(hovered >= resting + 1)
        // The other end does not grow with it.
        #expect(size(active: .start, pressed: false) == resting)

        let rest = render {
            ChromePainter.draw(chrome, active: .end, unit: 1, style: style, in: $0)
        }
        let pressed = render {
            ChromePainter.draw(
                chrome, active: .end, isPressed: true, unit: 1, style: style, in: $0)
        }
        #expect(isLight(rest.pixel(column: 180, row: 75)))
        #expect(isAccent(pressed.pixel(column: 180, row: 75)))
    }

    @Test("the handles are as large as the points of the screen they are, at any zoom")
    func discsFollowTheUnit() {
        // At 50% a point of the screen is two of the picture: the disc of 10 is 20 across.
        let chrome = ObjectChrome(
            of: line(from: CGPoint(x: 40, y: 76), to: CGPoint(x: 160, y: 76)), unit: 2)
        let image = render {
            ChromePainter.draw(chrome, unit: 2, style: style, in: $0)
        }
        let rows = (60..<92).filter {
            let pixel = image.pixel(column: 160, row: $0)
            return isLight(pixel) || isAccent(pixel)
        }
        #expect(rows.count >= 18 && rows.count <= 21)
    }

    // MARK: The frame family

    @Test("the brackets are white, outside the region, and have a dark line round them")
    func brackets() {
        let region = CGRect(x: 61, y: 51, width: 100, height: 80)
        let chrome = FrameChrome(region: region, unit: 1)
        let image = render {
            ChromePainter.draw(chrome, style: style, in: $0)
        }
        // The corner of the top left bracket is 3 by 3 outside the region's corner.
        #expect(isLight(image.pixel(column: 59, row: 49)))
        // The arm along the top edge and the arm down the left edge.
        #expect(isLight(image.pixel(column: 65, row: 49)))
        #expect(isLight(image.pixel(column: 59, row: 58)))
        // The dark line is one point outside the bracket, and nothing is further out.
        #expect(isDarkened(image.pixel(column: 57, row: 49)))
        #expect(isDarkened(image.pixel(column: 65, row: 47)))
        #expect(isBackground(image.pixel(column: 56, row: 49)))
        #expect(isBackground(image.pixel(column: 65, row: 46)))
        // Not a pixel of the region is drawn on, not even by the dark line.
        #expect(isBackground(image.pixel(column: 65, row: 52)))
        #expect(isBackground(image.pixel(column: 62, row: 58)))
        #expect(isBackground(image.pixel(column: 100, row: 90)))
    }

    @Test("the bars are in the middle of the sides, outside the region")
    func bars() {
        let region = CGRect(x: 61, y: 51, width: 100, height: 80)
        let chrome = FrameChrome(region: region, unit: 1)
        let image = render {
            ChromePainter.draw(chrome, style: style, in: $0)
        }
        // The bar of the top edge is 22 by 3, centered at x = 111.
        #expect(isLight(image.pixel(column: 111, row: 49)))
        #expect(isLight(image.pixel(column: 101, row: 49)))
        #expect(isDarkened(image.pixel(column: 111, row: 47)))
        #expect(isBackground(image.pixel(column: 111, row: 52)))
        // The bar of the left edge.
        #expect(isLight(image.pixel(column: 59, row: 91)))
        #expect(isDarkened(image.pixel(column: 57, row: 91)))
    }

    @Test("the mark that the mouse is on is thicker")
    func activeBracket() {
        let region = CGRect(x: 61, y: 51, width: 100, height: 80)
        let resting = render {
            ChromePainter.draw(FrameChrome(region: region, unit: 1), style: style, in: $0)
        }
        let pointed = render {
            ChromePainter.draw(
                FrameChrome(region: region, unit: 1, active: .topLeft), style: style, in: $0)
        }
        // Row 47 is the dark line of the resting bracket, and the white of the thicker one.
        #expect(isDarkened(resting.pixel(column: 65, row: 47)))
        #expect(isLight(pointed.pixel(column: 65, row: 47)))
        // The other corner stays as it was.
        #expect(
            resting.pixel(column: 155, row: 49).red == pointed.pixel(column: 155, row: 49).red)
    }

    @Test("the line of a region is white outside it and a dark line one point further out")
    func regionLine() {
        let region = CGRect(x: 61, y: 51, width: 100, height: 80)
        let image = render {
            ChromePainter.drawLine(of: region, unit: 1, style: style, in: $0)
        }
        #expect(isLight(image.pixel(column: 60, row: 90)))
        #expect(isDarkened(image.pixel(column: 59, row: 90)))
        #expect(isBackground(image.pixel(column: 58, row: 90)))
        // The region itself is as it was.
        #expect(isBackground(image.pixel(column: 61, row: 90)))
        #expect(isBackground(image.pixel(column: 62, row: 90)))
        // The same on the top edge and on the far sides.
        #expect(isLight(image.pixel(column: 100, row: 50)))
        #expect(isDarkened(image.pixel(column: 100, row: 49)))
        #expect(isLight(image.pixel(column: 161, row: 90)))
        #expect(isLight(image.pixel(column: 100, row: 131)))
    }

    @Test("with Increase Contrast the marks are thicker and the dark line is stronger")
    func marksWithContrast() {
        let region = CGRect(x: 61, y: 51, width: 100, height: 80)
        let strong = ChromePainter.Style(accent: accent, increasesContrast: true)
        let chrome = FrameChrome(region: region, unit: 1, boost: strong.markBoost)
        let image = render {
            ChromePainter.draw(chrome, style: strong, in: $0)
        }
        // The arm is 4 thick: y from 47 to 51.
        #expect(isLight(image.pixel(column: 65, row: 47)))
        // The dark line is stronger than the usual 42%.
        #expect(image.pixel(column: 65, row: 46).red < 60)
    }

    @Test("a region that is the whole picture has its marks inside, with the dark line round them")
    func marksInside() {
        let region = CGRect(x: 0, y: 0, width: 200, height: 150)
        let chrome = FrameChrome(region: region, unit: 1, limits: region)
        let image = render {
            ChromePainter.draw(chrome, style: style, in: $0)
        }
        #expect(isLight(image.pixel(column: 1, row: 1)))
        #expect(isLight(image.pixel(column: 10, row: 1)))
        // The arm is 3 thick, and the dark line is the point below it, inside the region too.
        #expect(isLight(image.pixel(column: 10, row: 2)))
        #expect(isDarkened(image.pixel(column: 10, row: 3)))
        #expect(isBackground(image.pixel(column: 10, row: 5)))
    }

    // MARK: The guide of a bent arrow (M11.11)

    private func bentArrow(bend: CGPoint?) -> Annotation {
        var made = annotation(
            .arrow, from: CGPoint(x: 40.5, y: 40.5), to: CGPoint(x: 160.5, y: 40.5))
        made.bend = bend
        return made
    }

    @Test("a bent arrow has a dashed guide from the middle of the line to its middle handle")
    func bendTether() {
        let bent = bentArrow(bend: CGPoint(x: 100.5, y: 100.5))
        let picture = render {
            ChromePainter.draw(ObjectChrome(of: bent, unit: 1), unit: 1, style: style, in: $0)
        }
        // Down x = 100.5 from the middle of the chord at 40.5: three points on, three off.
        #expect(isAccent(picture.pixel(column: 100, row: 42)))
        #expect(isBackground(picture.pixel(column: 100, row: 45)))
        #expect(isAccent(picture.pixel(column: 100, row: 48)))
        #expect(isBackground(picture.pixel(column: 100, row: 51)))
        // One point wide, so the column to its left is the picture.
        #expect(isBackground(picture.pixel(column: 99, row: 42)))
        // The guide stops at the handle: below it there is nothing.
        #expect(isBackground(picture.pixel(column: 100, row: 110)))
    }

    @Test("a straight arrow has no guide, and with more contrast the guide is two points wide")
    func bendTetherStates() {
        let straight = bentArrow(bend: nil)
        let plain = render {
            ChromePainter.draw(ObjectChrome(of: straight, unit: 1), unit: 1, style: style, in: $0)
        }
        // Nothing below the line: the middle handle is on it, and there is no guide.
        #expect(isBackground(plain.pixel(column: 100, row: 60)))

        let bent = bentArrow(bend: CGPoint(x: 100.5, y: 100.5))
        let picture = render {
            ChromePainter.draw(ObjectChrome(of: bent, unit: 1), unit: 1, style: style, in: $0)
        }
        let strong = render {
            ChromePainter.draw(
                ObjectChrome(of: bent, unit: 1), unit: 1,
                style: ChromePainter.Style(accent: accent, increasesContrast: true), in: $0)
        }
        // Two points wide instead of one, so it reaches into the column to its left, where the
        // usual one leaves the picture alone.
        #expect(isAccent(strong.pixel(column: 100, row: 42)))
        #expect(!isBackground(strong.pixel(column: 99, row: 42)))
        #expect(isBackground(picture.pixel(column: 99, row: 42)))
        // The dashes are the same three points; the round ends of a thicker line only make the
        // gaps a little narrower.
        #expect(!isAccent(strong.pixel(column: 100, row: 45)))
    }
}
