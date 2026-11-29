import AppKit
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "scroll")

/// What a scrolling capture hands over when the user is done (F-101).
struct ScrollCapture: Sendable {
    let shot: Shot
    /// The last picture did not fit, so the long picture may stop short of what the page showed
    /// at the end.
    let isIncomplete: Bool
    /// The picture is as tall as it may get, so the page may go on below it.
    let reachedLimit: Bool
}

/// Why a scrolling capture was given up by the app, not by the user.
enum ScrollFailure: Error, Equatable, Sendable {
    /// The displays changed while the capture went on.
    case displayChanged
    /// The area cannot be captured by scrolling: its first picture cannot be worked with, or the
    /// pictures cannot be put together.
    case areaUnusable
    /// The screen could not be read, again and again.
    case captureKeepsFailing
}

/// How a scrolling capture ended.
enum ScrollOutcome: Sendable {
    /// The user is done: this is the long picture.
    case finished(ScrollCapture)
    /// The user gave up, or something took the screen away (Esc, Cancel). Nothing is kept.
    case cancelled
    /// The user wants to choose the area again. Nothing is kept.
    case reselect
    /// The app gave up: a `ScrollFailure`, or what the system reported.
    case failed(any Error)
}

/// The frame round the area and the control bar, on screen. The session drives them and they
/// report what the user presses in the bar. The real ones are windows; tests use stand-ins.
@MainActor
protocol ScrollSurface: AnyObject {
    /// Puts the frame and the bar on screen round `region`, in global points, on `screen`, with
    /// what `display` says. From now on each press of a button of the bar is reported to
    /// `onPress`.
    func present(
        region: CGRect, on screen: DisplayInfo, showing display: ScrollDisplay,
        onPress: @escaping @MainActor (ScrollBarGeometry.Button) -> Void)
    /// Shows `display`.
    func update(_ display: ScrollDisplay)
    /// Takes the frame and the bar off the screen at once.
    func dismiss()
}

/// The clocks of a session: how long to wait between two pictures, and what time it is.
struct ScrollTiming: Sendable {
    /// The pause after a picture before the next one is taken. A picture takes time of its own,
    /// so the pictures are taken a little less often than this.
    var interval: Duration = .milliseconds(50)
    /// Waits `duration`, or less when the task is cancelled.
    var sleep: @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    /// How long it is since some moment that is the same each time it is asked.
    var now: @Sendable () -> Duration

    static var live: ScrollTiming {
        let clock = ContinuousClock()
        let origin = clock.now
        return ScrollTiming(now: { clock.now - origin })
    }
}

/// One scrolling capture, from the frame and the bar going up to the user being done or giving up
/// (F-101).
///
/// It joins the parts: the sampler takes a picture of the area over and over, the worker puts
/// the pictures together and says in which phase the capture is, the surface shows that and
/// reports the buttons, and the Esc key and the triggers end it from outside. One picture is
/// taken at a time, so a slow one makes the next come later instead of piling up. It ends exactly
/// once, whatever comes first.
@MainActor
final class ScrollSession {
    /// How many pictures in a row may fail to be taken before the capture is given up: with the
    /// pause between two of them, about a second.
    static let failureLimit = 20

    private let area: ScrollSamplingArea
    private let region: CGRect
    private let screen: DisplayInfo
    private let first: Shot
    private let sampler: RegionSampler
    private let surface: any ScrollSurface
    private let escape: EscapeKey
    private let triggers: ScrollTriggers
    private let timing: ScrollTiming
    /// What the capture may do, which is the limits that go with the width of the area unless
    /// the caller asked for others.
    let settings: ScrollStitchSettings

    private var worker: ScrollStitchWorker?
    private var onFinish: (@MainActor (ScrollOutcome) -> Void)?
    private var loop: Task<Void, Never>?
    /// What the surface shows now, so that a picture that changes nothing draws nothing.
    private var shown: ScrollDisplay?
    private var beganAt = Duration.zero
    private var failuresInARow = 0
    /// The capture goes on from the first picture of the sampler, not from the cut: false until
    /// that picture has come.
    private var isSeeded = false
    private var isStarted = false
    /// The user pressed Done: one more picture is taken, and the long picture is put together.
    private var isFinishing = false
    private var isFinished = false

    #if DEBUG
        /// Saves the pictures for tuning, when the environment asks for it.
        var recorder = ScrollFrameRecorder()
        private var tally = Tally()
        private var isFirstPicture = true
    #endif

