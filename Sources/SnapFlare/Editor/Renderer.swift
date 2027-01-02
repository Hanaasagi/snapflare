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
    /// of them is: what comes before it is darkened and what comes after it is not. A hole has
    /// no line round it, so a spotlight is nothing but its place in that layer.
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
            case .highlight:
                drawHighlight(annotation, in: context)
            case .spotlight:
                // Only the dark layer, which is drawn above, where the first one is.
                break
            case .arrow, .line, .rectangle, .ellipse, .pen, .text, .step:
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

    private static func drawShape(_ annotation: Annotation, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        let color = annotation.style.color.cgColor
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(annotation.lineWidth)

        switch annotation.kind {
        case .arrow:
            guard let figure = annotation.arrowFigure else { return }
            drawArrowFigure(figure, color: color, in: context)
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
        case .highlight:
            // Two passes of ink of its own: see `drawHighlight`.
            break
        case .spotlight:
            // A hole in the dark layer, and nothing of its own: see `draw`.
            break
        case .text:
            drawText(annotation, in: context)
        case .step:
            drawStep(annotation, in: context)
        }
    }

    /// The band of a highlighter (M12.7): ink that colors what is under it without hiding it.
    /// Two passes. Multiply lays the color into the light parts and leaves dark writing dark;
    /// a faint screen pass lifts the dark parts, so the band is still seen on a dark
    /// screenshot. One stroke is one coverage mask, so a band that crosses itself does not
    /// darken itself; two bands do darken where they overlap, as a marker's second pass does.
    ///
    /// The blend mode is set before any transparency layer would be begun: inside one it
    /// blends against the empty layer instead of the picture, and the band comes out opaque,
    /// hiding what it is meant to mark.
    private static func drawHighlight(_ annotation: Annotation, in context: CGContext) {
        let color = annotation.style.color.cgColor
        let path = HighlightBand.path(through: annotation.points)
        for (blend, opacity) in [
            (CGBlendMode.multiply, CGFloat(1)), (.screen, HighlightBand.liftOpacity),
        ] {
            context.saveGState()
            context.setBlendMode(blend)
            context.setAlpha(opacity)
            context.setStrokeColor(color)
            context.setLineWidth(annotation.lineWidth)
            context.setLineCap(.butt)
            context.setLineJoin(.round)
            context.addPath(path)
            context.strokePath()
            context.restoreGState()
        }
    }

    /// The background of a text, if it has one, and then its words. A text that says nothing is
    /// only its background: that is what the canvas draws under the text view while it is typed
    /// in, which draws the words itself.
    private static func drawText(_ annotation: Annotation, in context: CGContext) {
        let box = annotation.box
        let style = annotation.style
        if let tail = annotation.calloutGeometry {
            context.addPath(tail.path)
            context.fillPath()
        } else if style.textBackground != .none {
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

    /// Draws an arrow figure in either style (M11.12): the stroked one strokes its shaft and
    /// fills its triangle; the tapered one fills its whole outline. Shared by the arrow tool and
    /// the step marker's arrow (M12.3), so the two cannot drift apart.
    private static func drawArrowFigure(
        _ figure: ArrowFigure, color: CGColor, in context: CGContext
    ) {
        context.setStrokeColor(color)
        context.setFillColor(color)
        switch figure.style {
        case .stroked:
            context.setLineCap(.round)
            context.setLineWidth(figure.strokeWidth)
            context.addPath(figure.shaftPath)
            context.strokePath()
            context.addPath(figure.headPath)
            context.fillPath()
        case .tapered:
            context.addPath(figure.fillPath)
            context.fillPath()
        }
    }

    /// A step marker (M12.3): the arrow first, so the circle covers its tail (geometrically the
    /// shaft starts at the centre; visually it leaves the circle's edge), then the filled circle,
    /// then the digit centred in it. The same call draws it on the canvas and into the export.
    private static func drawStep(_ annotation: Annotation, in context: CGContext) {
        let color = annotation.style.color.cgColor
        if let figure = annotation.arrowFigure {
            context.saveGState()
            drawArrowFigure(figure, color: color, in: context)
            context.restoreGState()
        }
        let diameter = StepCounter.diameter(for: annotation.style.stepSize)
        let box = StepCounter.box(center: annotation.start, size: annotation.style.stepSize)
        context.setFillColor(color)
        context.fillEllipse(in: box)
        TextLayout.drawStepDigit(
            annotation.number ?? 1, in: box, diameter: diameter,
            on: annotation.style.color, in: context)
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
    /// one. With no annotations and no crop that is the screenshot itself, untouched. Nil when
    /// there is no room for the picture.
    ///
    /// With a crop the picture is only the part of the screenshot that is kept (F-005, M10.2). The
    /// annotations are drawn on the whole screenshot, where they are, and what is outside the crop
    /// is left off: that is the same picture as drawing everything and then cutting. So a mosaic is
    /// made from the whole screenshot, and its blocks stay where they are.
    ///
    /// It does not touch the main actor and takes a few milliseconds a megapixel, so it can run
    /// anywhere; what a mosaic is made from takes as long again for each mosaic.
    ///
    /// With a decoration (M10.3) the picture is put in a larger one: the background, the margin
    /// and the shadow round it, and its corners cut. The picture itself is the same, pixel for
    /// pixel; the annotations are cut with it. Without a decoration none of this happens, and the
    /// result is what it was.
    ///
    /// - Parameters:
    ///   - crop: The part to keep, in image points with the origin at the top left, as the editor
    ///     keeps it: on the pixels. What is beyond the screenshot is left off, and nil is returned
    ///     when none of it is on the screenshot. Nil keeps all of the screenshot.
    ///   - decoration: What is put round the picture, or nil for nothing. A background that is
    ///     not transparent makes the whole of the result opaque.
    ///   - mosaics: Where the pictures of the mosaics are kept, for as long as they last. Without
    ///     it they are made here and thrown away. It has to be for `shot`, and used by one thread
    ///     at a time.
    static func render(
        _ shot: Shot, annotations: [Annotation], crop: CGRect? = nil,
        decoration: Decoration? = nil, mosaics: MosaicEffects? = nil,
        watermark: WatermarkSettings? = nil
    ) -> Shot? {
        let image = shot.image
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        // The part that is kept, in pixels counted from the top left.
        let window =
            crop.map { CropGeometry.pixels(of: $0, scale: shot.scale).intersection(whole) }
            ?? whole
        guard !window.isEmpty else { return nil }

        if let decoration {
            return renderDecorated(
                shot, annotations: annotations, window: window, decoration: decoration,
                mosaics: mosaics, watermark: watermark)
        }

        // Nothing to draw: the pixels as they are. A watermark alone is enough to draw, and so
        // is a watermark together with annotations (M11.9: the first guard dropped both).
        guard !annotations.isEmpty || watermark?.isPresent == true else {
            guard window != whole else { return shot }
            // The pixels as they are: the cut shares them with the screenshot, and copies none.
            return image.cropping(to: window).map { Shot(image: $0, scale: shot.scale) }
        }

        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        // A screenshot that is not in an RGB color space (a gray one, say) is drawn on in sRGB: in
        // its own the annotations would lose their colors, or the bitmap could not be made.
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        let width = Int(window.width)
        let height = Int(window.height)
        guard
            let context =
                makeContext(width: width, height: height, space: space)
                ?? makeContext(width: width, height: height, space: sRGB)
        else { return nil }

        // The screenshot, pixel for pixel, with the part that is kept in the corner of the bitmap.
        // The bitmap is upside down: its origin is at the bottom left.
        context.interpolationQuality = .none
        context.draw(
            image,
            in: CGRect(
                x: -window.minX, y: window.maxY - whole.height, width: whole.width,
                height: whole.height))

        // Then image points with the origin at the top left of the screenshot, like the canvas:
        // the annotations are where they are on the whole, and the bitmap shows the part.
        context.translateBy(x: -window.minX, y: window.maxY)
        context.scaleBy(x: shot.scale, y: -shot.scale)
        draw(annotations, in: context, mosaics: mosaics ?? MosaicEffects(shot: shot))
        if let watermark {
            let picture = CGRect(
                x: window.minX / shot.scale, y: window.minY / shot.scale,
                width: window.width / shot.scale, height: window.height / shot.scale)
            WatermarkLayout.draw(watermark, picture: picture, in: context)
        }

        guard let rendered = context.makeImage() else { return nil }
        return Shot(image: rendered, scale: shot.scale)
    }

    /// The part `window` of the screenshot, in pixels, with the annotations on it and the
    /// decoration round it (M10.3). The bitmap is the picture and its margin; the margin is whole
    /// pixels, so the picture is on the pixel grid and drawn as it is, never resampled.
    private static func renderDecorated(
        _ shot: Shot, annotations: [Annotation], window: CGRect, decoration: Decoration,
        mosaics: MosaicEffects?, watermark: WatermarkSettings?
    ) -> Shot? {
        let image = shot.image
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let scale = shot.scale
        let layout = DecorationLayout(
            style: decoration.style, pictureWidth: Int(window.width),
            pictureHeight: Int(window.height), scale: scale)
        let margin = CGFloat(layout.marginPixels)
        let width = layout.frameWidth
        let height = layout.frameHeight

        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        guard
            let context =
                makeContext(width: width, height: height, space: space)
                ?? makeContext(width: width, height: height, space: sRGB)
        else { return nil }

        // What is behind the picture, in image points: the origin at the top left of the
        // screenshot, so that the frame is where the margin puts it.
        let cache = DecorationCache()
        let picture = CGRect(
            x: window.minX / scale, y: window.minY / scale, width: window.width / scale,
            height: window.height / scale)
        context.saveGState()
        context.translateBy(x: margin - window.minX, y: CGFloat(height) - margin + window.minY)
        context.scaleBy(x: scale, y: -scale)
        DecorationRenderer.drawBackdrop(
            decoration, layout: layout, frame: layout.frame(around: picture),
            shadow: cache.shadow(of: image, window: window, layout: layout), cache: cache,
            in: context)
        context.restoreGState()

        // The picture, cut to its outline, pixel for pixel, and the annotations over it.
        context.saveGState()
        let outline = CGRect(x: margin, y: margin, width: window.width, height: window.height)
        context.addPath(
            CGPath(
                roundedRect: outline, cornerWidth: layout.cornerRadiusPixels,
                cornerHeight: layout.cornerRadiusPixels, transform: nil))
        context.clip()
        context.interpolationQuality = .none
        context.draw(
            image,
            in: CGRect(
                x: margin - window.minX, y: margin + window.maxY - whole.height,
                width: whole.width, height: whole.height))
        context.translateBy(x: margin - window.minX, y: CGFloat(height) - margin + window.minY)
        context.scaleBy(x: scale, y: -scale)
        draw(annotations, in: context, mosaics: mosaics ?? MosaicEffects(shot: shot))
        if let watermark { WatermarkLayout.draw(watermark, picture: picture, in: context) }
        context.restoreGState()

        guard let rendered = context.makeImage() else { return nil }
        return Shot(image: rendered, scale: scale)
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
