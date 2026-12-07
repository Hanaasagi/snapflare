import AppKit

/// The picture of a preview (F-013 "空格预览"): the part of the original that the window shows,
/// at the size `PeekGeometry` worked out, and, for a picture too long to be shown whole, the
/// scrolling of it with the wheel or the trackpad.
///
/// It draws the part itself (`CGImage.cropping(to:)`) and keeps the offset itself
/// (`PeekScroll`) instead of putting the picture in an `NSScrollView`: a picture 30,000 points
/// long would need a layer as large as itself, and the row of tiles of the drawer is made the
/// same way (ADR-034). The wheel is all it listens to: the preview takes no keys, no clicks and
/// no focus.
final class PeekPictureView: NSView {
    /// How round the corners of the window are, like the ones of the drawer.
    static let cornerRadius: CGFloat = 12
    /// How long the scroll indicator stays after the picture was shown or scrolled, and how long
    /// it takes to fade.
    static let indicatorHold: TimeInterval = 0.8
    static let indicatorFade: TimeInterval = 0.3

    /// How far the ends of the indicator are from the corners, how far its side is from the edge
    /// of the window, how thick it is and how short it can get.
    private static let indicatorInset: CGFloat = 6
    private static let indicatorGap: CGFloat = 4
    private static let indicatorThickness: CGFloat = 4
    private static let indicatorShortest: CGFloat = 24

    private var picture: CGImage?
    private var scroll = PeekScroll(layout: PeekGeometry.Layout(frame: .zero, content: .zero))
    private let indicatorLayer = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        indicatorLayer.backgroundColor = CGColor(gray: 0.3, alpha: 0.65)
        indicatorLayer.borderColor = CGColor(gray: 1, alpha: 0.55)
        indicatorLayer.borderWidth = 0.5
        indicatorLayer.cornerRadius = Self.indicatorThickness / 2
        indicatorLayer.opacity = 0
        layer?.addSublayer(indicatorLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("PeekPictureView is made in code")
    }

    override var isOpaque: Bool { false }

    // MARK: - What it shows

    /// Shows `picture` as `layout` says, from its start. The view has the size of `layout.frame`.
    func show(_ picture: CGImage, layout: PeekGeometry.Layout) {
        self.picture = picture
        scroll = PeekScroll(layout: layout)
        needsDisplay = true
        updateIndicator()
    }

    /// Lets go of the picture, which can be large.
    func clear() {
        picture = nil
        scroll = PeekScroll(layout: PeekGeometry.Layout(frame: .zero, content: .zero))
        indicatorLayer.removeAllAnimations()
        indicatorLayer.opacity = 0
        needsDisplay = true
    }

    /// How far the picture is scrolled along the side it is too long for.
    var offset: CGFloat { scroll.offset }

    /// Which side the picture scrolls along; nil when it is shown whole.
    var scrollAxis: PeekGeometry.Axis? { scroll.axis }

    // MARK: - The wheel

    override func scrollWheel(with event: NSEvent) {
        guard scroll.axis != nil else { return }
        scroll.wheel(
            deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY,
            precise: event.hasPreciseScrollingDeltas)
        needsDisplay = true
        updateIndicator()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let edge = NSBezierPath(
            roundedRect: bounds, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
        context.saveGState()
        edge.addClip()
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        if let picture, let part = visiblePart(of: picture) {
            context.interpolationQuality = .high
            context.draw(part.image, in: part.frame)
        }
        context.restoreGState()

        NSColor.separatorColor.setStroke()
        let border = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.cornerRadius - 0.5,
            yRadius: Self.cornerRadius - 0.5)
        border.lineWidth = 1
        border.stroke()
    }

    /// The part of the picture the window shows, cut out of the original, and where it goes in
    /// the view. A picture that does not fill the window stands in the middle of it.
    private func visiblePart(of picture: CGImage) -> (image: CGImage, frame: CGRect)? {
        let shown = scroll.visible
        let source = Self.sourceRect(
            of: CGRect(
                x: shown.minX.rounded(), y: shown.minY.rounded(), width: shown.width,
                height: shown.height),
            content: scroll.content,
            pixels: CGSize(width: picture.width, height: picture.height))
        guard !source.isEmpty, let part = picture.cropping(to: source) else { return nil }
        let left = ((bounds.width - shown.width) / 2).rounded(.down)
        let top = ((bounds.height - shown.height) / 2).rounded(.down)
        // The view is not flipped, and `shown` is measured from the top.
        let frame = CGRect(
            x: left, y: bounds.height - top - shown.height, width: shown.width,
            height: shown.height)
        return (part, frame)
    }

    /// Where, in the pixels of the original, the part `visible` of the picture is. `visible` is
    /// measured from the top left of the picture drawn at `content` points; the pixels count from
    /// the top left too. The result is whole pixels, and inside the picture.
    static func sourceRect(of visible: CGRect, content: CGSize, pixels: CGSize) -> CGRect {
        guard content.width > 0, content.height > 0 else { return .zero }
        let scaleX = pixels.width / content.width
        let scaleY = pixels.height / content.height
        return CGRect(
            x: visible.minX * scaleX, y: visible.minY * scaleY, width: visible.width * scaleX,
            height: visible.height * scaleY
        )
        .integral
        .intersection(CGRect(origin: .zero, size: pixels))
    }

    // MARK: - The scroll indicator

    /// Where the scroll indicator is in the view, a thin bar along the side that scrolls; nil
    /// when the picture is shown whole.
    var indicatorFrame: CGRect? {
        guard let axis = scroll.axis, let thumb = scroll.indicator else { return nil }
        let inset = Self.indicatorInset
        let gap = Self.indicatorGap
        let thickness = Self.indicatorThickness
        switch axis {
        case .vertical:
            let track = bounds.height - 2 * inset
            let length = min(track, max(Self.indicatorShortest, thumb.length * track))
            let start = min(thumb.start * track, track - length)
            // The view is not flipped, and `start` is measured from the top.
            return CGRect(
                x: bounds.width - gap - thickness, y: bounds.height - inset - start - length,
                width: thickness, height: length)
        case .horizontal:
            let track = bounds.width - 2 * inset
            let length = min(track, max(Self.indicatorShortest, thumb.length * track))
            let start = min(thumb.start * track, track - length)
            return CGRect(x: inset + start, y: gap, width: length, height: thickness)
        }
    }

    override func layout() {
        super.layout()
        placeIndicator()
    }

    /// Puts the indicator where the scroll is, and shows it, to fade a moment later.
    private func updateIndicator() {
        placeIndicator()
        indicatorLayer.removeAllAnimations()
        guard indicatorFrame != nil else {
            indicatorLayer.opacity = 0
            return
        }
        // The value at rest is hidden. The animation holds the visible value from the start
        // until its own begin time, and then fades to it.
        indicatorLayer.opacity = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let now = indicatorLayer.convertTime(CACurrentMediaTime(), from: nil)
        fade.beginTime = now + Self.indicatorHold
        fade.duration = Self.indicatorFade
        fade.fillMode = .backwards
        indicatorLayer.add(fade, forKey: "fade")
    }

    private func placeIndicator() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        indicatorLayer.frame = indicatorFrame ?? .zero
        CATransaction.commit()
    }
}