    /// - Parameters:
    ///   - area: What is captured, which is what `sampler` takes pictures of.
    ///   - region: The same area in global points, which is where the surface goes.
    ///   - screen: The display the area is on.
    ///   - first: The cut of the frozen picture of the display, which is what the user saw when
    ///     choosing the area. It is what the bar and the long picture stand on until the sampler
    ///     takes its first picture, and what they fall back on if it never does. The capture goes
    ///     on from the first picture of the sampler, not from this one: the pictures are only ever
    ///     compared with each other, and a cut may differ from them in what the system did to it.
    ///   - settings: What the capture may do. nil: the limits that go with the width of the area.
    init(
        area: ScrollSamplingArea, region: CGRect, screen: DisplayInfo, first: Shot,
        sampler: RegionSampler, surface: any ScrollSurface, escape: EscapeKey,
        triggers: ScrollTriggers, timing: ScrollTiming = .live,
        settings: ScrollStitchSettings? = nil
    ) {
        self.area = area
        self.region = region
        self.screen = screen
        self.first = first
        self.sampler = sampler
        self.surface = surface
        self.escape = escape
        self.triggers = triggers
        self.timing = timing
        self.settings =
            settings
            ?? ScrollStitchSettings(
                maximumHeight: ScrollLimits.maximumHeight(forWidth: first.image.width))
    }

    /// Shows the frame and the bar and starts taking pictures. `onFinish` is called once, with
    /// how the capture ended, after everything is put back: the frame and the bar are gone and the
    /// keys are let go. Starting a session that has started does nothing.
    func start(onFinish: @escaping @MainActor (ScrollOutcome) -> Void) {
        guard !isStarted else { return }
        isStarted = true
        self.onFinish = onFinish

        guard let worker = ScrollStitchWorker(firstFrame: first.image, settings: settings) else {
            log.error("the first picture of a scrolling capture cannot be worked with")
            finish(.failed(ScrollFailure.areaUnusable))
            return
        }
        self.worker = worker
        beganAt = timing.now()
        shown = worker.initial
        #if DEBUG
            recorder?.record(first.image)
            log.info(
                """
                scroll capture started: \(self.area.pixelWidth) x \(self.area.pixelHeight) px, \
                limit \(self.settings.maximumHeight) rows
                """)
        #endif
        surface.present(region: region, on: screen, showing: worker.initial) { [weak self] in
            self?.press($0)
        }
        if !escape.start({ [weak self] in self?.cancel() }) {
            // The Cancel button still works. Only the key is missing.
            log.error("the Esc hot key could not be registered: the capture goes on without it")
        }
        triggers.start { [weak self] in self?.finish(.failed(ScrollFailure.displayChanged)) }
        loop = Task { [weak self] in await self?.runLoop() }
    }

    /// Runs the capture and returns how it ended.
    func run() async -> ScrollOutcome {
        guard !isStarted else { return .cancelled }
        return await withCheckedContinuation { continuation in
            start { continuation.resume(returning: $0) }
        }
    }

    /// Ends the capture and keeps nothing. Does nothing once it has ended.
    func cancel() {
        finish(.cancelled)
    }

    // MARK: - Buttons

    private func press(_ button: ScrollBarGeometry.Button) {
        guard !isFinished else { return }
        switch button {
        case .cancel:
            finish(.cancelled)
        case .reselect:
            if !isFinishing { finish(.reselect) }
        case .done:
            beginFinishing()
        }
    }

    private func beginFinishing() {
        guard !isFinishing else { return }
        isFinishing = true
        show(ScrollDisplay(phase: .finishing, height: shown?.height ?? first.image.height))
    }

    private func show(_ display: ScrollDisplay) {
        guard display != shown else { return }
        shown = display
        surface.update(display)
    }

    // MARK: - Pictures

    private func runLoop() async {
        while !isFinished {
            if isFinishing {
                await complete()
                return
            }
            await takeOne()
            if isFinished { return }
            if isFinishing { continue }
            await timing.sleep(timing.interval)
        }
    }

    private func takeOne() async {
        let picture: CGImage
        do {
            picture = try await sampler.sample()
        } catch {
            failedToSample(error)
            return
        }
        guard !isFinished, let worker else { return }
        failuresInARow = 0
        #if DEBUG
            recorder?.record(picture)
            checkFirstPicture(picture)
        #endif
        guard isSeeded else {
            seed(with: picture)
            return
        }
        let step = await worker.add(picture, at: timing.now() - beganAt)
        guard !isFinished else { return }
        #if DEBUG
            tally.add(step.outcome)
            noteIfNotSteady(step)
        #endif
        // Once the user is done, the bar says so, and what comes after does not change it.
        if !isFinishing { show(step.display) }
    }

    /// Makes `picture`, the first one the sampler took, the one the capture goes on from. Every
    /// picture after it is compared with it and with those that follow, all of them from the
    /// sampler, so none is held against a cut that was made another way.
    private func seed(with picture: CGImage) {
        isSeeded = true
        guard let seeded = ScrollStitchWorker(firstFrame: picture, settings: settings) else {
            log.error("the first picture a scrolling capture took cannot be worked with")
            finish(.failed(ScrollFailure.areaUnusable))
            return
        }
        worker = seeded
        if !isFinishing { show(seeded.initial) }
    }

