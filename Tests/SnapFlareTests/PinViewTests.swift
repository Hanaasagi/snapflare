import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What a pin looks like, checked on pixels: where the controls are, which of them there are, and
/// that nothing is drawn over the picture at rest. The look of the parts, their icons and colors,
/// is for the previews. No window is created: the view is drawn into a bitmap.
@MainActor
@Suite("PinView")
struct PinViewTests {
    /// A pin showing a plain picture, white or black.
    private func picture(_ gray: CGFloat) -> PinPicture {
        let shot = PreviewShots.plain(gray)
        return PinPicture(
            shot: shot, png: EncodedPNG(shot), capturedAt: Date(),
            displaySize: CGSize(width: 300, height: 200), backingScale: 2)
    }

    private func render(
        _ look: PinLook, size: CGSize = CGSize(width: 300, height: 200), gray: CGFloat = 1
    ) -> NSBitmapImageRep {
        let host = NSHostingView(rootView: PinView(picture: picture(gray), look: look))
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        // One pixel to the point, whatever the screen the test runs on has, so that the numbers
        // below are the points of the layout.
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    /// How light a pixel is, 0 to 1, where (0, 0) is the top-left corner.
    private func lightness(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> CGFloat {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return -1 }
        return color.redComponent
    }

    private func alpha(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> CGFloat {
        bitmap.colorAt(x: x, y: y)?.alphaComponent ?? -1
    }

    // MARK: The picture

    @Test("a pin at rest is the picture, with nothing drawn over it")
    func atRest() {
        let bitmap = render(PinLook())
        for (x, y) in [(150, 100), (280, 11), (150, 170), (8, 8)] {
            #expect(lightness(bitmap, x, y) > 0.95, "(\(x), \(y))")
        }
    }

    @Test("the picture is faded while it is dragged out")
    func dragSource() {
        #expect(alpha(render(PinLook()), 150, 100) > 0.99)
        let faded = alpha(render(PinLook(isHovering: true, isDragSource: true)), 150, 100)
        #expect(abs(faded - PinAppearance.sourceOpacity) < 0.05)
    }

    @Test("the corners are rounded, so the picture does not reach into them")
    func roundedCorners() {
        let bitmap = render(PinLook())
        #expect(alpha(bitmap, 0, 0) < 0.1)
        #expect(alpha(bitmap, 299, 199) < 0.1)
        #expect(alpha(bitmap, 150, 100) > 0.99)
    }

    // MARK: Controls

    @Test("a full pin shows the unpin button in the top-right corner and the handle below")
    func fullControls() {
        let bitmap = render(PinLook(isHovering: true))
        // Inside the circle, above the icon in it.
        #expect(lightness(bitmap, 280, 11) < 0.5)
        // Not outside it.
        #expect(lightness(bitmap, 280, 36) > 0.95)
        #expect(lightness(bitmap, 262, 20) > 0.95)
        // The capsule of the handle, above its words.
        #expect(lightness(bitmap, 150, 170) < 0.5)
        #expect(lightness(bitmap, 150, 160) > 0.95)
        // The picture in between is the picture.
        #expect(lightness(bitmap, 150, 100) > 0.95)
    }

    @Test("a full pin marks its corners with an L that shows on a dark picture")
    func cornerMarks() {
        let bitmap = render(PinLook(isHovering: true), gray: 0)
        for corner in PinGeometry.Corner.allCases {
            let mark = PinAppearance.cornerMarkFrame(corner, in: CGSize(width: 300, height: 200))!
            // The middle of the leg that runs along the vertical edge of the pin.
            let x = Int(corner.isRight ? mark.maxX - 1 : mark.minX)
            let y = Int(corner.isTop ? mark.minY + 5 : mark.maxY - 5)
            #expect(lightness(bitmap, x, y) > 0.6, "\(corner)")
        }
        #expect(lightness(render(PinLook(), gray: 0), 5, 9) < 0.1)
    }

    @Test("a compact pin shows a button in the top-right and one in the bottom-right corner")
    func compactControls() {
        let bitmap = render(PinLook(isHovering: true), size: CGSize(width: 100, height: 60))
        #expect(lightness(bitmap, 86, 6) < 0.5)
        #expect(lightness(bitmap, 86, 38) < 0.5)
        // No capsule in the middle at the bottom.
        #expect(lightness(bitmap, 50, 48) > 0.95)
    }

    @Test("a pin too thin for buttons shows none, even to a pointer that is over it")
    func thinPin() {
        let bitmap = render(PinLook(isHovering: true), size: CGSize(width: 200, height: 24))
        for (x, y) in [(190, 12), (100, 12), (100, 20), (10, 12)] {
            #expect(lightness(bitmap, x, y) > 0.95, "(\(x), \(y))")
        }
    }

    @Test("the controls are not drawn while the pin is moved")
    func movingHidesControls() {
        let bitmap = render(PinLook(isHovering: true, isMoving: true))
        #expect(lightness(bitmap, 280, 11) > 0.95)
        #expect(lightness(bitmap, 150, 170) > 0.95)
    }

    // MARK: Percentage and badge

    @Test("the percentage is in the middle of the pin, while it is resized")
    func percent() {
        #expect(lightness(render(PinLook(percent: 75)), 134, 100) < 0.5)
        #expect(lightness(render(PinLook()), 134, 100) > 0.95)
    }

    @Test("a pin narrower than 80 points has no room for the percentage")
    func percentNeedsRoom() {
        let bitmap = render(PinLook(percent: 75), size: CGSize(width: 70, height: 60))
        #expect(lightness(bitmap, 19, 30) > 0.95)
    }

    @Test("the badge of a drop that was taken is in the top-left corner, with words if it has room")
    func dropBadge() {
        let wide = render(PinLook(showsDropBadge: true))
        // Above the check mark, and further right where only the words are.
        #expect(lightness(wide, 20, 11) < 0.5)
        #expect(lightness(wide, 50, 11) < 0.5)

        let narrow = render(
            PinLook(showsDropBadge: true), size: CGSize(width: 150, height: 100))
        #expect(lightness(narrow, 20, 11) < 0.5)
        #expect(lightness(narrow, 50, 11) > 0.95)
    }

    @Test(
        "the badge of a drop that was taken shows on a pin that is not hovered, and on one that is")
    func dropBadgeWithControls() {
        #expect(lightness(render(PinLook(isHovering: true, showsDropBadge: true)), 20, 11) < 0.5)
        #expect(lightness(render(PinLook(isHovering: true, showsDropBadge: true)), 280, 11) < 0.5)
    }

    // MARK: Room for words

    private func width(of view: some View, locale: String) -> CGFloat {
        let host = NSHostingView(rootView: view.environment(\.locale, Locale(identifier: locale)))
        return host.fittingSize.width
    }

    @Test("the words of the badge fit before the unpin button on the narrowest pin that has them")
    func badgeWordsFit() {
        let free =
            PinControls.droppedBadgeTextMinimumWidth
            - PinControls.fullInset - PinControls.unpinDiameter - 8 - PinControls.fullInset
        for locale in ["en", "zh-Hans"] {
            let badge = width(
                of: PinDropBadge(style: .text, diameter: PinControls.unpinDiameter), locale: locale)
            #expect(badge > PinControls.unpinDiameter, "\(locale)")
            #expect(badge <= free, "\(locale): \(badge) > \(free)")
        }
    }

    @Test("the icon and the words of the handle fit in it, with room for its round ends")
    func handleWordsFit() {
        let roundEnds: CGFloat = 8
        for locale in ["en", "zh-Hans"] {
            let label = width(of: PinHandleLabel(), locale: locale)
            #expect(label <= PinControls.handleSize.width - 2 * roundEnds, "\(locale): \(label)")
        }
    }

    // MARK: The layer

    @Test("the picture is the contents of a layer, stretched to the pin")
    func pictureLayer() throws {
        let view = PinPictureLayerView()
        let image = TestImages.redBlue(width: 10, height: 10)
        view.image = image
        let layer = try #require(view.layer)
        #expect((layer.contents as AnyObject?) === image)
        #expect(layer.contentsGravity == .resize)
        // A pin that is larger than its picture is not made sharper by it, only smoother.
        #expect(layer.magnificationFilter == .linear)
    }
}
