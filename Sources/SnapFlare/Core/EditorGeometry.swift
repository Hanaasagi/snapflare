import CoreGraphics

/// The numbers of the editor window (F-005, ADR-018): how large it opens, how far the canvas may
/// be zoomed, and where the canvas sits when it is smaller than the window.
///
/// All of it is arithmetic on sizes, so the window itself can stay thin and the rules are tested
/// without one.
enum EditorGeometry {
    /// The empty border around the image in the canvas. It keeps the handles of an annotation at
    /// the edge of the image in sight.
    static let canvasPadding: CGFloat = 24
    /// The two bars above the canvas have a fixed height, so the canvas does not move when the
    /// tool, the selection or the zoom text changes.
    static let mainBarHeight: CGFloat = 44
    static let attributeBarHeight: CGFloat = 36
    static var barsHeight: CGFloat { mainBarHeight + attributeBarHeight }

    /// The smallest the content of the window can get. The width is what the main bar needs: ten
    /// tools, undo and redo, the automatic mosaic, the zoom, Save and Copy, in English and in
    /// Chinese, with some to spare. Every button that is added to the bar takes 32 points.
    static let minimumContentSize = CGSize(width: 736, height: 360)

    /// How wide the panel of the decoration is (M10.3). It slides out over the right edge of the
    /// canvas, under the bars, which stay as wide as the window. While the user keeps it open the
    /// canvas gives up this much of its room; while it only looks out it does not.
    static let decorationPanelWidth: CGFloat = 264
    /// The tab on the left of the panel, by which it is pulled out and kept: it is at the right
    /// edge of the window when the panel is away, and goes with the panel when it comes.
    static let decorationTabSize = CGSize(width: 22, height: 64)
    /// The window never takes more than this part of the visible area of a display.
    private static let largestShare: CGFloat = 0.9

    static let minimumScale: CGFloat = 0.05
    static let maximumScale: CGFloat = 16
    /// What one step of zooming in or out multiplies or divides by.
    static let zoomStep: CGFloat = 1.25

    // MARK: Opening

    /// How large the content of the window is when it opens on `imageSize` (in image points): the
    /// image with its border, and the two bars. The width and the height are cut to 90% of the
    /// visible area of the display, and are never less than the smallest content; when the
    /// display is too small for that, the smallest content wins.
    ///
    /// - Parameter titleBarHeight: What the system adds above the content (28 on macOS 26).
    static func contentSize(
        forImage imageSize: CGSize, in visibleFrame: CGRect, titleBarHeight: CGFloat
    ) -> CGSize {
        let largest = CGSize(
            width: (visibleFrame.width * largestShare).rounded(.down),
            height: (visibleFrame.height * largestShare - titleBarHeight).rounded(.down))
        // Whole points, rounded up, so the image still fits when it is shown at 100%.
        let wanted = CGSize(
            width: (imageSize.width + 2 * canvasPadding).rounded(.up),
            height: (imageSize.height + 2 * canvasPadding + barsHeight).rounded(.up))
        return CGSize(
            width: max(min(wanted.width, largest.width), minimumContentSize.width),
            height: max(min(wanted.height, largest.height), minimumContentSize.height))
    }

    /// The frame of a window with `contentSize`, in the middle of `visibleFrame`.
    static func windowFrame(
        contentSize: CGSize, titleBarHeight: CGFloat, in visibleFrame: CGRect
    ) -> CGRect {
        let size = CGSize(width: contentSize.width, height: contentSize.height + titleBarHeight)
        return CGRect(
            x: (visibleFrame.midX - size.width / 2).rounded(),
            y: (visibleFrame.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
    }

    /// How far each editor window after the first one is moved from where the rule puts it.
    static let cascadeStep: CGFloat = 24

    /// `frame` for the window that is the `step`-th after the first, which is step 0: moved down
    /// and to the right by 24 points a step, so that the windows do not cover each other. When
    /// the next step would take the window out of `visibleFrame`, the steps start over.
    static func cascaded(_ frame: CGRect, step: Int, in visibleFrame: CGRect) -> CGRect {
        // Down is toward smaller y, in the geometry of AppKit.
        let room = min(visibleFrame.maxX - frame.maxX, frame.minY - visibleFrame.minY)
        let fitting = max(0, Int((room / cascadeStep).rounded(.down)))
        let shift = CGFloat(step % (fitting + 1)) * cascadeStep
        return frame.offsetBy(dx: shift, dy: -shift)
    }

    // MARK: Zoom

    /// The scale that shows the whole image with its border in a viewport of `viewport` points,
    /// and never more than 100%: a small image is not blown up.
    ///
    /// The scale is rounded down to four decimals. Rounded to nearest, or not at all, the image
    /// times the scale can come out a hair larger than the viewport, and the scroll view shows a
    /// scroller for it.
    static func fitScale(imageSize: CGSize, viewport: CGSize) -> CGFloat {
        guard imageSize.width > 0, imageSize.height > 0, viewport.width > 0, viewport.height > 0
        else { return minimumScale }
        let fit = min(
            1, viewport.width / (imageSize.width + 2 * canvasPadding),
            viewport.height / (imageSize.height + 2 * canvasPadding))
        return clamped((fit * 10_000).rounded(.down) / 10_000)
    }

    /// `scale` within the range the editor zooms in: 5% to 1600%.
    static func clamped(_ scale: CGFloat) -> CGFloat {
        min(max(scale, minimumScale), maximumScale)
    }

    static func zoomedIn(from scale: CGFloat) -> CGFloat {
        clamped(scale * zoomStep)
    }

    static func zoomedOut(from scale: CGFloat) -> CGFloat {
        clamped(scale / zoomStep)
    }

    // MARK: Centering

    /// Where the visible part of the canvas may start, given where the scroll view wants it:
    /// never past the canvas, and in the middle when the canvas is smaller than the visible part.
    /// The visible part and the canvas are in the same units, those of the canvas.
    static func constrainedOrigin(
        _ proposed: CGPoint, visibleSize: CGSize, canvasSize: CGSize
    ) -> CGPoint {
        CGPoint(
            x: constrained(proposed.x, visible: visibleSize.width, canvas: canvasSize.width),
            y: constrained(proposed.y, visible: visibleSize.height, canvas: canvasSize.height))
    }

    private static func constrained(_ origin: CGFloat, visible: CGFloat, canvas: CGFloat)
        -> CGFloat
    {
        if visible >= canvas { return (canvas - visible) / 2 }
        return min(max(origin, 0), canvas - visible)
    }
}
