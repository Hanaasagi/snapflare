import CoreGraphics

/// The pictures a decoration is drawn from that cost something to make: the shadow, and the
/// wallpaper, or the picture of the user's own, when it has to be blurred. Each is made once and
/// kept for as long as what it is made from stays the same, so that drawing the canvas again,
/// which happens with every move of the mouse, costs none of it.
///
/// It belongs to one thread at a time: the canvas has one for the main thread, and an export
/// makes one for itself.
final class DecorationCache {
    private struct ShadowKey: Equatable {
        let screenshot: ObjectIdentifier
        let window: CGRect
        let margin: Int
        let cornerRadius: CGFloat
        let offsetY: CGFloat
        let blur: CGFloat
    }

    private var shadowKey: ShadowKey?
    private var shadowPicture: DecorationShadow.Picture?

    private var wallpaperSource: CGImage?
    private var wallpaperRadius = 0
    private var wallpaperBlurred: CGImage?

    /// The shadow of the part `window` of `screenshot`, in pixels, as `layout` has it; nil for no
    /// shadow, or when it cannot be made.
    func shadow(
        of screenshot: CGImage, window: CGRect, layout: DecorationLayout
    ) -> DecorationShadow.Picture? {
        guard layout.shadowAmount > 0 else { return nil }
        let key = ShadowKey(
            screenshot: ObjectIdentifier(screenshot), window: window, margin: layout.marginPixels,
            cornerRadius: layout.cornerRadiusPixels, offsetY: layout.shadowOffsetY,
            blur: layout.shadowBlur)
        if key == shadowKey { return shadowPicture }
        shadowKey = key
        shadowPicture = DecorationShadow.make(
            from: screenshot, window: window, margin: layout.marginPixels,
            cornerRadius: layout.cornerRadiusPixels, offsetY: layout.shadowOffsetY,
            blur: layout.shadowBlur)
        return shadowPicture
    }

    /// The picture of `wallpaper` to draw so that it covers a frame of `frame` pixels: the
    /// wallpaper itself, or a blurred one when it has to be made more than twice as large.
    func wallpaper(_ wallpaper: CGImage, covering frame: CGSize) -> CGImage {
        let enlargement = DecorationGeometry.enlargement(
            wallpaper: CGSize(width: wallpaper.width, height: wallpaper.height), frame: frame)
        guard DecorationGeometry.usesBlurredWallpaper(enlargement: enlargement) else {
            return wallpaper
        }
        let radius = DecorationGeometry.wallpaperBlurRadius(enlargement: enlargement)
        if let blurred = wallpaperBlurred, wallpaperSource === wallpaper, wallpaperRadius == radius
        {
            return blurred
        }
        let blurred = MosaicPicture.blurred(wallpaper, radiusPixels: radius) ?? wallpaper
        wallpaperSource = wallpaper
        wallpaperRadius = radius
        wallpaperBlurred = blurred
        return blurred
    }
}

/// Draws what is behind a picture in a decoration (F-005, M10.3, ADR-040): the background and
/// the shadow. The canvas and the export both call it, so that what is on the screen is what is
/// saved. The picture itself, with its corners and its annotations, is drawn by whoever owns the
/// context, over what is drawn here.
enum DecorationRenderer {
    /// Draws the background and the shadow, and nothing outside `frame`.
    ///
    /// The context is in image points, as for `Renderer.draw`: the origin at the top left of the
    /// screenshot, y growing downward, one unit a point of the screenshot.
    ///
    /// - Parameters:
    ///   - frame: What the decoration covers: the picture and its margin, in image points.
    ///   - shadow: The shadow, from `DecorationCache.shadow`; nil for none.
    ///   - cache: Where the blurred wallpaper is kept.
    static func drawBackdrop(
        _ decoration: Decoration, layout: DecorationLayout, frame: CGRect,
        shadow: DecorationShadow.Picture?, cache: DecorationCache, in context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: frame)

        switch decoration.background {
        case .transparent:
            break
        case .solid(let solid):
            context.setFillColor(color(solid.rgb))
            context.fill(frame)
        case .custom(let custom):
            context.setFillColor(color(custom.rgb))
            context.fill(frame)
        case .gradient(let gradient):
            drawGradient(gradient, in: frame, context: context)
        case .wallpaper:
            if let wallpaper = decoration.wallpaper {
                drawWallpaper(wallpaper, layout: layout, frame: frame, cache: cache, in: context)
            }
        case .customImage:
            // The picture of the user's own is placed as the wallpaper is: it covers the frame, in
            // the middle of it, and one that is made much larger is blurred. A picture is of any
            // kind (a PNG with a see-through background is one), so it goes over white: what is
            // saved is as opaque as it is behind every background but "none", and the canvas
            // shows what is saved.
            if let picture = decoration.customImage {
                context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
                context.fill(frame)
                drawWallpaper(picture, layout: layout, frame: frame, cache: cache, in: context)
            }
        }

        if let shadow, layout.shadowOpacity > 0 {
            drawShadow(
                shadow, opacity: layout.shadowOpacity, scale: layout.scale, frame: frame,
                in: context)
        }
    }

    /// The outline of the picture: its rectangle, with the corners the decoration rounds.
    static func outline(of picture: CGRect, layout: DecorationLayout) -> CGPath {
        let radius = layout.cornerRadiusPixels / layout.scale
        return CGPath(
            roundedRect: picture, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private static func color(_ rgb: AnnotationRGB) -> CGColor {
        CGColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    private static func drawGradient(
        _ gradient: DecorationGradient, in frame: CGRect, context: CGContext
    ) {
        let colors = gradient.colors
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let drawn = CGGradient(
                colorsSpace: space, colors: [color(colors.start), color(colors.end)] as CFArray,
                locations: [0, 1])
        else { return }
        let line = DecorationGeometry.gradientLine(in: frame)
        context.drawLinearGradient(
            drawn, start: line.start, end: line.end,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func drawWallpaper(
        _ wallpaper: CGImage, layout: DecorationLayout, frame: CGRect, cache: DecorationCache,
        in context: CGContext
    ) {
        let size = CGSize(width: wallpaper.width, height: wallpaper.height)
        let rect = DecorationGeometry.wallpaperRect(wallpaper: size, in: frame)
        let picture = cache.wallpaper(wallpaper, covering: layout.frameSize)
        context.saveGState()
        context.interpolationQuality = .high
        // The picture is upright, and the context is turned over.
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(picture, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    /// The shadow, which covers the frame from its top left corner, and is drawn large from the
    /// small bitmap it was made in.
    private static func drawShadow(
        _ shadow: DecorationShadow.Picture, opacity: CGFloat, scale: CGFloat, frame: CGRect,
        in context: CGContext
    ) {
        let size = CGSize(
            width: CGFloat(shadow.image.width * shadow.factor) / scale,
            height: CGFloat(shadow.image.height * shadow.factor) / scale)
        context.saveGState()
        context.setAlpha(opacity)
        context.interpolationQuality = .high
        context.translateBy(x: frame.minX, y: frame.minY + size.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(shadow.image, in: CGRect(origin: .zero, size: size))
        context.restoreGState()
    }
}
