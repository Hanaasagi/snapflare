import CoreGraphics

/// Keeps a `ScrollStitcher` and says in which phase its capture is, away from the main actor
/// (F-101).
///
/// The stitcher is not thread safe and takes a few milliseconds a picture, so it lives in an actor
/// of its own: one picture at a time, and the main actor does not wait for the work.
actor ScrollStitchWorker {
    /// What became of one picture, and what the capture looks like now.
    struct Step: Sendable {
        let outcome: ScrollStitchOutcome
        let display: ScrollDisplay
    }

    /// What the capture looks like before the second picture.
    nonisolated let initial: ScrollDisplay

    private let stitcher: ScrollStitcher
    private var progress: ScrollProgress

    /// A capture that starts with `firstFrame`; nil if that picture cannot be worked with.
    init?(firstFrame: CGImage, settings: ScrollStitchSettings) {
        guard let stitcher = ScrollStitcher(firstFrame: firstFrame, settings: settings) else {
            return nil
        }
        let progress = ScrollProgress(
            height: stitcher.height, maximumHeight: settings.maximumHeight,
            reachedLimit: stitcher.reachedLimit)
        self.stitcher = stitcher
        self.progress = progress
        initial = progress.display
    }

    /// Takes the next picture, which was taken `time` after the capture began.
    func add(_ picture: CGImage, at time: Duration) -> Step {
        let outcome = stitcher.add(picture)
        progress.record(
            outcome, height: stitcher.height, reachedLimit: stitcher.reachedLimit, at: time)
        return Step(outcome: outcome, display: progress.display)
    }

    /// The finished picture, once; nil if it cannot be made.
    func finish() -> ScrollStitchResult? {
        stitcher.finish()
    }
}
