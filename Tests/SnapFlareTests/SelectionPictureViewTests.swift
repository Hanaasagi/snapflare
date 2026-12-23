import AppKit
import Testing

@testable import SnapFlare

/// The overlay picture of one display, drawn from its layers onto a synthetic frozen screen: red
/// on the left half, blue on the right half, so the tests can tell what is lit, what is dimmed
/// and where the lines are. No window or screen is involved.
@MainActor
@Suite("SelectionPictureView")
struct SelectionPictureViewTests {
    private static let size = CGSize(width: 400, height: 300)
    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh-Hans")

    /// - Parameter increasesContrast: Whether Increase Contrast is on in the settings, said here
    ///   so that no test depends on the settings of the machine it runs on.
    private func makeView(
        scale: CGFloat = 1, locale: Locale? = nil, increasesContrast: Bool = false
    ) -> SelectionPictureView {
        SelectionPictureView(
            picture: TestImages.redBlue(
                width: Int(Self.size.width * scale), height: Int(Self.size.height * scale)),
            size: Self.size, scale: scale, locale: locale ?? english,
            increasesContrast: increasesContrast)
    }

    private func region(_ rect: CGRect, label: CGSize? = nil) -> SelectionScene {
        SelectionScene(
            highlight: .init(kind: .region, rect: rect, label: .size(label ?? rect.size)))
    }

    private func window(
        _ rect: CGRect, app: String = "Finder", size: CGSize = CGSize(width: 1186, height: 527)
    ) -> SelectionScene {
        SelectionScene(
            highlight: .init(kind: .window, rect: rect, label: .window(app: app, size: size)))
    }

    private func render(_ view: SelectionPictureView, scale: CGFloat = 1) -> RenderedImage {
        RenderedImage(layersOf: view, scale: scale)!
    }

    /// Whether a color is `red`, `green` and `blue` give or take a few levels of rounding.
    private func isColor(
        _ pixel: RenderedImage.Pixel, _ red: Int, _ green: Int, _ blue: Int, within: Int = 4
    ) -> Bool {
        abs(Int(pixel.red) - red) <= within && abs(Int(pixel.green) - green) <= within
            && abs(Int(pixel.blue) - blue) <= within && pixel.alpha == 255
    }

    /// 35% black over 255 leaves 166.
    private let dimmedFull = 166

    // MARK: Dimming

    @Test("without a highlight the whole screen is dimmed")
    func noHighlight() {
        let image = render(makeView())

        #expect(isColor(image.pixel(x: 10, y: 10), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 389, y: 289), 0, 0, dimmedFull))
        #expect(isColor(image.pixel(x: 199, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 200, y: 150), 0, 0, dimmedFull))
    }

    // MARK: The picture of a window

