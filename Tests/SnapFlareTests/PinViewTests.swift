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

    /// How different the same pixel is in two bitmaps: the sum over red, green and blue.
    private func difference(
        _ a: NSBitmapImageRep, _ b: NSBitmapImageRep, _ x: Int, _ y: Int
    ) -> CGFloat {
        guard let first = a.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
            let second = b.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
        else { return .infinity }
        return abs(first.redComponent - second.redComponent)
            + abs(first.greenComponent - second.greenComponent)
            + abs(first.blueComponent - second.blueComponent)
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

    @Test("the corners of a pin are not marked: they are the picture, hovered or not")
    func noCornerMarks() {
        let bitmap = render(PinLook(isHovering: true), gray: 0)
        // Where the legs of an L, 4 points from the two edges, were drawn once.
        let points = [
            (9, 4), (4, 9), (290, 4), (295, 9), (9, 195), (4, 190), (290, 195), (295, 190),
        ]
        for (x, y) in points {
            #expect(lightness(bitmap, x, y) < 0.1, "(\(x), \(y))")
        }
    }

    // MARK: Border

    @Test("a pin the pointer is over has a border, light outside and dark inside")
    func hoverBorder() {
        // On a dark picture the light line shows, on a light one the dark line.
        let dark = render(PinLook(isHovering: true), gray: 0)
        let light = render(PinLook(isHovering: true), gray: 1)
        let outer = [(150, 0), (150, 199), (0, 100), (299, 100), (150, 1), (150, 198)]
        for (x, y) in outer {
            #expect(lightness(dark, x, y) > 0.6, "light line (\(x), \(y))")
        }
        let inner = [(150, 2), (150, 197), (2, 100), (297, 100)]
        for (x, y) in inner {
            #expect(lightness(light, x, y) < 0.7, "dark line (\(x), \(y))")
        }
        // Inside the border it is the picture.
        #expect(lightness(dark, 150, 5) < 0.1)
        #expect(lightness(light, 150, 5) > 0.95)
        // At rest, there is only a hairline.
        #expect(lightness(render(PinLook(), gray: 0), 150, 0) < 0.3)
        #expect(lightness(render(PinLook(), gray: 1), 150, 2) > 0.95)
    }

    @Test("a pin that is moved keeps its border, and one that is dragged out has none")
    func borderWhileMovedAndDragged() {
        #expect(lightness(render(PinLook(isHovering: true, isMoving: true), gray: 0), 150, 0) > 0.6)
        let dragged = render(PinLook(isHovering: true, isDragSource: true), gray: 0)
        #expect(lightness(dragged, 150, 0) < 0.3)
    }

    @Test("the corner under the pointer lights up in the accent color, along the border")
    func cornerZone() {
        let plain = render(PinLook(isHovering: true))
        let lit = render(PinLook(isHovering: true, zone: .corner(.bottomRight)))
        // The two legs of the corner, on the border.
        #expect(difference(lit, plain, 298, 188) > 0.3)
        #expect(difference(lit, plain, 288, 198) > 0.3)
        // And only there: the other corners and the edges are as they were.
        for (x, y) in [(298, 12), (1, 12), (1, 188), (150, 198), (298, 100), (150, 100)] {
            #expect(difference(lit, plain, x, y) < 0.01, "(\(x), \(y))")
        }
        // A corner of a compact pin lights up as well.
        let small = CGSize(width: 100, height: 60)
        #expect(
            difference(
                render(PinLook(isHovering: true, zone: .corner(.topLeft)), size: small),
                render(PinLook(isHovering: true), size: small), 1, 6) > 0.3)
        // Nothing lights up where the pointer is not.
        #expect(
            difference(render(PinLook(zone: .corner(.bottomRight))), render(PinLook()), 298, 188)
                < 0.01)
    }

    @Test("the edge under the pointer lights up in the accent color, along the border")
    func edgeZone() {
        let plain = render(PinLook(isHovering: true))
        // The pin is 300 × 200, and its edges run between the 14 point corners.
        let lit: [(PinGeometry.Edge, [(Int, Int)])] = [
            (.right, [(298, 100), (298, 40), (298, 160)]),
            (.left, [(1, 100), (1, 40), (1, 160)]),
            (.top, [(150, 1), (60, 1), (240, 1)]),
            (.bottom, [(150, 198), (60, 198), (240, 198)]),
        ]
        for (edge, points) in lit {
            let bitmap = render(PinLook(isHovering: true, zone: .edge(edge)))
            for (x, y) in points {
                #expect(difference(bitmap, plain, x, y) > 0.3, "\(edge) (\(x), \(y))")
            }
        }
        // Only that edge: not the corners at its ends, the other edges or the picture.
        let right = render(PinLook(isHovering: true, zone: .edge(.right)))
        for (x, y) in [(298, 12), (298, 188), (1, 100), (150, 1), (150, 198), (150, 100)] {
            #expect(difference(right, plain, x, y) < 0.01, "(\(x), \(y))")
        }
        // An edge of a compact pin lights up as well, and nothing does where the pointer is not.
        let small = CGSize(width: 100, height: 60)
        #expect(
            difference(
                render(PinLook(isHovering: true, zone: .edge(.right)), size: small),
                render(PinLook(isHovering: true), size: small), 98, 30) > 0.3)
        #expect(
            difference(render(PinLook(zone: .edge(.right))), render(PinLook()), 298, 100) < 0.01)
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

    @Test("a pin that is stretched says two percentages, in a capsule that is wider")
    func stretchedPercent() {
        // "75% × 50%" reaches further out from the middle than "75%" does.
        #expect(lightness(render(PinLook(percent: 75, heightPercent: 50)), 118, 100) < 0.5)
        #expect(lightness(render(PinLook(percent: 75)), 118, 100) > 0.95)
        // And the single one is still where it was.
        #expect(lightness(render(PinLook(percent: 75)), 134, 100) < 0.5)
    }

    @Test("two percentages need 120 points of width, and one needs 80")
    func stretchedPercentNeedsRoom() {
        let two = PinLook(percent: 75, heightPercent: 50)
        let size = CGSize(width: 110, height: 60)
        #expect(lightness(render(two, size: size), 38, 30) > 0.95)
        // The pin has room for one.
        #expect(lightness(render(PinLook(percent: 75), size: size), 38, 30) < 0.5)
        // From 120 it has room for two.
        let wide = CGSize(width: 120, height: 60)
        #expect(lightness(render(two, size: wide), 28, 30) < 0.5)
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

    // MARK: The cross of the unpin button

    /// The pin drawn at `scale` pixels to the point, for what is thinner than a pixel at one.
    private func renderScaled(
        _ look: PinLook, size: CGSize, scale: Int = 4
    ) -> NSBitmapImageRep {
        let host = NSHostingView(rootView: PinView(picture: picture(1), look: look))
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
            pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)!
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    /// How light the pixel at `point` is, in points counted from the top left.
    private func lightness(_ bitmap: NSBitmapImageRep, at point: CGPoint, scale: Int = 4)
        -> CGFloat
    {
        lightness(bitmap, Int(point.x * CGFloat(scale)), Int(point.y * CGFloat(scale)))
    }

    @Test(
        "the unpin button is the cross of the bars, white on its disc, on a large pin and a small")
    func unpinIsACross() throws {
        for size in [CGSize(width: 300, height: 200), CGSize(width: 100, height: 60)] {
            let bitmap = renderScaled(PinLook(isHovering: true), size: size)
            let frame = try #require(PinControls.unpinFrame(in: CGRect(origin: .zero, size: size)))
            let center = CGPoint(x: frame.midX, y: size.height - frame.midY)
            let arm = frame.width * 0.15
            // On the two diagonals there is ink, and between them the disc shows: a pin that is
            // slashed, or any other picture, does not have both.
            for (across, down) in [(1.0, 1.0), (1, -1), (-1, 1), (-1, -1)] {
                let point = CGPoint(x: center.x + across * arm, y: center.y + down * arm)
                #expect(lightness(bitmap, at: point) > 0.65, "ink at \(point) on \(size)")
            }
            for (across, down) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                let point = CGPoint(x: center.x + across * arm, y: center.y + down * arm)
                #expect(lightness(bitmap, at: point) < 0.5, "disc at \(point) on \(size)")
            }
        }
    }

    // MARK: The breathing border of a pin that arrived

    private func arriving(after elapsed: TimeInterval, reducesMotion: Bool = false) -> PinLook {
        PinLook(
            arrival: PinArrival(
                startedAt: Date().addingTimeInterval(-elapsed), reducesMotion: reducesMotion))
    }

    /// The middle of each side, one point in: on the border and not in a corner.
    private let sides = [(1, 100), (298, 100), (150, 1), (150, 198)]

    @Test("at the top of the breath the border of a new pin shows")
    func arrivalBorderAtThePeaks() {
        let resting = render(PinLook())
        for breath in 0..<PinArrivalPulse.breaths {
            let elapsed =
                (Double(breath) + PinArrivalPulse.riseShare) * PinArrivalPulse.period
            let bitmap = render(arriving(after: elapsed))
            for (x, y) in sides {
                #expect(difference(bitmap, resting, x, y) > 0.5, "breath \(breath) at (\(x), \(y))")
            }
        }
    }

    @Test("the border shows on a picture that is the accent color itself, by its light line")
    func arrivalBorderOnTheAccentColor() throws {
        let accent = try #require(NSColor.controlAccentColor.usingColorSpace(.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(accent.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        let shot = Shot(image: try #require(context.makeImage()), scale: 2)
        let size = CGSize(width: 300, height: 200)
        func bitmap(_ look: PinLook) -> NSBitmapImageRep {
            let picture = PinPicture(
                shot: shot, png: EncodedPNG(shot), capturedAt: Date(), displaySize: size,
                backingScale: 2)
            let host = NSHostingView(rootView: PinView(picture: picture, look: look))
            host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 200, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)!
            bitmap.size = size
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return bitmap
        }
        let resting = bitmap(PinLook())
        let peak = bitmap(arriving(after: PinArrivalPulse.period / 2))
        // The ring is the color of the picture, and the line inside it is not.
        for (x, y) in [(3, 100), (296, 100), (150, 3), (150, 196)] {
            #expect(difference(peak, resting, x, y) > 0.5, "(\(x), \(y))")
        }
    }

    @Test("the border is drawn along the edge: the middle of the picture is the picture")
    func arrivalBorderStaysAtTheEdge() {
        let resting = render(PinLook())
        let bitmap = render(arriving(after: PinArrivalPulse.period / 2))
        for (x, y) in [(150, 100), (60, 100), (240, 100), (150, 60), (150, 140)] {
            #expect(difference(bitmap, resting, x, y) < 0.01, "(\(x), \(y))")
        }
    }

    @Test("when the last breath is over the pin is as it is at rest, and stays so")
    func arrivalIsOver() {
        let resting = render(PinLook())
        for elapsed in [PinArrivalPulse.duration() + 0.5, 30] {
            let bitmap = render(arriving(after: elapsed))
            for (x, y) in sides + [(150, 100), (2, 2)] {
                #expect(difference(bitmap, resting, x, y) < 0.01, "\(elapsed) (\(x), \(y))")
            }
        }
    }

    @Test("with Reduce Motion the border has one slow breath and is gone when it is over")
    func arrivalWithReducedMotion() {
        let resting = render(PinLook())
        let peak = render(
            arriving(
                after: PinArrivalPulse.reducedPeriod * PinArrivalPulse.riseShare,
                reducesMotion: true))
        for (x, y) in sides {
            #expect(difference(peak, resting, x, y) > 0.5, "(\(x), \(y))")
        }
        // When its own slow breath is over, the border is gone; the usual one is over too when
        // its time is up. The reduced breath is the slower of the two (`PinArrivalTests`).
        let later = render(
            arriving(after: PinArrivalPulse.reducedPeriod + 0.5, reducesMotion: true))
        for (x, y) in sides {
            #expect(difference(later, resting, x, y) < 0.01, "(\(x), \(y))")
        }
        let usual = render(arriving(after: PinArrivalPulse.duration() + 0.5))
        for (x, y) in sides {
            #expect(difference(usual, resting, x, y) < 0.01, "(\(x), \(y))")
        }
    }

    @Test("a pin the pointer is on shows its controls while it breathes, and the picture is left")
    func controlsStayOnABreathingPin() {
        let bitmap = render(
            PinLook(
                isHovering: true,
                arrival: PinArrival(
                    startedAt: Date().addingTimeInterval(-PinArrivalPulse.period / 2))
            ))
        // The unpin button and the handle are drawn over the border, so they stay readable.
        #expect(lightness(bitmap, 280, 11) < 0.5)
        #expect(lightness(bitmap, 150, 170) < 0.5)
        #expect(lightness(bitmap, 150, 100) > 0.95)
    }

    @Test("the breathing border is under the controls: they cover it as they cover the picture")
    func arrivalIsUnderTheControls() throws {
        let size = CGSize(width: 300, height: 200)
        let frame = try #require(PinControls.unpinFrame(in: CGRect(origin: .zero, size: size)))
        let scale = 4
        let breathing = PinArrival(
            startedAt: Date().addingTimeInterval(-PinArrivalPulse.period / 2))
        let light = renderScaled(PinLook(arrival: breathing), size: size, scale: scale)
        let both = renderScaled(
            PinLook(isHovering: true, arrival: breathing), size: size, scale: scale)
        // Nine points above the middle of the unpin button, which is on the disc and not on the
        // cross, and is near enough to the edge for the light to reach it.
        let x = Int(frame.midX) * scale
        let y = Int(size.height - frame.midY - 9) * scale
        func colors(_ bitmap: NSBitmapImageRep) throws -> [CGFloat] {
            let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            return [color.redComponent, color.greenComponent, color.blueComponent]
        }
        let lit = try colors(light)
        let covered = try colors(both)
        // The disc lets this much of what is under it through: the picture, and the light on it.
        // With the light over the disc, the light would show in full.
        let through = 1 - PinAppearance.chromeOpacity
        #expect(lit.contains { $0 < 0.99 }, "the light does not reach \(lit)")
        for (under, over) in zip(lit, covered) {
            #expect(abs(under * through - over) < 0.02, "\(lit) \(covered)")
        }
    }

    @Test("the border grows brighter as a breath rises, and fainter as it falls")
    func arrivalRisesAndFalls() {
        let resting = render(PinLook())
        func brightness(at elapsed: TimeInterval) -> CGFloat {
            difference(render(arriving(after: elapsed)), resting, 1, 100)
        }
        let period = PinArrivalPulse.period
        // The moments keep off the very top of the breath: the view is drawn a moment after the
        // look was made, and the order of these holds for a delay of up to a tenth of a second.
        let rising = [0.08, 0.2, 0.35, 0.55].map { brightness(at: $0 * period) }
        let falling = [0.75, 0.85, 0.95].map { brightness(at: $0 * period) }
        #expect(zip(rising, rising.dropFirst()).allSatisfy { $0 < $1 }, "\(rising)")
        #expect(zip(falling, falling.dropFirst()).allSatisfy { $0 > $1 }, "\(falling)")
        #expect((falling.first ?? 0) < (rising.last ?? 0), "\(falling) \(rising)")
    }
}
