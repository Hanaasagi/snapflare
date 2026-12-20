import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Pictures with QR codes in them, made with the system's generator, for the tests of what finds
/// the codes and of what is put on a picture that has some. The codes are real: the detector reads
/// them, as it reads the codes of a screenshot.
enum QRTestImages {
    /// A code to put in a picture.
    struct Code {
        /// What it says.
        let content: Data
        /// Where its top left is, in pixels from the top left of the picture. The quiet border of
        /// four modules that a code needs to be read is drawn round it, outside this place.
        let origin: CGPoint
        /// How many pixels a module of the code is.
        let module: Int
        /// White on black, as a dark theme makes it.
        var isInverted = false

        init(
            _ text: String, at origin: CGPoint, module: Int = 6, isInverted: Bool = false
        ) {
            content = Data(text.utf8)
            self.origin = origin
            self.module = module
            self.isInverted = isInverted
        }

        init(data: Data, at origin: CGPoint, module: Int = 6) {
            content = data
            self.origin = origin
            self.module = module
        }
    }

    /// A picture and where its codes are.
    struct Picture {
        let image: CGImage
        /// The place of each code, in pixels from the top left, in the order they were given: the
        /// box of its modules, which is the box the detector reports.
        let boxes: [CGRect]
    }

    /// The modules of `content` at the correction level the generator uses by default, as a
    /// picture of one pixel to the module.
    private static func modules(of content: Data) -> CIImage {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = content
        filter.correctionLevel = "M"
        return filter.outputImage ?? CIImage.empty()
    }

    /// A picture of `size` pixels, in `ground`, with `codes` on it.
    static func picture(
        size: CGSize, codes: [Code], ground: CGColor = CGColor(gray: 1, alpha: 1)
    ) -> Picture {
        let width = Int(size.width)
        let height = Int(size.height)
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(ground)
        context.fill(CGRect(origin: .zero, size: size))
        let renderer = CIContext(options: [.useSoftwareRenderer: true])
        var boxes: [CGRect] = []
        for code in codes {
            let symbol = modules(of: code.content)
            let count = Int(symbol.extent.width)
            let side = count * code.module
            let border = 4 * code.module
            let box = CGRect(
                x: code.origin.x, y: code.origin.y, width: CGFloat(side), height: CGFloat(side))
            boxes.append(box)

            // The modules at their size, nearest neighbour, dark on light or light on dark.
            var drawn = symbol
            if code.isInverted { drawn = drawn.applyingFilter("CIColorInvert") }
            let scaled = drawn.samplingNearest().transformed(
                by: CGAffineTransform(scaleX: CGFloat(code.module), y: CGFloat(code.module)))
            guard
                let modules = renderer.createCGImage(
                    scaled, from: CGRect(x: 0, y: 0, width: side, height: side))
            else { continue }
            // The context has its origin at the bottom left; the places are from the top left.
            let quiet = CGRect(
                x: box.minX - CGFloat(border), y: CGFloat(height) - box.maxY - CGFloat(border),
                width: CGFloat(side + 2 * border), height: CGFloat(side + 2 * border))
            context.setFillColor(CGColor(gray: code.isInverted ? 0 : 1, alpha: 1))
            context.fill(quiet)
            context.draw(
                modules,
                in: CGRect(
                    x: box.minX, y: CGFloat(height) - box.maxY, width: CGFloat(side),
                    height: CGFloat(side)))
        }
        return Picture(image: context.makeImage()!, boxes: boxes)
    }
}
