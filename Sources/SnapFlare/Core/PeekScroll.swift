import CoreGraphics

/// Where a preview that is too long to be shown whole is scrolled to, and how the wheel and the
/// trackpad move it (F-013 "空格预览"). A plain value: the view draws what `visible` says.
///
/// The picture scrolls along one side, `PeekGeometry.Layout.scrollAxis`. `offset` is how far the
/// window is from the start of that side: the top of a tall picture, the left of a wide one. A
/// picture that is shown whole has nothing to scroll, and every call that would scroll it does
/// nothing.
struct PeekScroll: Equatable, Sendable {
    /// How many points a step of a mouse wheel moves the picture: a wheel reports lines, a
    /// trackpad reports points.
    static let lineStep: CGFloat = 12

    let axis: PeekGeometry.Axis?
    /// The size of the window, which is what shows the picture.
    let viewport: CGSize
    /// The size of the whole picture as it is drawn.
    let content: CGSize
    /// How far the window is from the start of the side the picture scrolls along; zero to
    /// `maximumOffset`.
    private(set) var offset: CGFloat = 0

    init(layout: PeekGeometry.Layout) {
        axis = layout.scrollAxis
        viewport = layout.frame.size
        content = layout.content
    }

    /// The farthest `offset` can go: the window at the end of the picture.
    var maximumOffset: CGFloat {
        switch axis {
        case .vertical: max(0, content.height - viewport.height)
        case .horizontal: max(0, content.width - viewport.width)
        case nil: 0
        }
    }

    /// Moves the window `delta` points toward the end of the picture, or toward its start when
    /// `delta` is negative. It stops at either end.
    mutating func scroll(by delta: CGFloat) {
        offset = min(max(offset + delta, 0), maximumOffset)
    }

    /// The wheel or the trackpad moved by `deltaX` and `deltaY`, as the system reports them
    /// (`scrollingDeltaX`, `scrollingDeltaY`), with the content following the fingers. A tall
    /// picture follows the vertical movement; a wide one the horizontal movement, or the
    /// vertical one when there is none, which is all a mouse wheel has.
    mutating func wheel(deltaX: CGFloat, deltaY: CGFloat, precise: Bool) {
        let along: CGFloat
        switch axis {
        case .vertical: along = deltaY
        case .horizontal: along = deltaX != 0 ? deltaX : deltaY
        case nil: return
        }
        scroll(by: -(precise ? along : along * Self.lineStep))
    }

    /// The part of the picture the window shows, in the points of the picture as it is drawn,
    /// measured from its top left corner. A picture that is shown whole is all of it.
    var visible: CGRect {
        switch axis {
        case .vertical:
            CGRect(
                x: 0, y: offset, width: content.width,
                height: min(viewport.height, content.height))
        case .horizontal:
            CGRect(
                x: offset, y: 0, width: min(viewport.width, content.width),
                height: content.height)
        case nil:
            CGRect(origin: .zero, size: content)
        }
    }

    /// Where the thumb of the scroll indicator is along its track, as fractions of the track from
    /// its start: the start of the thumb and its length. Nil when there is nothing to scroll.
    var indicator: (start: CGFloat, length: CGFloat)? {
        guard let axis else { return nil }
        let whole = axis == .vertical ? content.height : content.width
        let shown = axis == .vertical ? viewport.height : viewport.width
        guard whole > 0 else { return nil }
        return (offset / whole, min(1, shown / whole))
    }
}
