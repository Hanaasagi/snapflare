import AppKit
import SwiftUI

/// The cursor of the pen and the mosaic (F-005): a ring as wide as the line or the brush is on
/// the screen, so that the user sees what a press will cover, and nothing else. The inside of the
/// ring is empty, the middle too, so that what is under the cursor stays in sight; the ring alone
/// says where the cursor is. A light ring is drawn under a dark one, which is seen on any picture.
///
/// The cursor is an image the system shows, so how it looks on the screen is for L4; what is
/// here is the size, the picture and the hot spot.
enum BrushCursor {
    /// The ring is never narrower than this, in points of the screen: a line of 2 points at 50%
    /// would be a speck.
    static let minimumDiameter = 8
    /// And never wider than this: the system does not show a cursor of more than 128 points
    /// reliably, and the halo needs a little room.
    static let maximumDiameter = 120
    /// The room round the ring for its halo, in points.
    static let margin = 3

    /// The diameter in points of the screen of the ring for a line of `width` image points when
    /// one image point is `scale` points of the screen.
    static func diameter(width: CGFloat, scale: CGFloat) -> Int {
        let wanted = (width * scale).rounded()
        guard wanted.isFinite else { return minimumDiameter }
        return Int(min(CGFloat(maximumDiameter), max(CGFloat(minimumDiameter), wanted)))
    }

    /// The side of the square image of a ring, in points.
    static func side(forDiameter diameter: Int) -> Int { diameter + 2 * margin }

    /// The ring as an image of two pixels to the point, which is sharp on a Retina display. Nil
    /// when there is no room to draw it.
    static func image(diameter: Int) -> CGImage? {
        let side = Self.side(forDiameter: diameter)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: 2 * side, height: 2 * side, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: 2, y: 2)

        let light = CGColor(gray: 1, alpha: 0.9)
        let dark = CGColor(gray: 0, alpha: 0.9)
        let middle = CGFloat(side) / 2
        let radius = CGFloat(diameter) / 2
        let ring = CGRect(
            x: middle - radius, y: middle - radius, width: 2 * radius, height: 2 * radius)
        for (color, width) in [(light, 3.0), (dark, 1.0)] {
            context.setStrokeColor(color)
            context.setLineWidth(width)
            context.strokeEllipse(in: ring)
        }
        return context.makeImage()
    }

    // MARK: The footprint of a highlighter's tip (M12.7)

    /// The height in points of the screen of the footprint of a band `width` image points
    /// wide, at `scale` points of the screen to the image point. The same limits as the ring:
    /// a speck is no use, and the system does not show a large cursor reliably.
    static func bandHeight(width: CGFloat, scale: CGFloat) -> Int {
        let wanted = (width * scale).rounded()
        guard wanted.isFinite else { return minimumDiameter }
        return Int(min(CGFloat(maximumDiameter), max(CGFloat(minimumDiameter), wanted)))
    }

    /// The side of the square-ish image of a footprint `height` points tall: as long along the
    /// stroke as the tip is, with room round it for the halo.
    static func bandSide(height: Int) -> CGSize {
        let foot = HighlightBand.footprint(width: CGFloat(height))
        return CGSize(
            width: foot.width + 2 * CGFloat(margin), height: foot.height + 2 * CGFloat(margin))
    }

    /// The footprint as an image of two pixels to the point: a hollow rectangle, flat at both
    /// ends as the band is, a light line under a dark one so that it is seen on any picture.
    /// The inside is empty, so what is under the cursor stays in sight.
    static func bandImage(height: Int) -> CGImage? {
        let side = bandSide(height: height)
        let foot = HighlightBand.footprint(width: CGFloat(height))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int(2 * side.width), height: Int(2 * side.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: 2, y: 2)
        let box = CGRect(
            x: (side.width - foot.width) / 2, y: (side.height - foot.height) / 2,
            width: foot.width, height: foot.height)
        for (color, width) in [
            (CGColor(gray: 1, alpha: 0.9), 3.0), (CGColor(gray: 0, alpha: 0.9), 1.0),
        ] {
            context.setStrokeColor(color)
            context.setLineWidth(width)
            context.stroke(box)
        }
        return context.makeImage()
    }

    @MainActor private static var cursors: [Int: NSCursor] = [:]
    @MainActor private static var bandCursors: [Int: NSCursor] = [:]

    /// The cursor of a ring of `diameter` points, with its hot spot in the middle. One of each size
    /// is made and kept: the system asks for the cursor with every move of the mouse.
    @MainActor
    static func cursor(diameter: Int) -> NSCursor {
        if let cached = cursors[diameter] { return cached }
        let cursor: NSCursor
        if let image = image(diameter: diameter) {
            let side = CGFloat(Self.side(forDiameter: diameter))
            cursor = NSCursor(
                image: NSImage(cgImage: image, size: NSSize(width: side, height: side)),
                hotSpot: NSPoint(x: side / 2, y: side / 2))
        } else {
            cursor = .crosshair
        }
        cursors[diameter] = cursor
        return cursor
    }

    /// The cursor of a footprint `height` points tall, with its hot spot in the middle. One of
    /// each height is made and kept, as the rings are.
    @MainActor
    static func bandCursor(height: Int) -> NSCursor {
        if let cached = bandCursors[height] { return cached }
        let cursor: NSCursor
        if let image = bandImage(height: height) {
            let side = bandSide(height: height)
            cursor = NSCursor(
                image: NSImage(
                    cgImage: image, size: NSSize(width: side.width, height: side.height)),
                hotSpot: NSPoint(x: side.width / 2, y: side.height / 2))
        } else {
            cursor = .crosshair
        }
        bandCursors[height] = cursor
        return cursor
    }
}

