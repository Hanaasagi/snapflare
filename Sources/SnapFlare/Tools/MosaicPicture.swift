import Accelerate
import CoreGraphics

/// The small picture a mosaic is drawn from (F-005, ADR-020): the picture under the mosaic with
/// its effect, kept as small as the effect allows, so that it is made quickly and takes little
/// memory. It covers the whole image; a mosaic shows only what its stroke lets through.
///
/// - Pixelate is one pixel for each block. Drawn big again without smoothing, every pixel is a
///   block of one color.
/// - Blur is the picture shrunk until the blur is a few pixels wide, then blurred. Drawn big again
///   with smoothing it cannot be told from the blur at full size, and it is a tenth of the work.
enum MosaicPicture {
    /// The picture for `effect` and `strength` from `image`, which is `scale` pixels to the image
    /// point, in the color space of `image` (sRGB for one that is not an RGB space). Nil when
    /// there is no room for it.
    static func make(
        from image: CGImage, effect: MosaicEffect, strength: MosaicStrength, scale: CGFloat
    ) -> CGImage? {
        switch effect {
        case .pixelate:
            pixelated(image, blockPixels: blockPixels(of: strength, scale: scale))
        case .blur:
            blurred(image, radiusPixels: radiusPixels(of: strength, scale: scale))
        }
    }

    /// How a picture is drawn back over the image: the blocks stay blocks, the blur stays smooth.
    static func interpolation(for effect: MosaicEffect) -> CGInterpolationQuality {
        switch effect {
        case .pixelate: .none
        case .blur: .high
        }
    }

    // MARK: Sizes

    /// The side of a block in pixels: its points times the scale, rounded, and not less than one.
    static func blockPixels(of strength: MosaicStrength, scale: CGFloat) -> Int {
        max(1, Int((strength.blockSide * scale).rounded()))
    }

    /// The radius of the blur in pixels, rounded and not less than one.
    static func radiusPixels(of strength: MosaicStrength, scale: CGFloat) -> Int {
        max(1, Int((strength.blurRadius * scale).rounded()))
    }

    /// The size that decides the picture of `effect`, in pixels: the side of a block for the
    /// pixelate effect, the radius for the blur. Two strengths that come to the same size make
    /// the same picture, so a cache of pictures keeps them by it (M10.8).
    static func pixels(of strength: MosaicStrength, effect: MosaicEffect, scale: CGFloat) -> Int {
        switch effect {
        case .pixelate: blockPixels(of: strength, scale: scale)
        case .blur: radiusPixels(of: strength, scale: scale)
        }
    }

    /// How many times smaller the picture is made before it is blurred: so that the blur is
    /// about 5 pixels wide, which is a small work and no visible difference.
    static func shrinkFactor(radiusPixels: Int) -> Int {
        max(1, radiusPixels / 5)
    }

    /// The width of the tent, which is odd, for a blur of `radiusPixels` on a picture shrunk by
    /// `factor`.
    static func kernelWidth(radiusPixels: Int, factor: Int) -> Int {
        2 * max(1, Int((Double(radiusPixels) / Double(factor)).rounded())) + 1
    }

    // MARK: Pixelate

    /// One pixel for each block of `blockPixels` pixels, as many blocks as fit and one more for
    /// what is left: the picture is divided into that many equal blocks, so a block is a little
    /// less than `blockPixels` wide when the picture is not a whole number of blocks wide.
    static func pixelated(_ image: CGImage, blockPixels: Int) -> CGImage? {
        let block = max(1, blockPixels)
        return shrunk(
            image, toWidth: (image.width + block - 1) / block,
            height: (image.height + block - 1) / block)
    }

    // MARK: Blur

    /// The picture shrunk by `shrinkFactor`, then blurred with a tent (a triangle-shaped weight,
    /// two passes of a box blur in effect) whose edges extend the picture beyond its edge.
    static func blurred(_ image: CGImage, radiusPixels: Int) -> CGImage? {
        let factor = shrinkFactor(radiusPixels: radiusPixels)
        let small =
            factor == 1
            ? image
            : shrunk(
                image, toWidth: (image.width + factor - 1) / factor,
                height: (image.height + factor - 1) / factor)
        guard let small else { return nil }
        return convolved(
            small, kernelWidth: kernelWidth(radiusPixels: radiusPixels, factor: factor))
    }

    /// The tent filter of Accelerate over premultiplied 8-bit pixels, so that what is
    /// transparent does not darken what is beside it. The shadow of a decoration is blurred by
    /// it too (`DecorationShadow`).
    static func convolved(_ image: CGImage, kernelWidth: Int) -> CGImage? {
        let width = image.width
        let height = image.height
        guard
            let source = makeContext(width: width, height: height, like: image),
            let output = makeContext(width: width, height: height, like: image)
        else { return nil }
        source.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let sourceData = source.data, let outputData = output.data else { return nil }

        var sourceBuffer = vImage_Buffer(
            data: sourceData, height: vImagePixelCount(height), width: vImagePixelCount(width),
            rowBytes: source.bytesPerRow)
        var outputBuffer = vImage_Buffer(
            data: outputData, height: vImagePixelCount(height), width: vImagePixelCount(width),
            rowBytes: output.bytesPerRow)
        let kernel = UInt32(kernelWidth)
        // The buffers point into the contexts, which have to stay until the call is over.
        let status = withExtendedLifetime((source, output)) {
            vImageTentConvolve_ARGB8888(
                &sourceBuffer, &outputBuffer, nil, 0, 0, kernel, kernel, nil,
                vImage_Flags(kvImageEdgeExtend))
        }
        guard status == kvImageNoError else { return nil }
        return output.makeImage()
    }

    // MARK: Drawing

    /// `image` drawn into a picture of `width` × `height` pixels, which is shrunk the way that is
    /// closest to the average of the pixels it stands for.
    private static func shrunk(_ image: CGImage, toWidth width: Int, height: Int) -> CGImage? {
        guard let context = makeContext(width: width, height: height, like: image) else {
            return nil
        }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// A bitmap in the color space of `image`; one that is not an RGB space (a gray picture)
    /// gets sRGB, in which the pixels of the picture can still be told apart.
    private static func makeContext(width: Int, height: Int, like image: CGImage) -> CGContext? {
        let own = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)
        return makeContext(width: width, height: height, space: own)
            ?? makeContext(width: width, height: height, space: sRGB)
    }

    private static func makeContext(width: Int, height: Int, space: CGColorSpace?) -> CGContext? {
        guard let space else { return nil }
        return CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}
