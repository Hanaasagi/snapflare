import CoreGraphics

/// The numbers of how a selection looks and where the mouse takes hold of it (M10.7). There are
/// two families. The *object* family is the selection of an annotation: a frame with a gap round
/// a shape, round handles, and a thin line for a line or a stroke. The *frame* family is the
/// selection of a region: the region of a capture, the region of the quick edit and the choice of
/// a crop, with brackets on the corners and short bars on the middles of the edges, all of it
/// outside what is chosen.
///
/// Every length here is in points of the screen. A selection does not grow with the zoom of the
/// editor, so what draws it, and what finds the mouse on it, multiplies the lengths by `unit`, the
/// size of a screen point in the coordinates it works in: 1 / zoom in image points, 1 on the
/// screen itself.
enum SelectionChrome {
    // MARK: Lines

    /// The width of the thin line that is the selection of a line, an arrow or a stroke. It is
    /// here and only here so that it is one number to change when it has been seen on a screen.
    static let hairlineWidth: CGFloat = 1
    /// The same with Increase Contrast on.
    static let strongHairlineWidth: CGFloat = 2

    // MARK: The object family

    /// How far the frame of a shape is from what is painted of it.
    static let frameGap: CGFloat = 4
    /// The same for a text and a spotlight, which are their boxes and nothing round them.
    static let tightFrameGap: CGFloat = 2
    /// No side of a frame is shorter than this: a small shape gets a frame round its middle that
    /// the handles can stand on without covering it.
    static let minimumFrameSide: CGFloat = 28

    /// The round handle on a corner of a frame, and while the mouse is on it.
    static let cornerHandleDiameter: CGFloat = 8
    static let cornerHandleHoverDiameter: CGFloat = 10
    /// Half the side of the square the mouse takes a corner handle in: 16 across, which is more
    /// than what is seen and less than the 20 a pointer is given on its own.
    static let cornerHandleReach: CGFloat = 8

    /// How far beyond the frame the strip that an edge is taken in reaches. With the gap that is
    /// a strip 8 wide outside the shape, and never inside it, where the shape is.
    static let edgeStripBeyondFrame: CGFloat = 4
    /// An edge shorter than this is not taken: it is too short to hit apart from the corners.
    static let minimumEdgeLength: CGFloat = 44

    /// The round end of a line or an arrow, and while the mouse is on it: larger than a corner
    /// handle, because the end of a line is taken from any direction.
    static let lineEndDiameter: CGFloat = 10
    static let lineEndHoverDiameter: CGFloat = 12
    static let lineEndReach: CGFloat = 10
    /// How far above the circle the tip handle of a plain step marker rests (M12.3), ready to be
    /// dragged out into an arrow.
    static let stepTipRestOffset: CGFloat = 8
    /// A line shorter than this has its ends drawn this far apart, along it, so that there is
    /// something to take hold of on each of them.
    static let minimumLineSpan: CGFloat = 24

    // MARK: The bend of an arrow (M11.11)

    /// A **straight** arrow shorter than this has no middle handle: its handle is on the line,
    /// between the ends, and three squares of 20 would crowd. The same number as an edge that is
    /// too short to take, for the same reason: at 44 the middle is 22 from each end, clear of both
    /// their squares. A bent arrow keeps its handle and its guide whatever its length: the handle
    /// is off the line (L4, 2026-12-29).
    static let minimumSpanForBend: CGFloat = 44
    /// The middle handle dragged this near the line between the ends makes the arrow straight
    /// again. Measured across the line, so it can be let go anywhere along it.
    static let bendSnapToStraight: CGFloat = 4
    /// The dashes of the guide line from the middle of the chord to the middle handle: as long on
    /// as off. It is the only dashed thing the object family draws.
    static let bendTetherDash: CGFloat = 3
    /// How far the polyline of the thin line along a curve may be from the curve. A quarter of a
    /// point of the screen is finer than the line is wide.
    static let hairlineCurveTolerance: CGFloat = 0.25

    // MARK: The frame family

    /// The arm of a bracket, along the edge of the region, and how thick the marks are, at rest
    /// and while the mouse is on one or presses it.
    static let bracketArm: CGFloat = 14
    static let markThickness: CGFloat = 3
    static let activeMarkThickness: CGFloat = 4.5
    /// The bar on the middle of an edge, along the edge. The bars are there only when the short
    /// side of the region is this long: on a small region four bars and four brackets are a
    /// crowd.
    static let barLength: CGFloat = 22
    static let minimumSideForBars: CGFloat = 56

    /// The square a corner is taken in is this large at most, and 1/3 of the short side when the
    /// region is smaller than 72. Two thirds of it are outside the region and one third inside.
    static let cornerZoneSide: CGFloat = 24
    /// The band an edge is taken in: this far outside the region and this far inside it, scaled
    /// down with the corner square for a small region.
    static let edgeBandOutside: CGFloat = 10
    static let edgeBandInside: CGFloat = 4
}
