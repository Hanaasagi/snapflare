import CoreGraphics

extension TestImages {
    /// A picture of `width` × `height` pixels that `draw` paints. The context is turned so that
    /// the origin is the top left corner and y grows downward, like the pictures of the editor,
    /// and one unit is one pixel.
    static func drawn(
        width: Int, height: Int, displayP3: Bool = false, _ draw: (CGContext) -> Void
    ) -> CGImage {
        let space = CGColorSpace(name: displayP3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(context)
        return context.makeImage()!
    }

    /// A picture of one color.
    static func flat(
        width: Int, height: Int, red: CGFloat, green: CGFloat, blue: CGFloat,
        displayP3: Bool = false
    ) -> CGImage {
        drawn(width: width, height: height, displayP3: displayP3) { context in
            context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }
}
