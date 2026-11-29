/// How serious a phase is, which is what the color of the frame says (F-101).
enum ScrollTone: Equatable, Sendable {
    /// Everything is as it should be.
    case normal
    /// The user is asked to do something, or should know of something.
    case attention
    /// The capture cannot go on growing.
    case stop
}

/// Why the pictures stopped fitting, which decides what the bar tells the user to do.
enum ScrollLostCause: Equatable, Sendable {
    /// The page moved farther between two pictures than they have in common, or it changed.
    case tooFast
    /// What the pictures show cannot be told apart: plain or repeating, so there is no telling
    /// how far the page moved.
    case unclear
}

/// What a scrolling capture is doing, as the control bar and the frame tell the user (F-101).
enum ScrollPhase: Equatable, Sendable {
    /// The first picture is taken, and the page has not moved yet.
    case ready
    /// The page moves, and the pictures fit.
    case capturing
    /// Several pictures in a row did not fit the last one that did.
    case lostTrack(ScrollLostCause)
    /// The page has stood still for a while after it moved: the user may be at its end.
    case paused
    /// The picture is within a tenth of the limit.
    case nearLimit
    /// The picture is as tall as it may get.
    case atLimit
    /// The user is done, and the picture is being put together. A capture does not get here by
    /// pictures: the session says so when it is told to finish.
    case finishing

    var tone: ScrollTone {
        switch self {
        case .ready, .capturing, .paused, .finishing: .normal
        case .lostTrack, .nearLimit: .attention
        case .atLimit: .stop
        }
    }
}

/// What the surface shows of a capture: all it needs to draw the bar and the frame.
struct ScrollDisplay: Equatable, Sendable {
    var phase: ScrollPhase
    /// The rows of the picture so far, in pixels.
    var height: Int
}

/// Follows a scrolling capture picture by picture and says in which phase it is (F-101).
///
/// A picture that does not fit is not a phase of its own at once: pictures are taken many times
/// a second, and one that falls in the middle of an animation fits again in the next. The bar
/// says so when `lostAfter` pictures in a row did not fit, and goes back when one does.
struct ScrollProgress: Sendable {
    /// How many pictures in a row have to fail to fit before the bar says so.
    static let lostAfter = 3
    /// How long the page has to stand still, after it moved, before the bar asks whether this
    /// is the end of it.
    static let pausedAfter = Duration.seconds(2)

    private(set) var phase = ScrollPhase.ready
    private(set) var height: Int

    private let maximumHeight: Int
    private var hasMoved = false
    private var isAtLimit: Bool
    private var failuresInARow = 0
    private var lastFailure: ScrollMismatch?
    private var lastMovement: Duration?

    /// - Parameters:
    ///   - height: The rows of the first picture.
    ///   - maximumHeight: The most rows the finished picture may have.
    ///   - reachedLimit: Whether the first picture is at the limit already.
    init(height: Int, maximumHeight: Int, reachedLimit: Bool = false) {
        self.height = height
        self.maximumHeight = maximumHeight
        isAtLimit = reachedLimit
        phase = derivedPhase(at: .zero)
    }

    var display: ScrollDisplay { ScrollDisplay(phase: phase, height: height) }

    /// Takes what became of a picture, taken `time` after the capture began, and the height of
    /// the picture now.
    mutating func record(
        _ outcome: ScrollStitchOutcome, height: Int, reachedLimit: Bool, at time: Duration
    ) {
        self.height = height
        switch outcome {
        case .moved:
            hasMoved = true
            lastMovement = time
            failuresInARow = 0
        case .unchanged:
            failuresInARow = 0
        case .unmatched(let reason):
            failuresInARow += 1
            lastFailure = reason
        case .limitReached, .finished:
            break
        }
        if reachedLimit || outcome == .limitReached { isAtLimit = true }
        phase = derivedPhase(at: time)
    }

    private func derivedPhase(at time: Duration) -> ScrollPhase {
        if isAtLimit { return .atLimit }
        if failuresInARow >= Self.lostAfter { return .lostTrack(cause) }
        if ScrollLimits.isNear(height: height, of: maximumHeight) { return .nearLimit }
        guard hasMoved else { return .ready }
        if let lastMovement, time - lastMovement >= Self.pausedAfter { return .paused }
        return .capturing
    }

    private var cause: ScrollLostCause {
        switch lastFailure {
        case .ambiguous, .tooLittleDetail: .unclear
        case .noMatch, .gap, .differentSize, nil: .tooFast
        }
    }
}
