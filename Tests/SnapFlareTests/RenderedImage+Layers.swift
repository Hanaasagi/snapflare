import AppKit

@testable import SnapFlare

extension RenderedImage {
    /// The pixels of the layers of `view`, drawn at `scale` pixels per point. The layers draw
    /// themselves into a bitmap, with no window or screen involved.
    ///
    /// The view has to host its own layer tree, like `SelectionPictureView` does.
    @MainActor
    init?(layersOf view: NSView, scale: CGFloat = 1) {
        guard let layer = view.layer else { return nil }
        let width = Int((view.bounds.width * scale).rounded())
        let height = Int((view.bounds.height * scale).rounded())
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        layer.render(in: context)
        guard let image = context.makeImage() else { return nil }
        self.init(image)
    }

    /// The color of the pixel whose bottom left corner is at (`x`, `y`), counted in pixels from
    /// the bottom left of the image, the way a view's points are counted at one pixel per point.
    func pixel(x: Int, y: Int) -> Pixel {
        pixel(column: x, row: height - 1 - y)
    }
}
