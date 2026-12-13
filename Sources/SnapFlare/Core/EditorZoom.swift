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

    /// The zoom a window opens with. The whole image in view, as `fit`; except for a long image
    /// that would be shown below `EditorGeometry.legibleScale` then, one that a scrolling capture
    /// makes: its details cannot be seen from there, and the editor is for editing them. That one
    /// opens at the scale that fits its width, 100% at most, and is the top of the image in view,
    /// with the rest of it a scroll away. It is a scale like the one that the user chooses: a
    /// bigger or a smaller window does not change it, and a click on the percentage goes to the
    /// whole image.
    ///
    /// - Parameter scrollerWidth: How much of the width a scroller at the side takes, for the
    ///   system that gives it a column of its own: a long image has one. None when it floats over
    ///   the canvas.
    static func opening(
        imageSize: CGSize, viewport: CGSize, scrollerWidth: CGFloat = 0
    ) -> EditorZoom {
        let whole = fit(imageSize: imageSize, viewport: viewport)
        guard whole.scale < EditorGeometry.legibleScale else { return whole }
        let width = EditorGeometry.fitWidthScale(
            imageSize: imageSize,
            viewport: CGSize(width: viewport.width - scrollerWidth, height: viewport.height))
        // A picture that is wide and not tall is held back by its width, and is shown whole.
        return width > whole.scale ? .fixed(width) : whole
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
