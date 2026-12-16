import AppKit
import SwiftUI

/// The cursor of the select tool over an annotation (M10.7): four arrows, which say that a press
/// takes hold of it and carries it. The annotation itself is not drawn on, so that moving the
/// mouse over many of them does not make the canvas busy; the cursor is all of the hint.
///
/// The system has no public cursor of this kind: the open hand means something else here, where it
/// is over the inside of a selection that a drag carries (F-014). So, as for the ring of the pen
/// (`BrushCursor`), it is an image the system shows: dark, with a light edge, which is seen on any
/// picture. How it looks on the screen is for L4; what is here is the size, the picture and the
/// hot spot.
enum MoveCursor {
    /// The side of the square image, in points.
    static let side = 24

    /// The four arrows as an image of two pixels to the point, which is sharp on a Retina
    /// display. Nil when there is no room to draw it.
    static func image() -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: 2 * side, height: 2 * side, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: 2, y: 2)
        context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)

        let arrows = CGMutablePath()
        for quarter in 0..<4 {
            let turn = CGAffineTransform(rotationAngle: CGFloat(quarter) * .pi / 2)
            arrows.addPath(arrow, transform: turn)
        }
        // A light edge under the dark fill: the stroke is 2 points wide, 1 of them outside.
        context.setLineJoin(.round)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.95))
        context.setLineWidth(2)
        context.addPath(arrows)
        context.strokePath()
        context.setFillColor(CGColor(gray: 0, alpha: 0.95))
        context.addPath(arrows)
        context.fillPath()
        return context.makeImage()
    }

    /// One arrow, pointing along the x axis from the middle: a shaft and a head.
    private static var arrow: CGPath {
        let path = CGMutablePath()
        path.addRect(CGRect(x: -1, y: -1, width: 7.5, height: 2))
        path.move(to: CGPoint(x: 10.5, y: 0))
        path.addLine(to: CGPoint(x: 5.5, y: 3.5))
        path.addLine(to: CGPoint(x: 5.5, y: -3.5))
        path.closeSubpath()
        return path
    }

    /// The cursor, with its hot spot in the middle. Made once and kept: the system asks for the
    /// cursor with every move of the mouse.
    @MainActor
    static let cursor: NSCursor = {
        guard let image = image() else { return .crosshair }
        let side = CGFloat(Self.side)
        return NSCursor(
            image: NSImage(cgImage: image, size: NSSize(width: side, height: side)),
            hotSpot: NSPoint(x: side / 2, y: side / 2))
    }()
}

// MARK: Previews

#Preview("The cursor on light, gray, color and dark") {
    HStack(spacing: 0) {
        ForEach(
            [
                Color.white, Color(white: 0.5), Color(red: 0.2, green: 0.45, blue: 0.9),
                Color(white: 0.1),
            ], id: \.self
        ) { background in
            ZStack {
                background
                if let image = MoveCursor.image() {
                    Image(decorative: image, scale: 2)
                }
            }
            .frame(width: 80, height: 60)
        }
    }
}
