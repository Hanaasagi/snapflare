import CoreGraphics

/// What a scrolling capture may do, and how it is told apart from the rest of the frame.
struct ScrollStitchSettings: Sendable {
    /// The most rows the finished picture has, the bar at the bottom included.
    var maximumHeight = 30_000
    /// Finds out how far the page moved from one frame to the next.
    var estimator: any ScrollShiftEstimating = ScrollShiftEstimator()
    /// How many rows above the bottom of a frame are not taken from it yet. New rows enter at
    /// the bottom, where a page is often not drawn completely (an image that is still loading),
    /// so a row is taken from the first frame in which it is further up than this. nil: a quarter
    /// of the height of the frame, but at least 32 and at most 320 rows.
    var settleMargin: Int?
    /// The height of the parts that the picture is kept in while it grows.
    var chunkHeight = 1_024

    static let standard = ScrollStitchSettings()

    func margin(frameHeight: Int) -> Int {
        settleMargin ?? min(max(frameHeight / 4, 32), 320)
    }
}

/// What came of a frame that was given to a `ScrollStitcher`.
enum ScrollStitchOutcome: Equatable, Sendable {
    /// The page did not move; the picture is the same.
    case unchanged
    /// The page moved by this many rows, down if positive, and the picture grew by `appended`
    /// rows, which is none if the window went back up.
    case moved(by: Int, appended: Int)
    /// The frame was not used, and the next one is compared with the last one that was.
    case unmatched(ScrollMismatch)
    /// The picture was handed out already.
    case finished
}

/// The finished picture of a scrolling capture.
struct ScrollStitchResult: Sendable {
    let image: CGImage
    /// Whether the last frame that was given did not fit, so that the picture may stop short of
    /// what the window showed at the end.
    let isIncomplete: Bool
    /// Whether the picture is as tall as it may get, so that the page may go on below it.
    let reachedLimit: Bool
}

/// Puts the frames of a window that is scrolled by hand into one tall picture.
///
/// Rows are counted from the first row of the first frame, the page's own rows. Every frame is
/// compared with the last one that fitted, to find out how far the page moved, and the rows that
/// are new are taken from it. Bars that stay on the screen are taken out of the middle of the
/// picture: a bar at the top is in it once, at the top, and a bar at the bottom once, at the end.
///
/// The picture follows the window: it is the page from the first row of the first frame to the
/// last row of the last frame that fitted. A user who scrolls past what they wanted and back up
/// takes the rows they went past out of the picture, and they are put back when the window goes
/// down again; the frames of that do not add anything twice. The first frame is in the picture
/// whatever the window does.
///
/// A row is not taken from the frame in which it comes into view but from the first one in which it
/// is `settleMargin` rows further up, when what the page draws there has settled. What is held
/// back is taken from the frame that reaches furthest down when the picture is finished.
///
/// Not thread safe: it is meant to be used from one place at a time.
final class ScrollStitcher {
    private struct Frame {
        let image: CGImage
        let probe: ScrollProbe
        /// The row of the page that the first row of the frame shows.
        let offset: Int
    }

    private let settings: ScrollStitchSettings
    private let canvas: ScrollCanvas
    private let width: Int
    private let frameHeight: Int
    private let margin: Int

    /// The last frame that fitted: the next frame is compared with it.
    private var anchor: Frame
    /// The frame that reaches furthest down, and the rows of it at the top and the bottom that
    /// are bars. The rows between the rows that were taken so far and its end are still to come
    /// from it.
    private var frontier: Frame
    private var frontierBands = ScrollBands.none
    /// The rows from the start of the page that are in the canvas for good. The canvas may have
    /// more than the picture has: rows that the window went back up from.
    private var committed = 0
    private var finished = false
    private(set) var isIncomplete = false

    /// A capture that starts with `firstFrame`; nil if that cannot be worked with: the frame is no
    /// good, or the limit leaves no room for even one row.
    init?(firstFrame: CGImage, settings: ScrollStitchSettings = .standard) {
        guard settings.maximumHeight >= 1, let probe = ScrollProbe(firstFrame),
            let canvas = ScrollCanvas(
                width: firstFrame.width, chunkHeight: settings.chunkHeight,
                colorSpace: firstFrame.colorSpace)
        else { return nil }
        self.settings = settings
        self.canvas = canvas
        width = firstFrame.width
        frameHeight = firstFrame.height
        margin = settings.margin(frameHeight: firstFrame.height)
        let frame = Frame(image: firstFrame, probe: probe, offset: 0)
        anchor = frame
        frontier = frame
    }

    /// The height of the picture as it is now.
    var height: Int { bodyEnd + footerRows }

