import CoreGraphics
import SwiftUI
import Testing

@testable import SnapFlare

/// The look of the thumbnail, checked on the pixels of an offscreen rendering. The overall look
/// (corner radius, shadow, how much the image dims) is for the previews to settle; these tests pin
/// what must hold whatever the look is: the size, the crop, and what shows when.
@MainActor
@Suite("ThumbnailView")
struct ThumbnailViewTests {
    /// The pixels of a rendered view, to look at single points. `y` counts from the top.
    private struct Pixels {
        let width: Int
        let height: Int
        private let bytes: [UInt8]

        init(_ image: CGImage) {
            width = image.width
            height = image.height
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(
                    image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            self.bytes = bytes
        }

        struct Color {
            var red: Double
            var green: Double
            var blue: Double
            var alpha: Double
            var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
        }

        /// The color at a point, with the alpha taken out again.
        func color(x: Int, y: Int) -> Color {
            let start = (y * width + x) * 4
            let alpha = Double(bytes[start + 3]) / 255
            func component(_ offset: Int) -> Double {
                alpha == 0 ? 0 : min(1, Double(bytes[start + offset]) / 255 / alpha)
            }
            return Color(
                red: component(0), green: component(1), blue: component(2), alpha: alpha)
        }

        /// How many pixels in a rectangle look clearly different from the same ones in `other`.
        func differingPixels(from other: Pixels, x: Range<Int>, y: Range<Int>) -> Int {
            var count = 0
            for row in y {
                for column in x {
                    let difference =
                        abs(
                            color(x: column, y: row).luminance
                                - other.color(x: column, y: row).luminance)
                    if difference > 0.1 { count += 1 }
                }
            }
            return count
        }

        /// The darkest and the brightest luminance within a rectangle of points.
        func luminanceRange(x: ClosedRange<Int>, y: ClosedRange<Int>) -> (min: Double, max: Double)
        {
            var low = Double.infinity
            var high = -Double.infinity
            for row in y {
                for column in x {
                    let luminance = color(x: column, y: row).luminance
                    low = Swift.min(low, luminance)
                    high = Swift.max(high, luminance)
                }
            }
            return (low, high)
        }
    }

    /// A screenshot of one color, `width` by `height` pixels.
    private static func solid(
        _ gray: Double, width: Int = 600, height: Int = 400, scale: CGFloat = 2
    ) -> Shot {
        bands([(gray, gray, gray, 0..<width)], width: width, height: height, scale: scale)
    }

    /// A screenshot made of vertical bands, each with a color and the pixel columns it covers.
    private static func bands(
        _ bands: [(Double, Double, Double, Range<Int>)], width: Int, height: Int,
        scale: CGFloat = 1
    ) -> Shot {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (red, green, blue, columns) in bands {
            context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            context.fill(
                CGRect(x: columns.lowerBound, y: 0, width: columns.count, height: height))
        }
        return Shot(image: context.makeImage()!, scale: scale)
    }