// MARK: Previews

/// The rings at the sizes the pen and the mosaic have them, at the size they have on the screen.
private struct RingsPreview: View {
    private static let diameters = [8, 12, 16, 28, 48, 96, 120]

    let background: Color

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Self.diameters, id: \.self) { diameter in
                if let image = BrushCursor.image(diameter: diameter) {
                    Image(decorative: image, scale: 2)
                }
            }
        }
        .padding(16)
        .background(background)
    }
}

#Preview("Rings on light, gray, color and dark") {
    VStack(spacing: 0) {
        RingsPreview(background: .white)
        RingsPreview(background: Color(white: 0.5))
        RingsPreview(background: Color(red: 0.2, green: 0.45, blue: 0.9))
        RingsPreview(background: Color(white: 0.1))
    }
}

/// The footprints of a highlighter's tip at the heights the band has on the screen (M12.7).
private struct BandsPreview: View {
    private static let heights = [8, 14, 20, 32, 64, 120]

    let background: Color

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Self.heights, id: \.self) { height in
                if let image = BrushCursor.bandImage(height: height) {
                    Image(decorative: image, scale: 2)
                }
            }
        }
        .padding(16)
        .background(background)
    }
}

#Preview("Band footprints on light, gray, color and dark") {
    VStack(spacing: 0) {
        BandsPreview(background: .white)
        BandsPreview(background: Color(white: 0.5))
        BandsPreview(background: Color(red: 0.2, green: 0.45, blue: 0.9))
        BandsPreview(background: Color(white: 0.1))
    }
}

/// A ring with its middle, the hot spot, at `point`.
@MainActor
private func ring(diameter: Int, at point: CGPoint) -> some View {
    Group {
        if let image = BrushCursor.image(diameter: diameter) {
            Image(decorative: image, scale: 2)
        }
    }
    .position(x: point.x, y: point.y)
}

/// Over a page of writing, where the ring has to leave the text under it to be read.
#Preview("Rings over a page") {
    ZStack(alignment: .topLeading) {
        Image(decorative: PreviewPage.shot(scale: 2).image, scale: 2)
        ring(diameter: 28, at: CGPoint(x: 140, y: PreviewPage.lineMiddle(0)))
        ring(diameter: 48, at: CGPoint(x: 300, y: PreviewPage.lineMiddle(2)))
        ring(diameter: 16, at: CGPoint(x: 160, y: PreviewPage.lineMiddle(4)))
        ring(diameter: 8, at: CGPoint(x: 330, y: PreviewPage.lineMiddle(6)))
    }
    .frame(width: PreviewPage.width, height: PreviewPage.height)
}
