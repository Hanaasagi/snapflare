import CoreGraphics

/// One side of the picture of a scrolling capture: the first frame, and the page that the window
/// went over from it in one direction. A side always sees the window go down, away from the first
/// frame. The side below the first frame sees the page the way it is. The side above it sees the
/// page upside down: its rows are counted from the bottom of the first frame up, so that the
/// window going up is the window going down for it, and the same rules do for both.
///
/// The rows of a frame, the bars at its top and its bottom, and the distances are all given as the
/// side sees them. The frames are not turned round: they are the images that were captured, and
/// only what is written to the canvas, and the picture that comes out of it, are.
///
/// The picture of a side follows the window: it is the page from the first row of the first frame
/// to the last row of the last frame that fitted, and the first frame is in it whatever the window
/// does. A row is not taken from the frame in which it comes into view but from the first one in
/// which it is `settleMargin` rows further away from the first frame, when what the page draws
/// there has settled. What is held back is taken from the frame that reaches furthest when the
/// picture is finished.
///
/// Not thread safe: it is meant to be used from one place at a time.
final class ScrollStitchSide {
    private struct Frame {
        let image: CGImage
        /// The row of the page that the first row of the frame shows, as the side sees it.
        let offset: Int
    }

    /// Where a frame goes, given the frame that reaches furthest.
    private struct Placement {
        /// The bars of the frame that reaches furthest, with a bar at the bottom that the last
        /// comparison found in it if the frame did not show it to be one: it was compared with its
        /// successor only now.
        let known: ScrollBands
        /// The row after the last row of the page that the frame that reaches furthest has, its
        /// bar at the bottom not included.
        let oldEnd: Int
        /// The first and the row after the last row of the page that the new frame has, its bars
        /// not included.
        let windowStart: Int
        let windowEnd: Int

        /// Whether the new frame goes further than the one that reaches furthest, and does not
        /// reach back to it, so that there are rows between them that nobody has seen.
        var leavesAGap: Bool { windowEnd > oldEnd && windowStart > oldEnd }
    }

    private let settings: ScrollStitchSettings
    private let canvas: ScrollCanvas
    private let upsideDown: Bool
    private let frameHeight: Int
    private let margin: Int

    /// The last frame that fitted.
    private var anchor: Frame
    /// The frame that reaches furthest, and the rows of it at the top and the bottom that are
    /// bars. The rows between the rows that were taken so far and its end are still to come from
    /// it.
    private var frontier: Frame
    private var frontierBands = ScrollBands.none
    /// The rows from the first row of the first frame that are in the canvas for good. The canvas
    /// may have more than the picture has: rows that the window went back from.
    private var committed = 0

    /// A side that starts with `firstFrame`, which `canvas` is for.
    init(
        firstFrame: CGImage, settings: ScrollStitchSettings, canvas: ScrollCanvas,
        upsideDown: Bool
    ) {
        self.settings = settings
        self.canvas = canvas
        self.upsideDown = upsideDown
        frameHeight = firstFrame.height
        margin = settings.margin(frameHeight: firstFrame.height)
        let frame = Frame(image: firstFrame, offset: 0)
        anchor = frame
        frontier = frame
    }

    /// The row of the page that the first row of the last frame that fitted shows. It is below
    /// zero while the window is on the other side of the first frame.
    var anchorOffset: Int { anchor.offset }

    /// The height of the picture of this side as it is now.
    var height: Int { bodyEnd + footerRows }

    /// The height of the picture of this side as it is now, the bar at its end not included.
    var bodyHeight: Int { bodyEnd }

    /// How many rows are kept in memory, as the picture is put together: the rows that were
    /// written, up to a whole chunk.
    var heldRows: Int { canvas.heldRows }

    /// Whether the picture is as tall as it may get, so that the page may go on past it. The
    /// picture follows the window, so it is not so any more when the window goes back.
    var reachedLimit: Bool { anchorEnd >= settings.maximumHeight }