    /// How many rows the picture is kept in memory in, as it is put together: the rows that were
    /// written, up to a whole chunk. Nothing is written from the limit on, however far the window
    /// goes.
    var heldRows: Int { canvas.heldRows }

    /// Whether the picture is as tall as it may get, so that the page may go on below it. The
    /// picture follows the window, so it is not so any more when the window goes back up.
    var reachedLimit: Bool { anchorEnd >= settings.maximumHeight }

    /// The rows of the bar at the bottom, which the picture ends with.
    private var footerRows: Int { frontierBands.bottom }

    /// The row after the last row of the page that the last frame that fitted shows, the bar at
    /// the bottom included, but not above the end of the first frame, which is in the picture
    /// always.
    private var anchorEnd: Int { max(anchor.offset, 0) + frameHeight }

    /// The row after the last row of the page that the picture has, the bar at the bottom not
    /// included.
    private var bodyEnd: Int {
        max(0, min(anchorEnd, settings.maximumHeight) - footerRows)
    }

    /// Takes the next frame of the capture.
    func add(_ image: CGImage) -> ScrollStitchOutcome {
        if finished { return .finished }
        guard image.width == width, image.height == frameHeight, let probe = ScrollProbe(image)
        else {
            isIncomplete = true
            return .unmatched(.differentSize)
        }
        let bands = ScrollBands.between(anchor.probe, probe)
        switch settings.estimator.estimate(from: anchor.probe, to: probe, bands: bands) {
        case .unmatched(let reason):
            isIncomplete = true
            return .unmatched(reason)
        case .unchanged:
            isIncomplete = false
            // The page is where it was. The newest frame is the one to compare with, and the one
            // that what is not taken yet comes from: it has what was drawn since, and it does not
            // have what went away since, such as a scroll bar that faded out.
            let frame = Frame(image: image, probe: probe, offset: anchor.offset)
            if anchor.offset == frontier.offset { frontier = frame }
            anchor = frame
            return .unchanged
        case .moved(let distance):
            return place(
                Frame(image: image, probe: probe, offset: anchor.offset + distance),
                distance: distance, bands: bands)
        }
    }

    /// Makes the picture and gives it. Gives nil if there is nothing to give, or when the picture
    /// was handed out already.
    func finish() -> ScrollStitchResult? {
        guard !finished else { return nil }
        finished = true
        let end = bodyEnd
        commit(frontier, upTo: end)
        let footer =
            footerRows > 0
            ? canvas.copy((frameHeight - footerRows)..<frameHeight, of: frontier.image) : nil
        guard let image = canvas.finishImage(height: end, footer: footer) else { return nil }
        return ScrollStitchResult(
            image: image, isIncomplete: isIncomplete, reachedLimit: reachedLimit)
    }

    // MARK: Placing a frame

    private func place(_ frame: Frame, distance: Int, bands: ScrollBands) -> ScrollStitchOutcome {
        let before = bodyEnd

        // A bar at the bottom that the frame that reaches furthest did not show to be one: the
        // frame was compared with its successor only now. Its last rows are the bar, not the page.
        var known = frontierBands
        if anchor.offset == frontier.offset, bands.bottom > known.bottom {
            known = ScrollBands(top: known.top, bottom: bands.bottom)
        }
        let oldEnd = frontier.offset + frameHeight - known.bottom
        let windowStart = frame.offset + bands.top
        let windowEnd = frame.offset + frameHeight - bands.bottom

        if windowEnd > oldEnd {
            guard windowStart <= oldEnd else {
                isIncomplete = true
                return .unmatched(.gap)
            }
            frontierBands = known
            committed = min(committed, oldEnd)
            // Rows that the old frame has and the new one does not: they have to come from the
            // old one now.
            commit(frontier, upTo: windowStart)
            // The rows that are far enough from the bottom of the new frame.
            commit(frame, upTo: windowEnd - margin)
            frontier = frame
            frontierBands = bands
        } else {
            frontierBands = known
        }

        anchor = frame
        isIncomplete = false
        return .moved(by: distance, appended: max(0, bodyEnd - before))
    }

    /// Writes the rows of the page from the last one that is in the canvas up to row `end`, from
    /// `frame`, which has to show them. Rows from the limit on are not written: they are not in
    /// the picture, whatever the window does.
    private func commit(_ frame: Frame, upTo end: Int) {
        let end = min(end, settings.maximumHeight - footerRows)
        guard committed < end else { return }
        canvas.write(
            frame.image, rows: (committed - frame.offset)..<(end - frame.offset), to: committed)
        committed = end
    }
}
