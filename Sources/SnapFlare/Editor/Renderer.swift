import CoreGraphics

/// Draws annotations: on the canvas, and into the exported image. It is one function for both, so
/// that what is on the screen is what is copied and saved (F-005).
enum Renderer {
    /// What a mosaic shows when the picture it is made from could not be made: a flat gray, so
    /// that what it was to hide is never left uncovered. Defined in sRGB, like the palette.
    private static let failedMosaic = CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)

    /// Draws `annotations` into `context`, from the bottom to the top.
    ///
    /// The context is in image points: the origin is the top left corner of the image, y grows
    /// downward, and one unit is one point of the image. Whoever owns the context sets that up,
    /// because it is the only thing that differs: the canvas view is already like that (it is
    /// flipped) and has the zoom on top, and the export turns an upside-down bitmap and scales it
    /// by the scale of the screenshot. The widths are in the same units, so a line is as thick
    /// in the export as it is on the screen at 100%.
    ///
    /// A mosaic is drawn from the picture `mosaics` has for it: the picture under it, which is
    /// the screenshot with the annotations before it in `annotations`. The context has the
    /// screenshot drawn on it already, and the mosaic replaces it inside its stroke.
    ///
    /// A region of the automatic mosaic is drawn from the screenshot itself, under its effect:
    /// it replaces what is in its box with that, so it covers the annotations before it. The
    /// regions come first in `annotations`, which is what keeps the rest of them on top.
    ///
    /// The spotlights are one layer of dark with a hole for each of them, drawn where the first
    /// of them is: what comes before it is darkened and what comes after it is not. Each
    /// spotlight has its white border at its own place in the order.
    ///
    /// An annotation that is not in the part of the context that can be drawn on (the clip) is
    /// left out: it would add nothing, and the canvas asks for only a small part while a stroke
    /// is drawn, so the lines and mosaics that are drawn already cost nothing meanwhile. The dark
    /// layer is not: it is over all of the picture, so a spotlight far from the part that is
    /// drawn still darkens it.
    static func draw(_ annotations: [Annotation], in context: CGContext, mosaics: MosaicEffects) {
        let reachable = context.boundingBoxOfClipPath
        let firstSpotlight = annotations.firstIndex { $0.kind == .spotlight }
        for (index, annotation) in annotations.enumerated() {
            if index == firstSpotlight {
                let spotlights = annotations.filter { $0.kind == .spotlight }
                drawDim(of: spotlights, over: reachable, in: context)
            }
            guard annotation.paintedBounds.intersects(reachable) else { continue }
            switch annotation.kind {
            case .mosaic:
                drawMosaic(
                    annotation, below: annotations[..<index], in: context, mosaics: mosaics)
            case .region:
                drawRegion(annotation, in: context, mosaics: mosaics)
            case .spotlight:
                drawBorder(of: annotation, in: context)
            case .arrow, .line, .rectangle, .ellipse, .pen, .text:
                drawShape(annotation, in: context)
            }
        }
    }

    /// The black layer over `area`, with the holes of `spotlights` let through. It is drawn in a
    /// layer of its own and the holes are cleared from that: one path of all the holes would be
    /// filled by a rule that counts every part of it once, however many overlap, and the dark
    /// is put on the picture only when the layer is done, so it is one dark and not one for each
    /// spotlight. The dim is the first one's: a layer has a single one.
    private static func drawDim(
        of spotlights: [Annotation], over area: CGRect, in context: CGContext
    ) {
        guard let first = spotlights.first else { return }
        context.saveGState()
        defer { context.restoreGState() }

        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(CGColor(gray: 0, alpha: first.style.dim.opacity))
        context.fill(area)
        context.setBlendMode(.clear)
        for spotlight in spotlights {
            context.addPath(hole(of: spotlight))
        }
        context.fillPath()
        context.endTransparencyLayer()
    }

    /// The hole in the dark that a spotlight makes: its box, with rounded corners.
    private static func hole(of spotlight: Annotation) -> CGPath {
        let box = spotlight.box
        let radius = SpotlightLook.cornerRadius(for: box)
        return CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// The white line round the hole of a spotlight, half of it on each side.
    private static func drawBorder(of spotlight: Annotation, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        context.setStrokeColor(CGColor(gray: 1, alpha: SpotlightLook.borderOpacity))
        context.setLineWidth(spotlight.lineWidth)
        context.addPath(hole(of: spotlight))
        context.strokePath()
    }

    private static func drawShape(_ annotation: Annotation, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        let color = annotation.style.color.cgColor
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(annotation.lineWidth)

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
        case .line:
            context.setLineCap(.round)
            context.move(to: annotation.start)
            context.addLine(to: annotation.end)
            context.strokePath()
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
        case .pen:
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(StrokePath.path(through: annotation.points))
            context.strokePath()
        case .mosaic, .region:
            // Drawn from a picture of what is under it, not with a line: see `draw`.
            break
        case .spotlight:
            // A dark layer, and a border of its own: see `draw`.
            break
        case .text:
            drawText(annotation, in: context)
        }
    }

    /// The background of a text, if it has one, and then its words. A text that says nothing is
    /// only its background: that is what the canvas draws under the text view while it is typed
    /// in, which draws the words itself.
    private static func drawText(_ annotation: Annotation, in context: CGContext) {
        let box = annotation.box
        let style = annotation.style
        if style.isFilled {
            let radius = TextLayout.cornerRadius(for: style.textSize)
            context.addPath(
                CGPath(
                    roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        let padding = TextLayout.padding(for: style.textSize)
        TextLayout.draw(
            annotation.text, style: style,
            at: CGPoint(x: box.minX + padding.width, y: box.minY + padding.height), in: context)
    }

    /// The picture of the mosaic, let through where its stroke is. `.copy` puts the picture in
    /// place of what is there, instead of on it, so what the mosaic hides cannot show through
    /// where the picture is transparent.
    private static func drawMosaic(
        _ mosaic: Annotation, below: ArraySlice<Annotation>, in context: CGContext,
        mosaics: MosaicEffects
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        // Only the stroke is let through. Its outline is a path that is filled by the rule that
        // counts every part of it once, however often the stroke crosses itself.
        let bounds = mosaics.imageBounds
        context.addPath(StrokePath.outline(of: mosaic.points, width: mosaic.lineWidth))
        context.clip()

        put(
            mosaics.picture(for: mosaic, below: below), effect: mosaic.style.effect, in: context,
            over: bounds)
    }

    /// The picture of the screenshot under the effect of the region, let through inside its box.
    /// It is the same picture for every region that has the effect and the strength.
    private static func drawRegion(
        _ region: Annotation, in context: CGContext, mosaics: MosaicEffects
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        context.clip(to: region.box)
        put(
            mosaics.basePicture(effect: region.style.effect, strength: region.style.strength),
            effect: region.style.effect, in: context, over: mosaics.imageBounds)
    }

    /// Puts `picture`, which is as large as the image, in place of what is in the clip of
    /// `context`; a flat gray when there is none, so that what it was to hide is never left
    /// uncovered.
    private static func put(
        _ picture: CGImage?, effect: MosaicEffect, in context: CGContext, over bounds: CGRect
    ) {
        guard let picture else {
            context.setFillColor(failedMosaic)
            context.fill(bounds)
            return
        }
        context.setBlendMode(.copy)
        context.interpolationQuality = MosaicPicture.interpolation(for: effect)
        // The picture is upright, and this context is turned over.
        context.translateBy(x: bounds.minX, y: bounds.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(picture, in: CGRect(origin: .zero, size: bounds.size))
    }

    /// The screenshot with the annotations drawn on it: the same pixels, in the same color space
    /// (sRGB for one that is not an RGB space), at the same density, so a Retina screenshot stays
    /// one. With no annotations that is the screenshot itself, untouched. Nil when there is no
    /// room for the picture.
    ///
    /// It does not touch the main actor and takes a few milliseconds a megapixel, so it can run
    /// anywhere; what a mosaic is made from takes as long again for each mosaic.
    ///
    /// - Parameter mosaics: Where the pictures of the mosaics are kept, for as long as they last.
    ///   Without it they are made here and thrown away. It has to be for `shot`, and used by one
    ///   thread at a time.
    static func render(_ shot: Shot, annotations: [Annotation], mosaics: MosaicEffects? = nil)
        -> Shot?
    {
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
        draw(annotations, in: context, mosaics: mosaics ?? MosaicEffects(shot: shot))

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