    /// The rows of the bar at the end of the picture.
    private var footerRows: Int { frontierBands.bottom }

    /// The row after the last row of the page that the last frame that fitted shows, the bar at
    /// the end included, but not before the end of the first frame, which is in the picture
    /// always.
    private var anchorEnd: Int { max(anchor.offset, 0) + frameHeight }

    /// The row after the last row of the page that the picture has, the bar at the end not
    /// included.
    private var bodyEnd: Int {
        max(0, min(anchorEnd, settings.maximumHeight) - footerRows)
    }

    /// The page did not move: `image` is the newest frame, the one to go on from, and the one
    /// that what is not taken yet comes from. It has what was drawn since, and it does not have
    /// what went away since, such as a scroll bar that faded out.
    func rest(on image: CGImage) {
        let frame = Frame(image: image, offset: anchor.offset)
        if anchor.offset == frontier.offset { frontier = frame }
        anchor = frame
    }

    /// Whether a frame that is `distance` rows further than the last one that fitted, with the
    /// bars `bands` between the two, would leave a gap between itself and what there is.
    func leavesAGap(by distance: Int, bands: ScrollBands) -> Bool {
        placement(ofFrameAt: anchor.offset + distance, bands: bands).leavesAGap
    }

    /// Takes `image`, a frame that is `distance` rows further than the last one that fitted, with
    /// the bars `bands` between the two. The frame must not leave a gap.
    func move(to image: CGImage, by distance: Int, bands: ScrollBands) {
        let frame = Frame(image: image, offset: anchor.offset + distance)
        let placed = placement(ofFrameAt: frame.offset, bands: bands)
        if placed.windowEnd > placed.oldEnd {
            frontierBands = placed.known
            committed = min(committed, placed.oldEnd)
            // Rows that the old frame has and the new one does not: they have to come from the
            // old one now.
            commit(frontier, upTo: placed.windowStart)
            // The rows that are far enough from the end of the new frame.
            commit(frame, upTo: placed.windowEnd - margin)
            frontier = frame
            frontierBands = bands
        } else {
            frontierBands = placed.known
        }
        anchor = frame
    }

    /// Makes the picture of this side, the right way up. Gives nil if there is none.
    func finish() -> CGImage? {
        let end = bodyEnd
        commit(frontier, upTo: end)
        let footer =
            footerRows > 0
            ? canvas.copy(imageRows(frameHeight - footerRows..<frameHeight), of: frontier.image)
            : nil
        return canvas.finishImage(height: end, footer: footer, upsideDown: upsideDown)
    }

    // MARK: Placing a frame

    private func placement(ofFrameAt offset: Int, bands: ScrollBands) -> Placement {
        var known = frontierBands
        if anchor.offset == frontier.offset, bands.bottom > known.bottom {
            known = ScrollBands(top: known.top, bottom: bands.bottom)
        }
        return Placement(
            known: known, oldEnd: frontier.offset + frameHeight - known.bottom,
            windowStart: offset + bands.top, windowEnd: offset + frameHeight - bands.bottom)
    }

    /// Writes the rows of the page from the last one that is in the canvas up to row `end`, from
    /// `frame`, which has to show them. Rows from the limit on are not written: they are not in
    /// the picture, whatever the window does.
    private func commit(_ frame: Frame, upTo end: Int) {
        let end = min(end, settings.maximumHeight - footerRows)
        guard committed < end else { return }
        canvas.write(
            frame.image, rows: imageRows((committed - frame.offset)..<(end - frame.offset)),
            to: committed, upsideDown: upsideDown)
        committed = end
    }

    /// The rows of the captured image that are the rows `rows` of a frame as the side sees it:
    /// the same ones, or those as far from the bottom of the image as `rows` are from the top.
    private func imageRows(_ rows: Range<Int>) -> Range<Int> {
        upsideDown ? (frameHeight - rows.upperBound)..<(frameHeight - rows.lowerBound) : rows
    }
}
