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
    /// What the bar needs of the width besides the room the traffic lights have at its left end
    /// (`EditorChrome.leadingInset`): the zoom, twelve tools, undo and redo, the automatic mosaic,
    /// the QR codes, Save and Copy. In English that is 809 points in the tests, which is about 16
    /// more than in the application, and 16 points are added to it; Chinese is 10 points
    /// narrower. Every button that is added to the bar takes 32 points.
    static let barContentWidth: CGFloat = 825
    /// The least height the content of the window gets.
    static let minimumContentHeight: CGFloat = 360

    /// The smallest the content of the window can get, with the bar that `chrome` says.
    static func minimumContent(for chrome: EditorChrome) -> CGSize {
        CGSize(
            width: barContentWidth + chrome.leadingInset, height: minimumContentHeight)
    }

    /// The same for the chrome the system has been seen to give, which is what the tests and the
    /// previews go by.
    static let minimumContentSize = minimumContent(for: .standard)

    /// How much of the visible area is kept free above the window, and below it, when the window
    /// opens. The layer of the attributes (M10.4) is above the bar and goes out of the window: it
    /// is 47 points high and its tip is 3 above the button, which is 14 below the top of the
    /// window, so it reaches 36 points over the window, and stays 4 from the edge of the screen.
    /// A window that opens with that much above it shows the layer there, and not under the bar
    /// over the canvas; the rest of the 44 is to spare.
    static let layerClearance: CGFloat = 44

    /// How wide the panel of the decoration is (M10.3). It slides out over the right edge of the
    /// canvas, under the bar, which stays as wide as the window. The canvas does not give up any
    /// of its room for it.
    static let decorationPanelWidth: CGFloat = 264
    /// The window never takes more than this part of the visible area of a display.
    private static let largestShare: CGFloat = 0.9

    static let minimumScale: CGFloat = 0.05
    static let maximumScale: CGFloat = 16
    /// What one step of zooming in or out multiplies or divides by.
    static let zoomStep: CGFloat = 1.25

    // MARK: Opening

    /// How large the content of the window is when it opens on `imageSize` (in image points): the
    /// image with its border, and the bar. The window has no title bar of its own, so the content
    /// is the whole window. The width is cut to 90% of the visible area of the display and the
    /// height to the same, and to what leaves `layerClearance` free above and below, whichever is
    /// less; neither is less than the smallest content, which wins when the display is too small
    /// for it.
    ///
    /// - Parameter chrome: The bar of the window, as measured on it.
    static func contentSize(
        forImage imageSize: CGSize, in visibleFrame: CGRect, chrome: EditorChrome
    ) -> CGSize {
        let largest = CGSize(
            width: (visibleFrame.width * largestShare).rounded(.down),
            height: min(
                visibleFrame.height * largestShare, visibleFrame.height - 2 * layerClearance
            ).rounded(.down))
        // Whole points, rounded up, so the image still fits when it is shown at 100%.
        let wanted = CGSize(
            width: (imageSize.width + 2 * canvasPadding).rounded(.up),
            height: (imageSize.height + 2 * canvasPadding + chrome.barHeight).rounded(.up))
        let minimum = minimumContent(for: chrome)
        return CGSize(
            width: max(min(wanted.width, largest.width), minimum.width),
            height: max(min(wanted.height, largest.height), minimum.height))
    }

    /// The frame of a window with `contentSize`, in the middle of `visibleFrame`.
    static func windowFrame(contentSize: CGSize, in visibleFrame: CGRect) -> CGRect {
        CGRect(
            x: (visibleFrame.midX - contentSize.width / 2).rounded(),
            y: (visibleFrame.midY - contentSize.height / 2).rounded(),
            width: contentSize.width, height: contentSize.height)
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
        return roundedDown(
            min(
                1, viewport.width / (imageSize.width + 2 * canvasPadding),
                viewport.height / (imageSize.height + 2 * canvasPadding)))
    }

    /// The scale that shows the whole width of the image with its border in a viewport of
    /// `viewport` points, and never more than 100%. How long the image is does not matter: it is
    /// the scale of the whole image when the width is what holds it back, and larger when the
    /// height is.
    static func fitWidthScale(imageSize: CGSize, viewport: CGSize) -> CGFloat {
        guard imageSize.width > 0, viewport.width > 0 else { return minimumScale }
        return roundedDown(min(1, viewport.width / (imageSize.width + 2 * canvasPadding)))
    }

    /// Below this scale the whole of a picture is too small to work on: the words in it cannot be
    /// read, and the places to point at are too small to hit. A window that would open at less
    /// shows the picture larger, and the rest of it is a scroll away (`EditorZoom.opening`).
    static let legibleScale: CGFloat = 0.5

    /// `scale` rounded down to four decimals, within the range the editor zooms in.
    private static func roundedDown(_ scale: CGFloat) -> CGFloat {
        clamped((scale * 10_000).rounded(.down) / 10_000)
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
