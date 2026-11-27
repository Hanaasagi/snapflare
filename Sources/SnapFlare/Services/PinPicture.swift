import AppKit
import Combine

/// The picture a pin shows, kept at about the size the pin has on screen (F-105, assumption 24).
///
/// A screenshot of a whole display is 20 MB or more as pixels. A pin that stays small shows far
/// fewer pixels than that, so the pin keeps the PNG bytes (which it needs anyway for copying and
/// for dragging out) and a copy at the size it shows. Ten pins of whole displays then cost a few
/// megabytes each instead of 20 or more.
///
/// When the pin is made larger than its copy, a larger picture is made from the PNG bytes in the
/// background, a quarter larger than needed so that a pinch does not ask for a new one on every
/// event. Until it is there the pin draws the copy it has, stretched. The picture never gets
/// smaller again, so shrinking a pin and enlarging it back costs nothing.
@MainActor
final class PinPicture: ObservableObject {
    /// The picture to draw. It has about as many pixels as the pin shows, and never more than the
    /// screenshot has.
    @Published private(set) var image: CGImage

    /// The size of the screenshot in points. A pin of this size shows it at 100%.
    let imageSize: CGSize

    /// The bytes of the screenshot, for copying, saving and dragging out.
    let png: EncodedPNG

    /// When the screenshot was taken.
    let capturedAt: Date

    /// The number of pixels of the screenshot, for the clipboard writer's size check.
    let pixelCount: Int

    /// The background decode that is running, if any. A test awaits it.
    private(set) var refinement: Task<Void, Never>?

    private let originalPixelSize: CGSize
    private let pointsToPixels: CGFloat
    private let decode: @Sendable (EncodedPNG, Int) -> CGImage?

    /// The width in pixels the pin needs now.
    private var wantedWidth: Int

    /// Headroom for a decode: the pin is likely to be enlarged a little more.
    private static let headroom = 1.25

    /// - Parameters:
    ///   - shot: The screenshot. The pin keeps a copy of its pixels, not the image itself, because
    ///     the image of a region can share memory with the whole display it was cut from.
    ///   - displaySize: The size in points the pin starts with.
    ///   - backingScale: The pixels per point of the display the pin is on.
    ///   - decode: Makes a picture whose longer side has the given number of pixels from the PNG
    ///     bytes. It runs off the main thread.
    init(
        shot: Shot, png: EncodedPNG, capturedAt: Date, displaySize: CGSize, backingScale: CGFloat,
        decode: @escaping @Sendable (EncodedPNG, Int) -> CGImage? = PinPicture.decode
    ) {
        let original = CGSize(width: shot.image.width, height: shot.image.height)
        let wanted = Self.pixelSize(
            displaySize: displaySize, backingScale: backingScale, original: original)
        self.image =
            Self.copy(of: shot.image, width: Int(wanted.width), height: Int(wanted.height))
            ?? shot.image
        self.imageSize = shot.pointSize
        self.png = png
        self.capturedAt = capturedAt
        self.pixelCount = shot.pixelCount
        self.originalPixelSize = original
        self.pointsToPixels = shot.scale
        self.decode = decode
        self.wantedWidth = Int(wanted.width)
    }

    // MARK: Growing

    /// Tells the picture that the pin now shows the screenshot at `displaySize` points on a display
    /// with `backingScale` pixels per point. If the picture has fewer pixels than that, a larger one
    /// is made in the background.
    func fit(displaySize: CGSize, backingScale: CGFloat) {
        wantedWidth = Int(
            Self.pixelSize(
                displaySize: displaySize, backingScale: backingScale, original: originalPixelSize
            ).width)
        refineIfNeeded()
    }

    private func refineIfNeeded() {
        let originalWidth = Int(originalPixelSize.width)
        guard refinement == nil, wantedWidth > image.width, image.width < originalWidth else {
            return
        }
        let width = min(originalWidth, Int((Double(wantedWidth) * Self.headroom).rounded(.up)))
        let longSide = Int(
            (Double(width) * max(originalPixelSize.width, originalPixelSize.height)
                / originalPixelSize.width).rounded())
        refinement = Task { [weak self, png, decode] in
            let decoded = await Task.detached { decode(png, longSide) }.value
            self?.finish(decoded)
        }
    }

    private func finish(_ decoded: CGImage?) {
        refinement = nil
        // A decode that failed, or that brought no more pixels than the picture has, keeps the
        // picture and does not start another one by itself, so a PNG that cannot be read does not
        // make a loop. The next resize tries again.
        guard let decoded, decoded.width > image.width else { return }
        image = decoded
        // The pin may have been enlarged while the decode ran.
        refineIfNeeded()
    }

    // MARK: Clipboard

    /// The TIFF for the clipboard, made from the PNG bytes at the size the screenshot has on
    /// screen, like the one the recent screenshots put there. It reads the PNG, so it must run off
    /// the main thread.
    var tiff: @Sendable () -> Data? {
        { [png, pointsToPixels] in
            guard let data = try? png.data(), let bitmap = NSBitmapImageRep(data: data) else {
                return nil
            }
            bitmap.size = CGSize(
                width: CGFloat(bitmap.pixelsWide) / pointsToPixels,
                height: CGFloat(bitmap.pixelsHigh) / pointsToPixels)
            return bitmap.tiffRepresentation
        }
    }

    // MARK: Pure parts

    /// The pixels a pin needs to show the screenshot sharp: as many as fit the pin's size on its
    /// display, in the shape of the screenshot, and never more than the screenshot has. A pin
    /// that is stretched (F-105: an edge was dragged) shows the picture taller or flatter than its
    /// shape, so the larger of what its width and its height ask for counts: a picture made for
    /// the width alone would be soft in the direction that was stretched.
    nonisolated static func pixelSize(
        displaySize: CGSize, backingScale: CGFloat, original: CGSize
    ) -> CGSize {
        let across = displaySize.width * backingScale
        let up = displaySize.height * backingScale * original.width / max(original.height, 1)
        let width = min(original.width, max(across, up).rounded(.up))
        let height = (original.height * width / original.width).rounded()
        return CGSize(width: max(1, width), height: max(1, height))
    }

    /// A copy of `image` with its own pixels, `width` x `height` of them, in the color space of the
    /// image where a bitmap can have it, sRGB otherwise. With an `opacity` below 1 the copy is
    /// see-through, as the picture that follows the pointer in a drag out is.
    nonisolated static func copy(
        of image: CGImage, width: Int, height: Int, opacity: CGFloat = 1
    ) -> CGImage? {
        let bitmapInfo =
            CGImageAlphaInfo.premultipliedFirst.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue
        var spaces: [CGColorSpace] = []
        if let own = image.colorSpace, own.model == .rgb {
            spaces.append(own)
        }
        if let srgb = CGColorSpace(name: CGColorSpace.sRGB) {
            spaces.append(srgb)
        }
        for space in spaces {
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: bitmapInfo)
            else { continue }
            context.interpolationQuality = .high
            context.setAlpha(opacity)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return context.makeImage()
        }
        return nil
    }

    /// Makes a picture whose longer side has `maxPixelSize` pixels from the PNG bytes, or nil if
    /// the bytes cannot be read. It blocks until the PNG is encoded, so it must not run on the
    /// main thread.
    nonisolated static func decode(_ png: EncodedPNG, maxPixelSize: Int) -> CGImage? {
        guard
            let data = try? png.data(),
            let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
