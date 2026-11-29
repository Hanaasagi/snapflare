import CoreGraphics

/// What a scrolling capture may do, and how it is told apart from the rest of the frame.
struct ScrollStitchSettings: Sendable {
    /// The most rows the finished picture has, the bars at its top and bottom included.
    var maximumHeight = 30_000
    /// Finds out how far the page moved from one frame to the next.
    var estimator: any ScrollShiftEstimating = ScrollShiftEstimator()
    /// How many rows from the edge of a frame that new rows enter at are not taken from it yet.
    /// New rows enter at the bottom of the window when it goes down (and at the top when it goes
    /// up), where a page is often not drawn completely (an image that is still loading), so a row
    /// is taken from the first frame in which it is further in than this. nil: a quarter of the
    /// height of the frame, but at least 32 and at most 320 rows.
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
    /// The page moved by this many rows, down if positive and up if negative, and the picture
    /// grew by `appended` rows of the page, not counting the bar at its end, which moves along. It
    /// grew by none if the window went back towards the first frame.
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
    /// Whether the picture is as tall as it may get, so that the page may go on past it.
    let reachedLimit: Bool
}

/// Puts the frames of a window that is scrolled by hand into one tall picture.
///
/// Rows are counted from the first row of the first frame, the page's own rows; the rows above it
/// have negative numbers. Every frame is compared with the last one that fitted, to find out how
/// far the page moved, and the rows that are new are taken from it. Bars that stay on the screen
/// are taken out of the middle of the picture: a bar at the top is in it once, at the top, and a
/// bar at the bottom once, at the end.
///
/// The window may go either way from the first frame: a terminal, whose newest lines are at the
/// bottom, is captured by going up, a page by going down. The picture follows the window: it is
/// the first frame and the page between it and the last frame that fitted, so it is made of the
/// page below the first frame while the window is below it, and of the page above while the
/// window is above. A user who scrolls past what they wanted and back takes the rows they went
/// past out of the picture, and they are put back when the window goes that way again; the
/// frames of that do not add anything twice. The first frame is in the picture whatever the
/// window does.
///
/// The two ways are a side each (`ScrollStitchSide`), and the side above the first frame sees the
/// page upside down, so that the window going up is going down for it. How far the page moved is
/// found out once, with the frames the way they are, and both sides take the frame, so that they
/// agree on what fitted, and the one that the window is not on is ready when it comes back.
///
/// Not thread safe: it is meant to be used from one place at a time.
final class ScrollStitcher {
    private let width: Int
    private let frameHeight: Int
    private let settings: ScrollStitchSettings

    /// The side of the picture below the first frame, which sees the page as it is.
    private let down: ScrollStitchSide
    /// The side of the picture above the first frame, which sees the page upside down.
    private let up: ScrollStitchSide
    /// The last frame that fitted: the next frame is compared with it.
    private var anchor: ScrollProbe
    private var finished = false
    private(set) var isIncomplete = false

    /// A capture that starts with `firstFrame`; nil if that cannot be worked with: the frame is no
    /// good, or the limit leaves no room for even one row.
    init?(firstFrame: CGImage, settings: ScrollStitchSettings = .standard) {
        guard settings.maximumHeight >= 1, let probe = ScrollProbe(firstFrame),
            let downCanvas = ScrollCanvas(
                width: firstFrame.width, chunkHeight: settings.chunkHeight,
                colorSpace: firstFrame.colorSpace),
            let upCanvas = ScrollCanvas(
                width: firstFrame.width, chunkHeight: settings.chunkHeight,
                colorSpace: firstFrame.colorSpace)
        else { return nil }
        self.settings = settings
        width = firstFrame.width
        frameHeight = firstFrame.height
        anchor = probe
        down = ScrollStitchSide(
            firstFrame: firstFrame, settings: settings, canvas: downCanvas, upsideDown: false)
        up = ScrollStitchSide(
            firstFrame: firstFrame, settings: settings, canvas: upCanvas, upsideDown: true)
    }

    /// The side that the window is on: the one above the first frame while the window is above it.
    private var current: ScrollStitchSide { down.anchorOffset < 0 ? up : down }

    /// The height of the picture as it is now.
    var height: Int { current.height }

    /// How many rows the picture is kept in memory in, as it is put together: the rows that were
    /// written, up to a whole chunk, on both sides of the first frame. Nothing is written from the
    /// limit on, however far the window goes, so it is twice the limit at the most, when the
    /// window has gone to the limit on one side and then to the limit on the other.
    var heldRows: Int { down.heldRows + up.heldRows }

    /// Whether the picture is as tall as it may get, so that the page may go on past it. The
    /// picture follows the window, so it is not so any more when the window goes back.
    var reachedLimit: Bool { current.reachedLimit }

    /// Takes the next frame of the capture.
    func add(_ image: CGImage) -> ScrollStitchOutcome {
        if finished { return .finished }
        guard image.width == width, image.height == frameHeight, let probe = ScrollProbe(image)
        else {
            isIncomplete = true
            return .unmatched(.differentSize)
        }
        let bands = ScrollBands.between(anchor, probe)
        switch settings.estimator.estimate(from: anchor, to: probe, bands: bands) {
        case .unmatched(let reason):
            isIncomplete = true
            return .unmatched(reason)
        case .unchanged:
            isIncomplete = false
            down.rest(on: image)
            up.rest(on: image)
            anchor = probe
            return .unchanged
        case .moved(let distance):
            // For the side above the first frame the page moved the other way, and the bar at
            // the top is the bar at the bottom.
            guard !down.leavesAGap(by: distance, bands: bands),
                !up.leavesAGap(by: -distance, bands: bands.mirrored)
            else {
                isIncomplete = true
                return .unmatched(.gap)
            }
            let before = current.bodyHeight
            down.move(to: image, by: distance, bands: bands)
            up.move(to: image, by: -distance, bands: bands.mirrored)
            anchor = probe
            isIncomplete = false
            // The rows that came to the picture do not include the bar at its end: it is in the
            // picture once, and moves along with its end.
            return .moved(by: distance, appended: max(0, current.bodyHeight - before))
        }
    }

    /// Makes the picture and gives it. Gives nil if there is nothing to give, or when the picture
    /// was handed out already.
    func finish() -> ScrollStitchResult? {
        guard !finished else { return nil }
        finished = true
        let side = current
        let reachedLimit = side.reachedLimit
        guard let image = side.finish() else { return nil }
        return ScrollStitchResult(
            image: image, isIncomplete: isIncomplete, reachedLimit: reachedLimit)
    }
}
