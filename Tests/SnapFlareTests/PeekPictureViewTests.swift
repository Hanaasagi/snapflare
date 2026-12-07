import AppKit
import Testing

@testable import SnapFlare

/// The picture of a preview: which part of the original is drawn, where, and how the wheel moves
/// it (F-013 "空格预览"). Views are drawn into bitmaps, with no window.
@MainActor
@Suite("PeekPictureView")
struct PeekPictureViewTests {
    /// 100 points of the original are 200 pixels of it: a picture of 30 stripes of 100 points,
    /// seen through a window 200 points wide and 300 high.
    private static let tall = PeekGeometry.Layout(
        frame: CGRect(x: 0, y: 0, width: 200, height: 300),
        content: CGSize(width: 200, height: 3000))

    /// Stripes of `bandHeight` pixels from the top down: red, green, blue, red again, and on.
    private func striped(width: Int, bandHeight: Int, bands: Int) -> CGImage {
        let height = bandHeight * bands
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors: [(red: CGFloat, green: CGFloat, blue: CGFloat)] = [
            (1, 0, 0), (0, 1, 0), (0, 0, 1),
        ]
        for band in 0..<bands {
            let color = colors[band % 3]
            context.setFillColor(red: color.red, green: color.green, blue: color.blue, alpha: 1)
            // The context counts from the bottom, and the first stripe is the top one.
            context.fill(
                CGRect(
                    x: 0, y: height - (band + 1) * bandHeight, width: width, height: bandHeight))
        }
        return context.makeImage()!
    }

    private func view(_ picture: CGImage, _ layout: PeekGeometry.Layout) -> PeekPictureView {
        let view = PeekPictureView(frame: CGRect(origin: .zero, size: layout.frame.size))
        // The light appearance, so that the color around the picture is the same on any machine.
        view.appearance = NSAppearance(named: .aqua)
        view.show(picture, layout: layout)
        return view
    }

