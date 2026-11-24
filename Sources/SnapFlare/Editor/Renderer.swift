import CoreGraphics

/// Draws annotations: on the canvas, and into the exported image. It is one function for both, so
/// that what is on the screen is what is copied and saved (F-005).
enum Renderer {
    /// Draws `annotations` into `context`, from the bottom to the top.
    ///
    /// The context is in image points: the origin is the top left corner of the image, y grows
    /// downward, and one unit is one point of the image. Whoever owns the context sets that up,
    /// because it is the only thing that differs: the canvas view is already like that (it is
    /// flipped) and has the zoom on top, and the export turns an upside-down bitmap and scales it
    /// by the scale of the screenshot. The widths are in the same units, so a line is as thick
    /// in the export as it is on the screen at 100%.
    static func draw(_ annotations: [Annotation], in context: CGContext) {
        for annotation in annotations {
            draw(annotation, in: context)
        }
    }

    static func draw(_ annotation: Annotation, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        let color = annotation.style.color.cgColor
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(annotation.style.width.points)

        switch annotation.kind {
        case .arrow:
            guard let head = annotation.arrowHead else { return }
            // The line ends where the head begins, so it does not show through the tip.
            context.setLineCap(.round)
            context.move(to: annotation.start)
            context.addLine(to: head.base)
            context.strokePath()
            context.move(to: head.tip)
            context.addLine(to: head.first)
            context.addLine(to: head.second)
            context.closePath()
            context.fillPath()
        case .rectangle:
            let box = annotation.box
            // A filled shape has its outline too, in the same color, so that filling a shape
            // does not make it smaller.
            if annotation.style.isFilled { context.fill(box) }
            context.stroke(box)
        case .ellipse:
            let box = annotation.box
            if annotation.style.isFilled { context.fillEllipse(in: box) }
            context.strokeEllipse(in: box)
        }
    }

    /// The screenshot with the annotations drawn on it: the same pixels, in the same color space
    /// (sRGB for one that is not an RGB space), at the same density, so a Retina screenshot stays
    /// one. With no annotations that is the screenshot itself, untouched. Nil when there is no
    /// room for the picture.
    ///
    /// It does not touch the main actor and takes a few milliseconds a megapixel, so it can run
    /// anywhere.
    static func render(_ shot: Shot, annotations: [Annotation]) -> Shot? {
        guard !annotations.isEmpty else { return shot }

        let image = shot.image
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        // A screenshot that is not in an RGB color space (a gray one, say) is drawn on in sRGB: in
        // its own the annotations would lose their colors, or the bitmap could not be made.
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        guard
            let context =
                makeContext(width: image.width, height: image.height, space: space)
                ?? makeContext(width: image.width, height: image.height, space: sRGB)
        else { return nil }

        // The screenshot, pixel for pixel.
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))

        // Then image points with the origin at the top left, like the canvas.
        context.translateBy(x: 0, y: CGFloat(image.height))
        context.scaleBy(x: shot.scale, y: -shot.scale)
        draw(annotations, in: context)

        guard let rendered = context.makeImage() else { return nil }
        return Shot(image: rendered, scale: shot.scale)
    }

    private static func makeContext(width: Int, height: Int, space: CGColorSpace?) -> CGContext? {
        guard let space else { return nil }
        return CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

extension AnnotationColor {
    /// The color as the renderer draws it. It is defined in sRGB, whatever the screenshot is in:
    /// the context converts it.
    var cgColor: CGColor {
        let rgb = rgb
        return CGColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}
