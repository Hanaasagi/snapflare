import CoreGraphics

/// Everything the magnifier card needs to render one frame (F-021).
///
/// This is the DTO the session hands to the surface. It lives in the app layer, not in the view:
/// the session and `SelectionSurface` must not depend on a type defined by `Views/`.
struct MagnifierCardState: Equatable {
    /// The display the card is on.
    let display: CGDirectDisplayID
    /// The card frame in the container view's coordinate system (AppKit, y-up from display bottom).
    let cardFrame: CGRect
    /// A `PixelSampler.cellCount × cellCount` pixel patch of the frozen display.
    let patch: CGImage
    /// The sampled color; nil when sampling failed.
    let color: MagnifierColor?
    /// Cursor device-pixel x, counted from the left edge of the display.
    let deviceX: Int
    /// Cursor device-pixel y, counted from the top edge of the display (y grows down).
    let deviceY: Int
    /// The color format to show.
    let colorFormat: MagnifierColorFormat
    /// Whether the "Copied ✓" feedback is active (1 second after C is pressed).
    let isCopied: Bool
    /// The current aspect ratio.
    let ratio: SelectionRatio
    /// Whether a drag is active (dims R and Space rows).
    let isDragging: Bool
    /// The current session purpose (determines Space row label).
    let purpose: SelectionPurpose
    /// The display scale, for text layer contentsScale.
    let scale: CGFloat

    static func == (lhs: MagnifierCardState, rhs: MagnifierCardState) -> Bool {
        lhs.display == rhs.display
            && lhs.cardFrame == rhs.cardFrame
            && lhs.patch === rhs.patch  // identity: same image object
            && lhs.color == rhs.color
            && lhs.deviceX == rhs.deviceX
            && lhs.deviceY == rhs.deviceY
            && lhs.colorFormat == rhs.colorFormat
            && lhs.isCopied == rhs.isCopied
            && lhs.ratio == rhs.ratio
            && lhs.isDragging == rhs.isDragging
            && lhs.purpose == rhs.purpose
            && lhs.scale == rhs.scale
    }
}