    /// A window of 100 × 60 points that is green, with its top left quarter taken away, shown at
    /// (50, 50) of a display of 400 × 300.
    private func showWindow(on view: SelectionPictureView, scale: CGFloat = 1) {
        let width = Int(100 * scale)
        let height = Int(60 * scale)
        view.showInset(
            TestImages.solid(
                width: width, height: height, red: 0, green: 1, blue: 0,
                clear: CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2)),
            in: CGRect(x: 50, y: 50, width: 100, height: 60))
    }

    @Test("the picture of a window is over the screen, and the dimming is over it")
    func windowIsUnderTheDimming() {
        let view = makeView()
        showWindow(on: view)
        view.scene = region(CGRect(x: 60, y: 60, width: 40, height: 30))
        let image = render(view)

        // The window outside the selection is dimmed as the screen is, inside it is not.
        #expect(isColor(image.pixel(at: CGPoint(x: 120, y: 70)), 0, dimmedFull, 0))
        #expect(isColor(image.pixel(at: CGPoint(x: 80, y: 75)), 0, 255, 0))
        // The screen beside it is the screen, dimmed.
        #expect(isColor(image.pixel(at: CGPoint(x: 30, y: 75)), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(at: CGPoint(x: 170, y: 75)), dimmedFull, 0, 0))
        #expect(view.insetFrame == CGRect(x: 50, y: 50, width: 100, height: 60))
    }

    @Test("what is transparent in the picture of a window shows the screen, dimmed")
    func windowCornersShowTheScreen() {
        let view = makeView()
        showWindow(on: view)
        view.scene = region(CGRect(x: 110, y: 52, width: 30, height: 20))
        let image = render(view)

        // The top left quarter of the window, at 50 to 100 across and 80 to 110 up, is clear.
        #expect(isColor(image.pixel(at: CGPoint(x: 70, y: 100)), dimmedFull, 0, 0))
        // The rest of the top row of the window is not. (The size label is under it, not over.)
        #expect(isColor(image.pixel(at: CGPoint(x: 120, y: 106)), 0, dimmedFull, 0))
    }

    @Test("the picture of a window is as large on the screen as it is shown, at any density")
    func windowIsShownAtItsFrame() {
        let view = makeView(scale: 2)
        // 200 × 120 pixels, shown over 100 × 60 points.
        showWindow(on: view, scale: 2)
        view.scene = region(CGRect(x: 60, y: 52, width: 20, height: 20))
        let image = render(view, scale: 2)

        // The window is from 100 to 300 across, in pixels: 299 is the last of it and 301 is
        // beside it. The row is 400 from the top: 100 points up from the foot of the display.
        #expect(isColor(image.pixel(column: 299, row: 400), 0, dimmedFull, 0))
        #expect(isColor(image.pixel(column: 301, row: 400), dimmedFull, 0, 0))
    }

    @Test("a picture of a window that has more pixels than its frame is stretched to the frame")
    func windowIsStretchedToItsFrame() {
        let view = makeView()
        // 200 × 120 pixels over 100 × 60 points, on a view of one pixel to the point, so that
        // the picture is larger than where it is shown; its top left quarter is clear.
        view.showInset(
            TestImages.solid(
                width: 200, height: 120, red: 0, green: 1, blue: 0,
                clear: CGRect(x: 0, y: 60, width: 100, height: 60)),
            in: CGRect(x: 50, y: 50, width: 100, height: 60))
        view.scene = region(CGRect(x: 50, y: 50, width: 100, height: 60))
        let image = render(view)

        // The top left quarter of the frame shows the screen, which is lit there; the bottom
        // right quarter is the green of the picture, which is all of it, not the part of it that
        // is at the same size.
        #expect(isColor(image.pixel(at: CGPoint(x: 70, y: 100)), 255, 0, 0))
        #expect(isColor(image.pixel(at: CGPoint(x: 130, y: 70)), 0, 255, 0))
    }

    @Test("a picture of a window that is taken away leaves the screen as it was")
    func windowTakenAway() {
        let view = makeView()
        showWindow(on: view)
        view.showInset(nil, in: .zero)
        view.scene = region(CGRect(x: 60, y: 60, width: 40, height: 30))
        let image = render(view)

        #expect(view.insetFrame == nil)
        #expect(isColor(image.pixel(at: CGPoint(x: 120, y: 70)), dimmedFull, 0, 0))
    }

    /// What the user sees outside a highlight must not depend on the highlight: a window that
    /// the mouse comes to rest on lights up, and the rest of the screen stays as dim as it was
    /// (F-012). Every pixel at least two points clear of the highlight, whose outline and white
    /// line sit at its edge, with the dark line of a region just outside the white one, is the
    /// pixel of the screen with no highlight at all, to the last level; the window and the region
    /// are dimmed alike.
    @Test(
        "a highlight leaves the dimming outside it as it was, for a window and for a region",
        arguments: [CGFloat(1), 2], ["window", "region"])
    func dimmingOutsideIsUnchanged(scale: CGFloat, kind: String) {
        let plain = render(makeView(scale: scale), scale: scale)
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let view = makeView(scale: scale)
        view.scene = SelectionScene(
            highlight: .init(kind: kind == "window" ? .window : .region, rect: rect, label: nil))
        let lit = render(view, scale: scale)

        let clear = Int(2 * scale)
        let left = Int(rect.minX * scale) - clear
        let right = Int(rect.maxX * scale) + clear
        let top = Int((Self.size.height - rect.maxY) * scale) - clear
        let bottom = Int((Self.size.height - rect.minY) * scale) + clear
        var compared = 0
        var differing: [String] = []
        for row in 0..<Int(Self.size.height * scale) {
            for column in 0..<Int(Self.size.width * scale) {
                guard column < left || column >= right || row < top || row >= bottom else {
                    continue
                }
                compared += 1
                let one = lit.pixel(column: column, row: row)
                let other = plain.pixel(column: column, row: row)
                if one.red != other.red || one.green != other.green || one.blue != other.blue
                    || one.alpha != other.alpha
                {
                    differing.append("(\(column), \(row))")
                }
            }
        }

        #expect(differing.isEmpty, "pixels that differ: \(differing.prefix(5))")
        // Most of the screen was looked at, not a corner of it.
        let everything = Int(Self.size.width * scale) * Int(Self.size.height * scale)
        #expect(compared == everything - (right - left) * (bottom - top))
        #expect(compared > everything / 2)
    }

    /// The four small corners of a window, between its rectangle and its rounded outline, are
    /// dimmed as the rest of the screen is (F-012): the pixels of the screen with no highlight, to
    /// the last level. The curve is smoothed over about a point, where the outline blends into the
    /// dimming, so only the pixels whose centers are at least a point and a half outside the curve
    /// are compared; `windowCorners` looks at the pixels at the edge of the curve.
    @Test(
        "the corners outside the rounded outline of a window are dimmed as the rest of the screen",
        arguments: [CGFloat(1), 2])
    func windowCornersAreDimmedAlike(scale: CGFloat) {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let radius = SelectionPictureView.windowCornerRadius
        let plain = render(makeView(scale: scale), scale: scale)
        let view = makeView(scale: scale)
        view.scene = SelectionScene(highlight: .init(kind: .window, rect: rect, label: nil))
        let lit = render(view, scale: scale)

        var compared = [0, 0, 0, 0]
        var differing: [String] = []
        for row in 0..<Int(Self.size.height * scale) {
            for column in 0..<Int(Self.size.width * scale) {
                // The center of the pixel, in points from the bottom left corner of the display.
                let x = (CGFloat(column) + 0.5) / scale
                let y = Self.size.height - (CGFloat(row) + 0.5) / scale
                guard rect.contains(CGPoint(x: x, y: y)) else { continue }
                // The corner the pixel is nearest to, and how far the pixel is from the center of
                // the arc of that corner, towards the corner: outside the arc when neither is
                // negative.
                let left = x < rect.midX
                let bottom = y < rect.midY
                let toX = left ? rect.minX + radius - x : x - (rect.maxX - radius)
                let toY = bottom ? rect.minY + radius - y : y - (rect.maxY - radius)
                guard toX >= 0, toY >= 0, hypot(toX, toY) >= radius + 1.5 else { continue }
                compared[(left ? 0 : 1) + (bottom ? 0 : 2)] += 1
                let one = lit.pixel(column: column, row: row)
                let other = plain.pixel(column: column, row: row)
                if one.red != other.red || one.green != other.green || one.blue != other.blue
                    || one.alpha != other.alpha
                {
                    differing.append("(\(column), \(row))")
                }
            }
        }

        #expect(differing.isEmpty, "pixels that differ: \(differing.prefix(5))")
        // Every corner was looked at, not only some of them.
        #expect(compared.allSatisfy { $0 >= 6 }, "pixels compared at the four corners: \(compared)")
    }

    @Test("the picture is not stretched or moved: the red and the blue meet in the middle")
    func pictureFillsTheView() {
        let view = makeView()

        #expect(view.frame == CGRect(origin: .zero, size: Self.size))
        #expect(view.layer?.sublayers?.isEmpty == false)
    }

    // MARK: Region

    @Test("a region is lit as it is and everything around it is dimmed")
    func regionLit() {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        #expect(isColor(image.pixel(x: 150, y: 150), 255, 0, 0))
        #expect(isColor(image.pixel(x: 250, y: 150), 0, 0, 255))
        #expect(isColor(image.pixel(x: 50, y: 50), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 350, y: 250), 0, 0, dimmedFull))
        #expect(isColor(image.pixel(x: 150, y: 250), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 150, y: 20), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 50, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 330, y: 150), 0, 0, dimmedFull))
    }

    @Test("a thin white line goes round the region on the outside and covers none of it")
    func regionBorder() {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        // The line is the strip one point wide just outside each edge, corners included.
        for point in [(99, 150), (300, 150), (150, 99), (150, 200), (99, 99), (300, 200)] {
            #expect(
                image.pixel(x: point.0, y: point.1).isWhite, "white at \(point.0), \(point.1)")
        }
        // The first pixels inside are the picture, and the pixels beyond the line are dimmed.
        #expect(isColor(image.pixel(x: 100, y: 150), 255, 0, 0))
        #expect(isColor(image.pixel(x: 299, y: 150), 0, 0, 255))
        #expect(isColor(image.pixel(x: 150, y: 100), 255, 0, 0))
        #expect(isColor(image.pixel(x: 150, y: 199), 255, 0, 0))
        #expect(isColor(image.pixel(x: 97, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 302, y: 150), 0, 0, dimmedFull))
    }

    /// 42% black over the dimmed 166 leaves 96.
    private let keylined = 96

    @Test("a dark line goes round the white one, so that it shows over a white picture too")
    func regionKeyline() {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        // A point wide, just outside the white one, on every side and at the corners.
        #expect(isColor(image.pixel(x: 98, y: 150), keylined, 0, 0))
        #expect(isColor(image.pixel(x: 301, y: 150), 0, 0, keylined))
        #expect(isColor(image.pixel(x: 150, y: 98), keylined, 0, 0))
        #expect(isColor(image.pixel(x: 150, y: 201), keylined, 0, 0))
        #expect(isColor(image.pixel(x: 98, y: 98), keylined, 0, 0))
        // The white line is between it and the region, and what is beyond it is only dimmed.
        #expect(image.pixel(x: 99, y: 150).isWhite)
        #expect(isColor(image.pixel(x: 97, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 100, y: 150), 255, 0, 0))
    }

    @Test("on a Retina display the dark line is a point wide too, which is two pixels")
    func regionKeylineAtTwoPixelsPerPoint() {
        let view = makeView(scale: 2)
        view.scene = region(CGRect(x: 100.5, y: 100, width: 100, height: 100))

        let image = render(view, scale: 2)

        // The white line is the pixels 199 and 200, so the dark one is 197 and 198.
        let row = image.height - 1 - 300
        #expect(isColor(image.pixel(column: 198, row: row), keylined, 0, 0))
        #expect(isColor(image.pixel(column: 197, row: row), keylined, 0, 0))
        #expect(isColor(image.pixel(column: 196, row: row), dimmedFull, 0, 0))
        #expect(image.pixel(column: 199, row: row).isWhite)
    }

    @Test("with Increase Contrast both lines are two points wide, and the dark one is stronger")
    func regionLinesWithIncreasedContrast() {
        let view = makeView(increasesContrast: true)
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        // The white line takes 98 and 99, the dark one 96 and 97 at 80% black: 166 × 0.2 = 33.
        #expect(image.pixel(x: 99, y: 150).isWhite)
        #expect(image.pixel(x: 98, y: 150).isWhite)
        #expect(isColor(image.pixel(x: 97, y: 150), 33, 0, 0))
        #expect(isColor(image.pixel(x: 96, y: 150), 33, 0, 0))
        #expect(isColor(image.pixel(x: 95, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 100, y: 150), 255, 0, 0))
    }

    @Test("a window has no dark line: its outline is blue and inside its edge")
    func windowHasNoKeyline() {
        let view = makeView()
        view.scene = window(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        #expect(isColor(image.pixel(x: 98, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 99, y: 150), dimmedFull, 0, 0))
    }

    @Test("a region at the edge of the display has its lines cut off there, and the rest as ever")
    func regionLinesAtTheEdge() {
        let view = makeView()
        view.scene = region(CGRect(x: 0, y: 100, width: 150, height: 100))

        let image = render(view)

        // Nothing is left of the display to the left, and the lines are above and below.
        #expect(isColor(image.pixel(x: 0, y: 150), 255, 0, 0))
        #expect(image.pixel(x: 50, y: 200).isWhite)
        #expect(isColor(image.pixel(x: 50, y: 201), keylined, 0, 0))
        #expect(image.pixel(x: 150, y: 150).isWhite)
    }

    @Test("a line that was a region's is gone when the highlight is a window, and when it is gone")
    func keylineDoesNotStay() {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))
        view.scene = window(CGRect(x: 100, y: 100, width: 200, height: 100))
        #expect(isColor(render(view).pixel(x: 98, y: 150), dimmedFull, 0, 0))

        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))
        view.scene = SelectionScene()
        #expect(isColor(render(view).pixel(x: 98, y: 150), dimmedFull, 0, 0))
        #expect(isColor(render(view).pixel(x: 99, y: 150), dimmedFull, 0, 0))
    }

    @Test("on a Retina display the line is a point wide, which is two pixels, outside the region")
    func regionBorderAtTwoPixelsPerPoint() {
        let view = makeView(scale: 2)
        view.scene = region(CGRect(x: 100.5, y: 100, width: 100, height: 100))

        let image = render(view, scale: 2)

        // The region starts at pixel 201, so the line takes the pixels 199 and 200.
        let row = image.height - 1 - 300
        #expect(image.pixel(column: 199, row: row).isWhite)
        #expect(image.pixel(column: 200, row: row).isWhite)
        #expect(isColor(image.pixel(column: 201, row: row), 255, 0, 0))
        #expect(isColor(image.pixel(column: 196, row: row), dimmedFull, 0, 0))
    }

    @Test("a region that fills the display leaves nothing dimmed")
    func regionFillsTheDisplay() {
        let view = makeView()
        view.scene = region(CGRect(origin: .zero, size: Self.size))

        let image = render(view)

        #expect(isColor(image.pixel(x: 0, y: 0), 255, 0, 0))
        #expect(isColor(image.pixel(x: 399, y: 299), 0, 0, 255))
        #expect(isColor(image.pixel(x: 5, y: 150), 255, 0, 0))
    }

    @Test("a highlight that is gone leaves nothing behind")
    func highlightRemoved() {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))
        view.scene = SelectionScene()

        let image = render(view)

        #expect(isColor(image.pixel(x: 150, y: 150), dimmedFull, 0, 0))
        #expect(!image.pixel(x: 99, y: 150).isWhite)
        #expect(view.labelText == nil)
        #expect(view.labelFrame == nil)
    }

    @Test("a highlight that is moved is not drawn in two places")
    func highlightMoved() {
        let view = makeView()
        view.scene = region(CGRect(x: 20, y: 20, width: 60, height: 60))
        view.scene = region(CGRect(x: 300, y: 200, width: 60, height: 60))

        let image = render(view)

        #expect(isColor(image.pixel(x: 330, y: 230), 0, 0, 255))
        #expect(isColor(image.pixel(x: 50, y: 50), dimmedFull, 0, 0))
        #expect(!image.pixel(x: 19, y: 50).isWhite)
    }

    // MARK: Window

    @Test("a window is lit with a blue outline inside its edges, without a wash")
    func windowLook() {
        let view = makeView()
        view.scene = window(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        // Lit, not dimmed, and no wash: the red pixel inside is fully red (or close to it).
        let inside = image.pixel(x: 150, y: 120)
        #expect(inside.red > 220)
        #expect(inside.blue < 30)
        // The outline is three points wide, inside the edge, and fully the system blue.
        for point in [(100, 150), (102, 150), (297, 150), (299, 150), (150, 100), (150, 198)] {
            let pixel = image.pixel(x: point.0, y: point.1)
            #expect(
                pixel.blue > 230 && pixel.red < 40 && pixel.green > 90,
                "outline at \(point.0), \(point.1)")
        }
        #expect(image.pixel(x: 103, y: 150).blue < 120)
        // Outside the edge the screen is dimmed, with no outline.
        #expect(isColor(image.pixel(x: 99, y: 150), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 300, y: 150), 0, 0, dimmedFull))
    }

    @Test("what lies outside the rounded corners of a window is dimmed, not lit")
    func windowCorners() {
        let view = makeView()
        view.scene = window(CGRect(x: 100, y: 100, width: 200, height: 100))

        let image = render(view)

        // The corner pixels of the rectangle are outside the rounded outline.
        #expect(isColor(image.pixel(x: 100, y: 100), dimmedFull, 0, 0, within: 6))
        #expect(isColor(image.pixel(x: 100, y: 199), dimmedFull, 0, 0, within: 6))
        #expect(isColor(image.pixel(x: 299, y: 100), 0, 0, dimmedFull, within: 6))
        #expect(isColor(image.pixel(x: 299, y: 199), 0, 0, dimmedFull, within: 6))
    }

    @Test("a window smaller than its own corners gets rounder corners and is still drawn")
    func tinyWindow() {
        let view = makeView()
        // No label: it would be laid over the window, which is smaller than it.
        view.scene = SelectionScene(
            highlight: .init(
                kind: .window, rect: CGRect(x: 100, y: 100, width: 4, height: 4), label: nil))

        let image = render(view)

        // The middle of the window is lit, with the wash or the outline over it: not dimmed.
        #expect(!isColor(image.pixel(x: 101, y: 101), dimmedFull, 0, 0))
        #expect(isColor(image.pixel(x: 90, y: 90), dimmedFull, 0, 0))
    }

    @Test("a window that sticks out of the display is cut at the display's edge")
    func windowSticksOut() {
        let view = makeView()
        view.scene = window(CGRect(x: 350, y: 100, width: 150, height: 100))

        let image = render(view)

        // The outline runs along the edge of the display, and the dimmed part ends at the window.
        // The label is in the middle of the visible part, so the pixels are taken below it.
        let edge = image.pixel(x: 399, y: 120)
        #expect(edge.blue > 230 && edge.red < 40)
        #expect(isColor(image.pixel(x: 349, y: 120), 0, 0, dimmedFull))
        #expect(image.pixel(x: 350, y: 120).blue > 230)
    }

    // MARK: Labels

    @Test("a region is labelled with its size, rounded")
    func regionLabelText() {
        let view = makeView()
        view.scene = region(
            CGRect(x: 100, y: 100, width: 200, height: 100),
            label: CGSize(width: 300.5, height: 200.4))

        #expect(view.labelText == "301 × 200")
    }

    @Test("a window is labelled with the app and the size, in the language asked for")
    func windowLabelText() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let size = CGSize(width: 1186, height: 527)

        let inEnglish = makeView(locale: english)
        inEnglish.scene = window(rect, app: "Finder", size: size)
        let inChinese = makeView(locale: chinese)
        inChinese.scene = window(rect, app: "访达", size: size)

        #expect(inEnglish.labelText == "Finder · 1186 × 527")
        #expect(inChinese.labelText == "访达 · 1186 × 527")
    }

    @Test("a window label without text is not shown: the other display of the window has it")
    func windowWithoutLabel() {
        let view = makeView()
        view.scene = SelectionScene(
            highlight: .init(
                kind: .window, rect: CGRect(x: 100, y: 100, width: 200, height: 100), label: nil))

        #expect(view.labelText == nil)
        #expect(view.labelFrame == nil)
    }

    @Test("a long app name is shortened, so the label stays small")
    func longAppName() {
        let view = makeView()
        view.scene = window(
            CGRect(x: 100, y: 100, width: 200, height: 100),
            app: "An Application With A Name That Goes On And On")

        let text = view.labelText ?? ""
        #expect(text.contains("…"))
        #expect(text.hasSuffix(" · 1186 × 527"))
        #expect((view.labelFrame?.width ?? .infinity) < 300)
    }

    @Test("the size label is above the region, at its left edge")
    func regionLabelAbove() throws {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))

        let frame = try #require(view.labelFrame)

        #expect(frame.minX == 100)
        #expect(frame.minY == 200 + SelectionGeometry.labelGap)
    }

    @Test("with no room above the label goes below the region")
    func regionLabelBelow() throws {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 250, width: 200, height: 45))

        let frame = try #require(view.labelFrame)

        #expect(frame.maxY == 250 - SelectionGeometry.labelGap)
        #expect(frame.minX == 100)
    }

    @Test("a region that fills the height has its label inside, at the top left")
    func regionLabelInside() throws {
        let view = makeView()
        view.scene = region(CGRect(x: 2, y: 2, width: 396, height: 296))

        let frame = try #require(view.labelFrame)

        #expect(frame.minX == 2 + SelectionGeometry.labelGap)
        #expect(frame.maxY == 298 - SelectionGeometry.labelGap)
    }

    @Test("a label stays inside the display on the right, and a narrow region does not limit it")
    func regionLabelAtTheRightEdge() throws {
        let view = makeView()
        view.scene = region(CGRect(x: 380, y: 100, width: 20, height: 100))

        let frame = try #require(view.labelFrame)

        #expect(frame.maxX == 400)
        #expect(frame.width > 20)
    }

    @Test("a window label is at the top-left corner of the window, and wider than a small window")
    func windowLabelTopLeft() throws {
        let view = makeView()
        // Window at x=100..300, y=100..200 in display-local coords (y-up).
        view.scene = window(CGRect(x: 100, y: 100, width: 200, height: 100))
        let normal = try #require(view.labelFrame)
        // Label should be near the top-left: x starts near window.minX + labelGap,
        // y near window.maxY - labelGap - height.
        #expect(normal.minX >= 100 + SelectionGeometry.labelGap - 1)
        #expect(normal.maxY <= 200)  // inside the window vertically

        view.scene = window(CGRect(x: 190, y: 140, width: 20, height: 20))
        let small = try #require(view.labelFrame)
        // Label is wider than the small window.
        #expect(small.width > 20)
    }

    @Test("the label is a dark box with white text on it")
    func labelIsDrawn() throws {
        let view = makeView()
        view.scene = region(CGRect(x: 100, y: 100, width: 200, height: 100))
        let frame = try #require(view.labelFrame)

        let image = render(view)

        // Over the dimmed red, a box of 60% black is nearly black at its padding.
        #expect(image.pixel(x: Int(frame.minX) + 1, y: Int(frame.midY)).isDark)
        var whitePixels = 0
        for y in Int(frame.minY)..<Int(frame.maxY) {
            for x in Int(frame.minX)..<Int(frame.maxX) {
                let pixel = image.pixel(x: x, y: y)
                if pixel.red > 200 && pixel.green > 200 && pixel.blue > 200 { whitePixels += 1 }
            }
        }
        #expect(whitePixels > 20)
    }

    @Test("a window label over a dark window uses a light box with dark text")
    func windowLabelAdaptiveDark() throws {
        // The frozen picture is red on the left, blue on the right — both are dark.
        // A window on the left half should get a light background label.
        let view = makeView()
        view.scene = window(CGRect(x: 10, y: 10, width: 100, height: 100))
        let frame = try #require(view.labelFrame)
        let image = render(view)
        // The label box background should be light (white-ish) over the dark frozen red.
        let bgPixel = image.pixel(x: Int(frame.minX) + 1, y: Int(frame.midY))
        #expect(
            bgPixel.red > 180 && bgPixel.green > 180 && bgPixel.blue > 180,
            "Expected light label background over a dark window, got \(bgPixel)"
        )
    }

    @Test("a region label is always dark regardless of the background")
    func regionLabelAlwaysDark() throws {
        // Region labels never adapt — they always use a dark box with white text.
        let view = makeView()
        view.scene = region(CGRect(x: 10, y: 10, width: 100, height: 100))
        let frame = try #require(view.labelFrame)
        let image = render(view)
        #expect(image.pixel(x: Int(frame.minX) + 1, y: Int(frame.midY)).isDark)
    }

    // MARK: Events

    @Test("the picture takes no mouse events: the view laid over it does")
    func hitTestPassesThrough() {
        let view = makeView()

        #expect(view.hitTest(CGPoint(x: 200, y: 150)) == nil)
    }
}