    private func failedToSample(_ error: any Error) {
        guard !isFinished else { return }
        // The display is gone: waiting will not bring it back.
        if error as? CaptureEngine.Failure == .displayNotFound {
            log.error("scrolling capture: the display is gone")
            finish(.failed(error))
            return
        }
        // The display has other pixels than the area was chosen on: its mode changed.
        if error as? CaptureEngine.Failure == .areaNotInPicture {
            log.error("scrolling capture: the area is not in the picture of the display")
            finish(.failed(ScrollFailure.displayChanged))
            return
        }
        failuresInARow += 1
        #if DEBUG
            tally.failures += 1
        #endif
        log.error(
            """
            scrolling capture: a picture could not be taken (\(self.failuresInARow) in a row): \
            \(String(describing: error), privacy: .public)
            """)
        if failuresInARow >= Self.failureLimit {
            finish(.failed(ScrollFailure.captureKeepsFailing))
        }
    }

    /// The user is done. The page may have moved since the last picture, by the pause and the
    /// time a picture takes, so one more is taken before the long picture is put together; what
    /// that picture lacks of the end of the page, the capture lacks.
    private func complete() async {
        do {
            let picture = try await sampler.sample()
            if !isFinished, let worker {
                #if DEBUG
                    recorder?.record(picture)
                #endif
                if isSeeded {
                    _ = await worker.add(picture, at: timing.now() - beganAt)
                } else {
                    seed(with: picture)
                }
            }
        } catch {
            // The pictures so far are good: this one is only a bonus.
            log.error(
                """
                the last picture of a scrolling capture could not be taken: \
                \(String(describing: error), privacy: .public)
                """)
        }
        guard !isFinished, let worker else { return }
        let result = await worker.finish()
        guard !isFinished else { return }
        guard let result else {
            log.error("the pictures of a scrolling capture could not be put together")
            finish(.failed(ScrollFailure.areaUnusable))
            return
        }
        finish(
            .finished(
                ScrollCapture(
                    shot: Shot(image: result.image, scale: area.scale),
                    isIncomplete: result.isIncomplete, reachedLimit: result.reachedLimit)))
    }

    // MARK: - Ending

    private func finish(_ outcome: ScrollOutcome) {
        guard isStarted, !isFinished else { return }
        isFinished = true
        loop?.cancel()
        loop = nil
        triggers.stop()
        escape.stop()
        surface.dismiss()
        worker = nil
        #if DEBUG
            log.info(
                """
                scroll capture ended: \(String(describing: outcome), privacy: .public); \
                \(self.tally.summary, privacy: .public)
                """)
        #endif
        let deliver = onFinish
        onFinish = nil
        deliver?(outcome)
    }
}

#if DEBUG
    /// What a capture saw, counted for the log of a dev build: how often the page did not move
    /// matters when it is suspected that a page that moved was taken for one that did not.
    private struct Tally {
        var pictures = 0
        var moved = 0
        var unchanged = 0
        var unmatched = 0
        var failures = 0

        mutating func add(_ outcome: ScrollStitchOutcome) {
            pictures += 1
            switch outcome {
            case .moved: moved += 1
            case .unchanged: unchanged += 1
            case .unmatched: unmatched += 1
            case .limitReached, .finished: break
            }
        }

        var summary: String {
            """
            \(pictures) pictures: \(moved) moved, \(unchanged) unchanged, \(unmatched) did not fit, \
            \(failures) not taken
            """
        }
    }

    extension ScrollSession {
        /// The first picture the sampler takes, set against the cut of the frozen picture that the
        /// capture began with: it is the same part of the same screen, so the verdict should be
        /// that nothing moved. The capture goes on from the picture of the sampler either way; a
        /// verdict that is another says that the sampler does not see the pixels the user saw,
        /// which is the first thing to suspect about a capture that loses track at once.
        fileprivate func checkFirstPicture(_ picture: CGImage) {
            guard isFirstPicture else { return }
            isFirstPicture = false
            guard let before = ScrollProbe(first.image), let after = ScrollProbe(picture) else {
                log.info("scroll capture: the first picture could not be compared with the cut")
                return
            }
            let verdict = settings.estimator.estimate(from: before, to: after, bands: .none)
            log.info(
                "scroll capture: the first picture against the cut: \(String(describing: verdict), privacy: .public)"
            )
        }

        /// A picture that moved the page or did not fit, which is what tuning looks at.
        fileprivate func noteIfNotSteady(_ step: ScrollStitchWorker.Step) {
            switch step.outcome {
            case .moved, .unmatched:
                log.info(
                    """
                    scroll picture: \(String(describing: step.outcome), privacy: .public), \
                    now \(step.display.height) rows, \(String(describing: step.display.phase), privacy: .public)
                    """)
            case .unchanged, .limitReached, .finished:
                break
            }
        }
    }
#endif