    private func render(_ shot: Shot, hovering: Bool = false) throws -> Pixels {
        let renderer = ImageRenderer(content: ThumbnailView(shot: shot, isHovering: hovering))
        renderer.scale = 1
        return Pixels(try #require(renderer.cgImage))
    }

    @Test(
        "the thumbnail is as large as the box of its screenshot",
        arguments: [
            // A whole display, 1470 x 956 points.
            (1470, 956, 1.0, 200, 130),
            // About 32:9, the widest real display shape.
            (1280, 360, 1.0, 200, 56),
            // A portrait display, 956 x 1470 points.
            (956, 1470, 1.0, 85, 130),
            // A tiny image, 20 x 20 points on a 2x display, raised to the floor.
            (40, 40, 2.0, 56, 56),
        ])
    func size(width: Int, height: Int, scale: Double, expectedWidth: Int, expectedHeight: Int)
        throws
    {
        let shot = Self.solid(0.5, width: width, height: height, scale: CGFloat(scale))

        let pixels = try render(shot)

        #expect(pixels.width == expectedWidth)
        #expect(pixels.height == expectedHeight)
    }

    @Test("the image fills the box from its center, cropped rather than stretched or letterboxed")
    func centeredCrop() throws {
        // 300 x 50 points: fitted, 200 x 56. Scaled to fill, the height of 50 becomes 56 and the
        // width 336, so the middle 200 of 336 show. Stretched to 200 wide, the bands would sit
        // elsewhere: the point at 75 would be red and the one at 125 blue.
        let shot = Self.bands(
            [(1, 0, 0, 0..<120), (0, 1, 0, 120..<180), (0, 0, 1, 180..<300)],
            width: 300, height: 50)

        let pixels = try render(shot)

        #expect(pixels.width == 200)
        #expect(pixels.height == 56)
        // Low in the thumbnail, below the badge.
        let row = pixels.height - 12
        let left = pixels.color(x: 40, y: row)
        let nearLeft = pixels.color(x: 75, y: row)
        let nearRight = pixels.color(x: 125, y: row)
        let right = pixels.color(x: 160, y: row)
        #expect(left.red > 0.9 && left.green < 0.1 && left.blue < 0.1)
        #expect(nearLeft.green > 0.9 && nearLeft.red < 0.1 && nearLeft.blue < 0.1)
        #expect(nearRight.green > 0.9 && nearRight.red < 0.1 && nearRight.blue < 0.1)
        #expect(right.blue > 0.9 && right.red < 0.1 && right.green < 0.1)
        // No bar above or below the picture.
        #expect(pixels.color(x: 100, y: 2).alpha > 0.99)
        #expect(pixels.color(x: 100, y: pixels.height - 3).alpha > 0.99)
        #expect(pixels.color(x: 100, y: 2).green > 0.9)
    }

    @Test("the picture alone, which is the drag image, is cropped the same way and has no badge")
    func pictureAlone() throws {
        let bands = Self.bands(
            [(1, 0, 0, 0..<120), (0, 1, 0, 120..<180), (0, 0, 1, 180..<300)],
            width: 300, height: 50)
        let renderer = ImageRenderer(content: ThumbnailPicture(shot: bands))
        renderer.scale = 1
        let cropped = Pixels(try #require(renderer.cgImage))
        let whiteRenderer = ImageRenderer(content: ThumbnailPicture(shot: Self.solid(1)))
        whiteRenderer.scale = 1
        let white = Pixels(try #require(whiteRenderer.cgImage))

        #expect(cropped.width == 200)
        #expect(cropped.height == 56)
        #expect(cropped.color(x: 75, y: 44).green > 0.9)
        #expect(cropped.color(x: 125, y: 44).green > 0.9)
        #expect(white.luminanceRange(x: 6...70, y: 6...24).min > 0.95)
    }

    @Test("the corners are rounded, so the window behind the thumbnail can show through")
    func roundedCorners() throws {
        let pixels = try render(Self.solid(0.5))

        #expect(pixels.color(x: 0, y: 0).alpha < 0.1)
        #expect(pixels.color(x: pixels.width - 1, y: pixels.height - 1).alpha < 0.1)
        #expect(pixels.color(x: pixels.width / 2, y: pixels.height / 2).alpha > 0.99)
    }

    @Test("hovering dims the image, but does not hide it")
    func hoverDims() throws {
        let shot = Self.solid(1)
        let atRest = try render(shot).color(x: 100, y: 80).luminance
        let hovered = try render(shot, hovering: true).color(x: 100, y: 80).luminance

        #expect(atRest > 0.95)
        #expect(hovered < atRest - 0.1)
        #expect(hovered > 0.3)
    }

    @Test("the close button shows only while hovering, where the hit area of the click expects it")
    func closeButton() throws {
        let shot = Self.solid(1)
        let atRest = try render(shot)
        let hovered = try render(shot, hovering: true)
        // The center of the button as geometry has it, turned from AppKit's bottom-left origin
        // to the top-left origin of the pixels. A point to the side of the center avoids the
        // glyph in the middle of the button.
        let bounds = CGRect(x: 0, y: 0, width: atRest.width, height: atRest.height)
        let button = ThumbnailGeometry.closeButtonFrame(in: bounds)
        let insideX = Int(button.midX) - 6
        let y = Int(bounds.height - button.midY)
        // In the gap between the close button and the pin button, which is to its left.
        let outsideX = Int(button.minX) - 2

        let buttonAtRest = atRest.color(x: insideX, y: y).luminance
        let buttonHovered = hovered.color(x: insideX, y: y).luminance
        let besideHovered = hovered.color(x: outsideX, y: y).luminance

        #expect(buttonAtRest > 0.95)
        #expect(abs(buttonHovered - besideHovered) > 0.2)
    }

    @Test("the badge sits in the top left corner, and is readable on a white and on a black image")
    func badge() throws {
        let white = try render(Self.solid(1))
        let black = try render(Self.solid(0))
        let corner = (x: 6...70, y: 6...24)
        let farCorner = (x: (white.width - 70)...(white.width - 6), y: 6...24)

        // On white, the badge is darker than the image around it; on black, its text is brighter.
        #expect(white.luminanceRange(x: corner.x, y: corner.y).min < 0.6)
        #expect(black.luminanceRange(x: corner.x, y: corner.y).max > 0.7)
        // Nothing is drawn in the opposite corner while not hovering.
        #expect(white.luminanceRange(x: farCorner.x, y: farCorner.y).min > 0.95)
        #expect(black.luminanceRange(x: farCorner.x, y: farCorner.y).max < 0.05)
        // The badge keeps its distance from the edges: just outside it the image shows.
        #expect(white.color(x: 3, y: 15).luminance > 0.95)
        #expect(white.color(x: 40, y: 3).luminance > 0.95)
    }

    @Test("the badge has its text from 136 points wide on, and is only a check mark below")
    func badgeTextLimit() throws {
        for (width, hasText) in [(136, true), (135, false)] {
            let shot = Self.solid(1, width: width, height: 80, scale: 1)
            let english = try render(shot, language: "en")
            let chinese = try render(shot, language: "zh-Hans")

            #expect(english.width == width)
            let differing = english.differingPixels(
                from: chinese, x: 0..<english.width, y: 0..<english.height)
            #expect(hasText ? differing > 20 : differing == 0, "\(width)")
        }
    }

    private func render(_ shot: Shot, hovering: Bool = false, language: String) throws -> Pixels {
        let content = ThumbnailView(shot: shot, isHovering: hovering)
            .environment(\.locale, Locale(identifier: language))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        return Pixels(try #require(renderer.cgImage))
    }

    @Test("the badge says something different in English and in Chinese, and nothing else changes")
    func badgeFollowsTheLanguage() throws {
        let english = try render(Self.solid(1), language: "en")
        let chinese = try render(Self.solid(1), language: "zh-Hans")

        // A key that is missing from the catalog would show as the key itself in both languages.
        let inBadge = english.differingPixels(from: chinese, x: 0..<english.width, y: 0..<30)
        #expect(inBadge > 20)
        let below = english.differingPixels(
            from: chinese, x: 0..<english.width, y: 30..<english.height)
        #expect(below == 0)
    }

    @Test("a hovered thumbnail says to click to edit in its middle, in the language of the app")
    func editHint() throws {
        let shot = Self.solid(1)
        let english = try render(shot, hovering: true, language: "en")
        let chinese = try render(shot, hovering: true, language: "zh-Hans")
        let atRest = try render(shot, language: "en")
        let atRestChinese = try render(shot, language: "zh-Hans")

        // Below the badge and the close button, which are in the top 30 points.
        let below = (x: 0..<english.width, y: 30..<english.height)
        #expect(english.differingPixels(from: chinese, x: below.x, y: below.y) > 20)
        #expect(atRest.differingPixels(from: atRestChinese, x: below.x, y: below.y) == 0)
        // On a pill that is dark on the dimmed white image, with white text on it.
        let middle = (x: (english.width / 2 - 25)...(english.width / 2 + 25), y: 55...75)
        let range = english.luminanceRange(x: middle.x, y: middle.y)
        #expect(range.min < 0.5)
        #expect(range.max > 0.9)
    }

    @Test(
        "the hint is only there when the thumbnail is 120 × 80 points or more",
        arguments: [
            (200, 130, true), (120, 80, true), (119, 80, false), (120, 79, false),
            (200, 56, false), (56, 56, false),
        ])
    func editHintNeedsRoom(width: Int, height: Int, shown: Bool) throws {
        let shot = Self.solid(1, width: width, height: height, scale: 1)
        let english = try render(shot, hovering: true, language: "en")
        let chinese = try render(shot, hovering: true, language: "zh-Hans")

        let differing = english.differingPixels(
            from: chinese, x: 0..<english.width, y: 30..<english.height)
        #expect(shown ? differing > 20 : differing == 0)
    }

    /// A portrait screenshot (85 points wide) and the smallest one (56 points wide).
    private static let narrowShots: [(width: Int, height: Int)] = [(956, 1470), (20, 20)]

    @Test("a narrow thumbnail has no room for the text, so its badge is only the check mark")
    func narrowBadgeHasNoText() throws {
        for size in Self.narrowShots {
            let shot = Self.solid(1, width: size.width, height: size.height, scale: 1)
            let english = try render(shot, language: "en")
            let chinese = try render(shot, language: "zh-Hans")

            #expect(english.width < 136)
            #expect(
                english.differingPixels(from: chinese, x: 0..<english.width, y: 0..<english.height)
                    == 0)
            // The check mark is still there: dark disc on the white image.
            #expect(english.luminanceRange(x: 6...26, y: 6...26).min < 0.6, "\(size)")
        }
    }

    @Test("the pin button shows only while hovering, to the left of the close button")
    func pinButton() throws {
        let shot = Self.solid(1)
        let atRest = try render(shot)
        let hovered = try render(shot, hovering: true)
        // A point to the side of the center avoids the glyph in the middle of the button.
        let bounds = CGRect(x: 0, y: 0, width: atRest.width, height: atRest.height)
        let button = ThumbnailGeometry.pinButtonFrame(in: bounds)
        let close = ThumbnailGeometry.closeButtonFrame(in: bounds)
        let insideX = Int(button.midX) - 6
        let y = Int(bounds.height - button.midY)

        #expect(button.maxX + ThumbnailGeometry.pinButtonGap == close.minX)
        #expect(atRest.color(x: insideX, y: y).luminance > 0.95)
        #expect(hovered.color(x: insideX, y: y).luminance < 0.5)
        // The dimmed image shows between the two buttons.
        #expect(hovered.color(x: Int((button.maxX + close.minX) / 2), y: y).luminance > 0.6)
    }

    @Test(
        "on a narrow thumbnail the badge and the two buttons sit side by side, not on top of each other"
    )
    func buttonsAndBadgeDoNotOverlap() throws {
        for size in Self.narrowShots {
            let shot = Self.solid(1, width: size.width, height: size.height, scale: 1)
            let hovered = try render(shot, hovering: true)
            let bounds = CGRect(x: 0, y: 0, width: hovered.width, height: hovered.height)
            let pin = ThumbnailGeometry.pinButtonFrame(in: bounds)
            let close = ThumbnailGeometry.closeButtonFrame(in: bounds)
            // The row through the middle of them. The samples in the discs are off their
            // centers, which are white glyphs; between them the dimmed image shows.
            let row = 16
            let pinDisc = hovered.color(x: Int(pin.midX) - 6, y: row).luminance
            let closeDisc = hovered.color(x: Int(close.midX) - 6, y: row).luminance
            let between = hovered.color(x: Int((pin.maxX + close.minX) / 2), y: row).luminance

            #expect(pinDisc < 0.5, "\(size)")
            #expect(closeDisc < 0.5, "\(size)")
            #expect(between > 0.6, "\(size)")

            // The check mark of the badge is to the left of the pin button, where there is room
            // for it. The smallest thumbnail has none: its pin button is where the badge was.
            if size.width >= Int(ThumbnailGeometry.badgeCheckMinimumWidth) {
                let badgeDisc = hovered.color(x: 8, y: row).luminance
                let gap = hovered.color(x: Int((26 + pin.minX) / 2), y: row).luminance
                #expect(badgeDisc < 0.5, "\(size)")
                #expect(gap > 0.6, "\(size)")
            }
        }
    }

    // MARK: The pictures on the buttons

    @Test("the pin button and the close button show the pictures of the bars, white on their discs")
    func buttonsShowThePicturesOfTheBars() throws {
        let hovered = try #require(
            RenderedImage(ThumbnailView(shot: Self.solid(1), isHovering: true)))
        let bounds = CGRect(x: 0, y: 0, width: hovered.width, height: hovered.height)
        let pin = ThumbnailGeometry.pinButtonFrame(in: bounds)
        let close = ThumbnailGeometry.closeButtonFrame(in: bounds)

        // The same thumbnail, dimmed as it is under the pointer, with the discs drawn by hand and
        // the pictures of the bars on them.
        func disc(_ icon: EditorIcon, at frame: CGRect) -> some View {
            EditorIconView(icon: icon, size: ThumbnailView.glyphSize)
                .foregroundStyle(.white)
                .frame(width: frame.width, height: frame.height)
                .background(Circle().fill(Color.black.opacity(ThumbnailView.chromeOpacity)))
                .position(x: frame.midX, y: bounds.height - frame.midY)
        }
        let reference = try #require(
            RenderedImage(
                ZStack(alignment: .topLeading) {
                    Color.white
                    Color.black.opacity(0.3)
                    disc(.pin, at: pin)
                    disc(.cancel, at: close)
                }
                .frame(width: bounds.width, height: bounds.height)))

        #expect(hovered.differences(from: reference, in: pin) == 0)
        #expect(hovered.differences(from: reference, in: close) == 0)
        // 14 points in a disc of 20: a line of 1.2 points, the weight of the symbols beside it.
        #expect(ThumbnailView.glyphSize == 14)
    }
}
