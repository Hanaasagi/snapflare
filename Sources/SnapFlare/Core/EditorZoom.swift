import CoreGraphics

/// How the canvas is scaled (F-005): it follows the window, or it stays where the user put it.
struct EditorZoom: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        /// The whole image is in view, and the scale changes with the window.
        case fit
        /// The user chose the scale, and a bigger or smaller window does not change it.
        case fixed
    }

    let mode: Mode
    let scale: CGFloat

    /// The whole image in view, in a viewport of `viewport` points.
    static func fit(imageSize: CGSize, viewport: CGSize) -> EditorZoom {
        EditorZoom(
            mode: .fit, scale: EditorGeometry.fitScale(imageSize: imageSize, viewport: viewport))
    }

    /// A scale of the user's choosing, within the range the editor zooms in.
    static func fixed(_ scale: CGFloat) -> EditorZoom {
        EditorZoom(mode: .fixed, scale: EditorGeometry.clamped(scale))
    }

    /// 100%: one point of the image is one point of the screen.
    static let actualSize = EditorZoom.fixed(1)

    func zoomedIn() -> EditorZoom {
        .fixed(EditorGeometry.zoomedIn(from: scale))
    }

    func zoomedOut() -> EditorZoom {
        .fixed(EditorGeometry.zoomedOut(from: scale))
    }

    /// What a click on the percentage does: from fit to 100%, from anything else back to fit.
    func toggled(imageSize: CGSize, viewport: CGSize) -> EditorZoom {
        mode == .fit ? .actualSize : .fit(imageSize: imageSize, viewport: viewport)
    }

    /// The zoom after the viewport changed to `viewport`: a fit follows, a fixed scale stays.
    func viewportChanged(imageSize: CGSize, viewport: CGSize) -> EditorZoom {
        mode == .fit ? .fit(imageSize: imageSize, viewport: viewport) : self
    }
}