    private func render(_ view: NSView) throws -> RenderedImage {
        view.layoutSubtreeIfNeeded()
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width),
                pixelsHigh: Int(view.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0))
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    private func scroll(dx: Int32 = 0, dy: Int32 = 0, precise: Bool = true) -> NSEvent {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: precise ? .pixel : .line, wheelCount: 2,
            wheel1: dy, wheel2: dx, wheel3: 0)!
        return NSEvent(cgEvent: event)!
    }

    private func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red > 200 && pixel.green < 60 && pixel.blue < 60
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red < 60 && pixel.green > 200 && pixel.blue < 60
    }

    private func isBlue(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red < 60 && pixel.green < 60 && pixel.blue > 200
    }

    // MARK: - A picture that is shown whole

    @Test("a picture that fits is drawn whole, at the size of the window")
    func wholePicture() throws {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 200, height: 150),
            content: CGSize(width: 200, height: 150))
        let picture = TestImages.redBlue(width: 400, height: 300)

        let drawn = try render(view(picture, layout))

        // Red on the left, blue on the right, as the picture is.
        #expect(isRed(drawn.pixel(column: 30, row: 75)))
        #expect(isBlue(drawn.pixel(column: 170, row: 75)))
    }

    @Test("a picture smaller than the window stands in the middle of it, on the window's color")
    func smallPicture() throws {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 160, height: 96),
            content: CGSize(width: 90, height: 40))
        let picture = TestImages.redBlue(width: 180, height: 80)

        let drawn = try render(view(picture, layout))

        // The picture is from 35 to 125 across and from 28 to 68 down.
        #expect(isRed(drawn.pixel(column: 60, row: 48)))
        #expect(isBlue(drawn.pixel(column: 100, row: 48)))
        #expect(!isRed(drawn.pixel(column: 20, row: 48)))
        #expect(!isBlue(drawn.pixel(column: 140, row: 48)))
        #expect(!isRed(drawn.pixel(column: 60, row: 12)))
    }

    @Test("the corners of the window are round: nothing is drawn in the very corner")
    func roundCorners() throws {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 200, height: 150),
            content: CGSize(width: 200, height: 150))

        let drawn = try render(view(TestImages.redBlue(width: 400, height: 300), layout))

        #expect(drawn.pixel(column: 0, row: 0).isEmpty)
        #expect(drawn.pixel(column: 199, row: 149).isEmpty)
        #expect(!drawn.pixel(column: 100, row: 75).isEmpty)
    }

    @Test("a picture that is shown whole has nothing to scroll, whatever the wheel does")
    func wholePictureDoesNotScroll() throws {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 200, height: 150),
            content: CGSize(width: 200, height: 150))
        let preview = view(TestImages.redBlue(width: 400, height: 300), layout)

        preview.scrollWheel(with: scroll(dy: -100))

        #expect(preview.scrollAxis == nil)
        #expect(preview.offset == 0)
        #expect(preview.indicatorFrame == nil)
    }

    // MARK: - A picture that scrolls

    @Test("a tall picture starts at its top: the first stripes, from the top down")
    func tallStartsAtTheTop() throws {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)

        let drawn = try render(preview)

        #expect(preview.scrollAxis == .vertical)
        #expect(isRed(drawn.pixel(column: 100, row: 50)))
        #expect(isGreen(drawn.pixel(column: 100, row: 150)))
        #expect(isBlue(drawn.pixel(column: 100, row: 250)))
    }

    @Test("the wheel moves a tall picture against its delta, and the window shows what comes next")
    func tallScrolls() throws {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)

        preview.scrollWheel(with: scroll(dy: -250))
        let drawn = try render(preview)

        #expect(preview.offset == 250)
        // 250 points down: the end of the third stripe, then the fourth (red) and the fifth.
        #expect(isBlue(drawn.pixel(column: 100, row: 20)))
        #expect(isRed(drawn.pixel(column: 100, row: 100)))
        #expect(isGreen(drawn.pixel(column: 100, row: 200)))
    }

    @Test("a notch of a mouse wheel moves it by more than a point")
    func wheelNotch() {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)

        preview.scrollWheel(with: scroll(dy: -2, precise: false))

        #expect(preview.offset > 2)
    }

    @Test("it stops at the top and at the end, and shows the last stripes there")
    func tallStopsAtTheEnds() throws {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)

        preview.scrollWheel(with: scroll(dy: 500))
        #expect(preview.offset == 0)
        preview.scrollWheel(with: scroll(dy: -30000))
        #expect(preview.offset == 2700)

        let drawn = try render(preview)
        // The last stripe, the 30th: blue, as the third, the sixth, and every third.
        #expect(isBlue(drawn.pixel(column: 100, row: 250)))
        #expect(isGreen(drawn.pixel(column: 100, row: 150)))
        #expect(isRed(drawn.pixel(column: 100, row: 50)))
    }

    @Test("a wide picture scrolls sideways, with the horizontal delta or a wheel's vertical one")
    func wideScrolls() {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            content: CGSize(width: 3000, height: 200))
        let preview = view(TestImages.redBlue(width: 6000, height: 400), layout)
        #expect(preview.scrollAxis == .horizontal)

        preview.scrollWheel(with: scroll(dx: -120))
        #expect(preview.offset == 120)
        preview.scrollWheel(with: scroll(dy: -30))
        #expect(preview.offset == 150)
    }

    @Test("showing another picture starts it from the top again")
    func anotherPictureStartsOver() {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)
        preview.scrollWheel(with: scroll(dy: -500))
        #expect(preview.offset == 500)

        preview.show(striped(width: 400, bandHeight: 200, bands: 30), layout: Self.tall)

        #expect(preview.offset == 0)
    }

    // MARK: - Which pixels

    @Test("the part of the picture the window shows is cut from the original in whole pixels")
    func sourceRect() {
        let content = CGSize(width: 200, height: 3000)
        let pixels = CGSize(width: 400, height: 6000)
        func source(of part: CGRect, in size: CGSize = content, of image: CGSize = pixels)
            -> CGRect
        {
            PeekPictureView.sourceRect(of: part, content: size, pixels: image)
        }

        // Twice as many pixels as points, down from the 300th point.
        #expect(
            source(of: CGRect(x: 0, y: 300, width: 200, height: 300))
                == CGRect(x: 0, y: 600, width: 400, height: 600))
        // A part that lands between pixels takes the pixels it touches: three to a point here.
        let between = source(
            of: CGRect(x: 0, y: 10.2, width: 100, height: 10),
            in: CGSize(width: 100, height: 1000), of: CGSize(width: 300, height: 3000))
        #expect(between == CGRect(x: 0, y: 30, width: 300, height: 31))
        // And never more than the picture has.
        #expect(
            source(of: CGRect(x: 0, y: 2995, width: 200, height: 10))
                == CGRect(x: 0, y: 5990, width: 400, height: 10))
        #expect(source(of: CGRect(x: 0, y: 0, width: 10, height: 10), in: .zero) == .zero)
    }

    // MARK: - The scroll indicator

    @Test("the indicator is a bar along the right edge, at the top at first, at the end at the end")
    func verticalIndicator() throws {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)
        let first = try #require(preview.indicatorFrame)
        #expect(first.maxX < 200)
        #expect(first.width < first.height)
        #expect(abs(first.maxY - (300 - 6)) < 0.001)

        preview.scrollWheel(with: scroll(dy: -30000))
        let last = try #require(preview.indicatorFrame)
        #expect(abs(last.minY - 6) < 0.001)
        #expect(last.height == first.height)
        #expect(last.minX == first.minX)
    }

    @Test("a longer picture has a shorter bar, and none is shorter than a few points to grab")
    func indicatorLength() throws {
        let longer = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 200, height: 300),
            content: CGSize(width: 200, height: 300_000))
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)
        let short = try #require(preview.indicatorFrame).height

        preview.show(striped(width: 400, bandHeight: 200, bands: 30), layout: longer)
        let shortest = try #require(preview.indicatorFrame).height

        #expect(shortest < short)
        #expect(shortest == 24)
    }

    @Test("the indicator of a wide picture is a bar along the bottom")
    func horizontalIndicator() throws {
        let layout = PeekGeometry.Layout(
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            content: CGSize(width: 3000, height: 200))
        let preview = view(TestImages.redBlue(width: 6000, height: 400), layout)

        let bar = try #require(preview.indicatorFrame)

        #expect(bar.minY < 10)
        #expect(bar.height < bar.width)
        #expect(bar.minX == 6)
    }

    @Test("the indicator comes with the picture and with every scroll, stays a moment, and fades")
    func indicatorFades() throws {
        let preview = PeekPictureView(frame: CGRect(origin: .zero, size: Self.tall.frame.size))
        let beforeShow = CACurrentMediaTime()
        preview.show(striped(width: 400, bandHeight: 200, bands: 30), layout: Self.tall)
        let afterShow = CACurrentMediaTime()

        let bar = try #require(preview.layer?.sublayers?.first)
        let first = try #require(bar.animation(forKey: "fade") as? CABasicAnimation)

        // At rest it is hidden; the animation shows it, holds it for a while, and fades it out.
        #expect(bar.opacity == 0)
        #expect(first.fillMode == .backwards)
        #expect(first.duration == PeekPictureView.indicatorFade)
        let started = first.beginTime - PeekPictureView.indicatorHold
        #expect(started >= bar.convertTime(beforeShow, from: nil) - 0.001)
        #expect(started <= bar.convertTime(afterShow, from: nil) + 0.001)

        // A scroll starts it over.
        let beforeScroll = CACurrentMediaTime()
        preview.scrollWheel(with: scroll(dy: -100))
        let again = try #require(bar.animation(forKey: "fade") as? CABasicAnimation)
        let restarted = again.beginTime - PeekPictureView.indicatorHold
        #expect(restarted >= bar.convertTime(beforeScroll, from: nil) - 0.001)
        #expect(restarted > started)
    }

    // MARK: - Letting go

    @Test("clearing lets the picture go: nothing of it is drawn, and there is nothing to scroll")
    func clearing() throws {
        let preview = view(striped(width: 400, bandHeight: 200, bands: 30), Self.tall)
        preview.scrollWheel(with: scroll(dy: -100))

        preview.clear()
        let drawn = try render(preview)

        #expect(preview.offset == 0)
        #expect(preview.scrollAxis == nil)
        #expect(preview.indicatorFrame == nil)
        #expect(!isRed(drawn.pixel(column: 100, row: 50)))
        #expect(!isGreen(drawn.pixel(column: 100, row: 150)))
    }
}
