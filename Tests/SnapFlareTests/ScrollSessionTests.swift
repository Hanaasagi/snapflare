import CoreGraphics
import Foundation
import Testing
import os

@testable import SnapFlare

// MARK: - Stand-ins

/// The frame and the bar, as a list of what the session asked of them.
@MainActor
private final class FakeSurface: ScrollSurface {
    private(set) var presented: (region: CGRect, screen: DisplayInfo, display: ScrollDisplay)?
    private(set) var updates: [ScrollDisplay] = []
    private(set) var dismissCount = 0
    private var onPress: (@MainActor (ScrollBarGeometry.Button) -> Void)?

    func present(
        region: CGRect, on screen: DisplayInfo, showing display: ScrollDisplay,
        onPress: @escaping @MainActor (ScrollBarGeometry.Button) -> Void
    ) {
        presented = (region, screen, display)
        self.onPress = onPress
    }

    func update(_ display: ScrollDisplay) {
        updates.append(display)
    }

    func dismiss() {
        dismissCount += 1
    }

    /// What the user does with the bar.
    func press(_ button: ScrollBarGeometry.Button) {
        onPress?(button)
    }
}

@MainActor
private final class FakeEscape {
    var accepts = true
    private(set) var started = 0
    private(set) var stopped = 0
    private var handler: (@MainActor () -> Void)?

    var key: EscapeKey {
        EscapeKey(
            start: { [self] handler in
                started += 1
                self.handler = handler
                return accepts
            },
            stop: { [self] in stopped += 1 })
    }

    func press() {
        handler?()
    }
}

@MainActor
private final class FakeTriggers {
    private(set) var started = 0
    private(set) var stopped = 0
    private var handler: (@MainActor () -> Void)?

    var triggers: ScrollTriggers {
        ScrollTriggers(
            start: { [self] handler in
                started += 1
                self.handler = handler
            },
            stop: { [self] in stopped += 1 })
    }

    func fire() {
        handler?()
    }
}

/// What time it is for the session, which a test sets.
private final class FakeClock: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: Duration.zero)

    var value: Duration { lock.withLock { $0 } }

    func set(_ time: Duration) {
        lock.withLock { $0 = time }
    }
}

/// A sampler that gives the pictures it was told to give, one for each call, and the last one
/// over and over when it has none left, like a screen that does not change. Before the first one
/// it has been given `rest`.
private final class ScriptedSampler: @unchecked Sendable {
    struct Entry {
        var result: Result<CGImage, any Error>
        /// What the clock says when the picture arrives.
        var time: Duration?
        /// What the user presses while this picture is being taken.
        var presses: [ScrollBarGeometry.Button] = []
    }

    private struct State {
        var next = 0
        var calls = 0
        var inFlight = 0
        var peakInFlight = 0
        /// The last picture that was given, which a screen that does not change gives again.
        var last: CGImage?
    }

    private let entries: [Entry]
    private let rest: CGImage
    private let clock: FakeClock
    private let surface: FakeSurface
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(entries: [Entry], rest: CGImage, clock: FakeClock, surface: FakeSurface) {
        self.entries = entries
        self.rest = rest
        self.clock = clock
        self.surface = surface
    }

    var calls: Int { state.withLock { $0.calls } }
    var peakInFlight: Int { state.withLock { $0.peakInFlight } }

    var sampler: RegionSampler {
        RegionSampler { [self] in try await sample() }
    }

    private func sample() async throws -> CGImage {
        let entry: Entry? = state.withLock { state in
            state.calls += 1
            state.inFlight += 1
            state.peakInFlight = max(state.peakInFlight, state.inFlight)
            defer { state.next += 1 }
            return state.next < entries.count ? entries[state.next] : nil
        }
        // A suspension point, so that two calls that were not kept apart would overlap here.
        await Task.yield()
        for button in entry?.presses ?? [] {
            await MainActor.run { surface.press(button) }
        }
        if let time = entry?.time { clock.set(time) }
        state.withLock { $0.inFlight -= 1 }
        guard let entry else { return state.withLock { $0.last } ?? rest }
        let picture = try entry.result.get()
        state.withLock { $0.last = picture }
        return picture
    }
}

private struct SomeError: Error {}

extension ScrollOutcome {
    fileprivate var capture: ScrollCapture? {
        if case .finished(let capture) = self { capture } else { nil }
    }

    fileprivate var failure: (any Error)? {
        if case .failed(let error) = self { error } else { nil }
    }

    fileprivate var isCancelled: Bool {
        if case .cancelled = self { true } else { false }
    }

    fileprivate var isReselect: Bool {
        if case .reselect = self { true } else { false }
    }
}

/// Polls until `condition` holds, so a test can wait for work that runs on another task.
///
/// The limit only decides how long a test that is wrong takes to fail; one that is right returns
/// as soon as the condition holds. It is long because the tests of the suite share one main
/// actor: another test can hold it for seconds, and the work that is waited for does not get its
/// turn until it lets go.
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    let deadline = ContinuousClock.now + .seconds(30)
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(2))
    }
}

/// A session over a scene, with every stand-in it needs.
@MainActor
private final class Harness {
    static let scale: CGFloat = 2

    let scene: ScrollScene
    let surface = FakeSurface()
    let escape = FakeEscape()
    let triggers = FakeTriggers()
    let clock = FakeClock()
    /// What the session waited for between its pictures.
    let sleeps = OSAllocatedUnfairLock<[Duration]>(initialState: [])
    let region: CGRect
    let screen = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982))
    private(set) var sampler: ScriptedSampler!
    private(set) var session: ScrollSession!
    private(set) var outcomes: [ScrollOutcome] = []

    /// - Parameters:
    ///   - start: The offset of the page that the window shows when the capture begins.
    ///   - cut: The cut of the frozen picture that the session is given. nil: the first frame of
    ///     the scene, which is what the sampler sees first on a screen that stands still.
    ///   - seeding: Whether the sampler gives the first frame of the scene as its first picture,
    ///     before `entries`, as the first picture of a real capture is the one that the cut was
    ///     made from. A test of what happens when the first picture does not come turns it off.
    ///   - entries: What the sampler gives. After them it gives the last picture again.
    ///   - settings: The limits of the session; nil for the ones that go with the width.
    init(
        scene: ScrollScene, start: Int = 0, cut: CGImage? = nil, seeding: Bool = true,
        entries: (FakeClock) -> [ScriptedSampler.Entry] = { _ in [] },
        settings: ScrollStitchSettings? = nil
    ) {
        self.scene = scene
        let first = scene.frame(at: start)
        region = CGRect(
            x: 100, y: 200, width: CGFloat(first.width) / Self.scale,
            height: CGFloat(first.height) / Self.scale)
        let area = ScrollSamplingArea(region: region, in: screen, scale: Self.scale)!
        let seed = seeding ? [ScriptedSampler.Entry(result: .success(first))] : []
        sampler = ScriptedSampler(
            entries: seed + entries(clock), rest: first, clock: clock, surface: surface)
        session = ScrollSession(
            area: area, region: region, screen: screen,
            first: Shot(image: cut ?? first, scale: Self.scale), sampler: sampler.sampler,
            surface: surface, escape: escape.key, triggers: triggers.triggers,
            timing: ScrollTiming(
                interval: .milliseconds(1),
                sleep: { [sleeps] duration in
                    sleeps.withLock { $0.append(duration) }
                    try? await Task.sleep(for: duration)
                },
                now: { [clock] in clock.value }),
            settings: settings)
    }

    /// The scene's frames at `offsets`, as the entries of a sampler. `press` is what the user
    /// presses while the picture at the position `pressIndex` of them is taken.
    static func pictures(
        of scene: ScrollScene, at offsets: [Int], times: [Duration?]? = nil,
        press button: ScrollBarGeometry.Button? = nil, atIndex pressIndex: Int? = nil
    ) -> [ScriptedSampler.Entry] {
        offsets.enumerated().map { index, offset in
            ScriptedSampler.Entry(
                result: .success(scene.frame(at: offset, number: index + 1)),
                time: times?[index],
                presses: index == pressIndex ? button.map { [$0] } ?? [] : [])
        }
    }

    func start() {
        session.start { [self] in outcomes.append($0) }
    }

    /// Waits for the session to end, and says how.
    func outcome() async throws -> ScrollOutcome {
        await waitUntil { !outcomes.isEmpty }
        return try #require(outcomes.first)
    }
}

// MARK: - Tests

@MainActor
@Suite("ScrollSession", MainActorWorkload())
struct ScrollSessionTests {
    /// A page of 1,200 rows seen through a window of 120, like the one of the stitcher's tests.
    private let scene = ScrollScene(page: ScrollDocument(width: 112, height: 1_200), height: 120)

    // MARK: Starting

    @Test("the frame and the bar are shown at once, round the area, with the first picture")
    func starts() async throws {
        let harness = Harness(scene: scene)
        harness.start()

        let presented = try #require(harness.surface.presented)
        #expect(presented.region == harness.region)
        #expect(presented.screen == harness.screen)
        #expect(presented.display == ScrollDisplay(phase: .ready, height: 120))
        #expect(harness.escape.started == 1)
        #expect(harness.triggers.started == 1)

        harness.escape.press()
        _ = try await harness.outcome()
    }

    @Test("starting a session that has started does nothing")
    func startsOnce() async throws {
        let harness = Harness(scene: scene)
        harness.start()
        harness.start()

        #expect(harness.escape.started == 1)
        #expect(harness.triggers.started == 1)

        harness.escape.press()
        _ = try await harness.outcome()
        #expect(harness.outcomes.count == 1)
    }

    // MARK: The first picture

    @Test("the capture goes on from the first picture the sampler takes, not from the cut")
    func startsFromThePictureOfTheSampler() async throws {
        // A cut that does not look like what the sampler sees: another part of the page, like a
        // cut that is a little off where the sampler is exact, or the other way round.
        let harness = Harness(
            scene: scene, cut: scene.frame(at: 700),
            entries: { _ in
                Harness.pictures(of: scene, at: [25, 50, 75], press: .done, atIndex: 2)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(!capture.isIncomplete)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 75))
        // The cut was not held against the pictures: the bar never said that it lost track.
        let phases = harness.surface.updates.map(\.phase)
        #expect(!phases.contains(.lostTrack(.tooFast)))
        #expect(!phases.contains(.lostTrack(.unclear)))
    }

    @Test("Done at once gives what the sampler sees, not the cut")
    func doneAtOnceGivesThePictureOfTheSampler() async throws {
        let harness = Harness(scene: scene, cut: scene.frame(at: 700))
        harness.start()
        harness.surface.press(.done)

        let capture = try #require(try await harness.outcome().capture)

        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 0))
    }

    @Test("when no picture can be taken at all, Done gives the cut")
    func doneWithoutAPicture() async throws {
        let harness = Harness(
            scene: scene, seeding: false,
            entries: { _ in [.init(result: .failure(SomeError()))] })
        harness.start()
        harness.surface.press(.done)

        let capture = try #require(try await harness.outcome().capture)

        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 0))
    }

    @Test("a first picture that cannot be taken leaves the cut in its place until one can")
    func firstPictureFailsOnce() async throws {
        let harness = Harness(
            scene: scene, cut: scene.frame(at: 700), seeding: false,
            entries: { _ in
                var entries = [ScriptedSampler.Entry(result: .failure(SomeError()))]
                entries += Harness.pictures(
                    of: scene, at: [0, 25, 50, 75], press: .done, atIndex: 2)
                return entries
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 75))
    }

    // MARK: Done

    @Test("Done puts the pictures together, with the one that is taken after it")
    func finishes() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: Array(stride(from: 25, through: 325, by: 25)), press: .done,
                    atIndex: 11)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        // The first picture, which the capture starts from, twelve pictures after it, the one
        // that was in flight when the user pressed Done among them, and one more after that, at
        // 325.
        #expect(harness.sampler.calls == 14)
        #expect(!capture.isIncomplete)
        #expect(!capture.reachedLimit)
        #expect(capture.shot.scale == Harness.scale)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 325))
    }

    @Test("while the picture is put together the bar says so, and keeps the height")
    func finishingIsShown() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(of: scene, at: [25, 50, 75], press: .done, atIndex: 2)
            })
        harness.start()
        _ = try await harness.outcome()

        let updates = harness.surface.updates
        #expect(updates.contains(ScrollDisplay(phase: .capturing, height: 145)))
        #expect(updates.last == ScrollDisplay(phase: .finishing, height: 170))
    }

    @Test("Done at once gives the first picture, and takes one picture of its own")
    func doneAtOnce() async throws {
        let harness = Harness(scene: scene)
        harness.start()
        harness.surface.press(.done)

        let capture = try #require(try await harness.outcome().capture)

        #expect(harness.sampler.calls == 1)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 0))
    }

    @Test("running a session gives how it ended, and a session that has started cannot be run")
    func running() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                var pictures = Harness.pictures(of: scene, at: [25])
                pictures[0].presses = [.cancel]
                return pictures
            })

        #expect(await harness.session.run().isCancelled)
        #expect(await harness.session.run().isCancelled)
        #expect(harness.surface.dismissCount == 1)
    }

    @Test("a second press of Done changes nothing")
    func doneTwice() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                var pictures = Harness.pictures(of: scene, at: [25, 50])
                pictures[1].presses = [.done, .done, .done]
                return pictures
            })
        harness.start()

        _ = try await harness.outcome()

        #expect(harness.outcomes.count == 1)
        #expect(harness.sampler.calls == 4)
    }

    @Test("the last picture not fitting makes the long picture incomplete, and it is not used")
    func incomplete() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(of: scene, at: [25, 50, 700], press: .done, atIndex: 1)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(capture.isIncomplete)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 50))
    }

    @Test("going up, the last picture not fitting makes the long picture incomplete as well")
    func incompleteScrollingUp() async throws {
        let harness = Harness(
            scene: scene, start: 500,
            entries: { _ in
                Harness.pictures(of: scene, at: [460, 420, 900], press: .done, atIndex: 1)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(capture.isIncomplete)
        #expect(
            ScrollPicture.bytes(of: capture.shot.image)
                == scene.expectedPicture(from: 420, through: 500))
    }

    @Test("a picture that cannot be taken after Done does not spoil what there is")
    func lastPictureFails() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                var pictures = Harness.pictures(
                    of: scene, at: [25, 50, 75], press: .done, atIndex: 1)
                pictures[2].result = .failure(SomeError())
                return pictures
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 50))
    }

    // MARK: Giving up

    @Test("Cancel keeps nothing, and the frame and the bar are gone")
    func cancel() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in Harness.pictures(of: scene, at: [25, 50]) })
        harness.start()
        await waitUntil { harness.surface.updates.count >= 2 }

        harness.surface.press(.cancel)

        #expect(try await harness.outcome().isCancelled)
        #expect(harness.surface.dismissCount == 1)
        #expect(harness.escape.stopped == 1)
        #expect(harness.triggers.stopped == 1)
    }

    @Test("Esc is Cancel")
    func escape() async throws {
        let harness = Harness(scene: scene)
        harness.start()

        harness.escape.press()

        #expect(try await harness.outcome().isCancelled)
        #expect(harness.surface.dismissCount == 1)
    }

    @Test("Cancel also works once Done was pressed, and then nothing is finished")
    func cancelWhileFinishing() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                var pictures = Harness.pictures(of: scene, at: [25])
                pictures[0].presses = [.done, .cancel]
                return pictures
            })
        harness.start()

        #expect(try await harness.outcome().isCancelled)
        // Whatever the session was still doing finds that it has ended.
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.outcomes.count == 1)
        #expect(harness.surface.dismissCount == 1)
    }

    @Test("Reselect keeps nothing and says that the user wants to choose again")
    func reselect() async throws {
        let harness = Harness(scene: scene)
        harness.start()

        harness.surface.press(.reselect)

        #expect(try await harness.outcome().isReselect)
        #expect(harness.surface.dismissCount == 1)
    }

    @Test("Reselect is ignored once Done was pressed")
    func reselectWhileFinishing() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                var pictures = Harness.pictures(of: scene, at: [25])
                pictures[0].presses = [.done, .reselect]
                return pictures
            })
        harness.start()

        #expect(try await harness.outcome().capture != nil)
    }

    @Test("nothing is done after the end: no more pictures are shown, no second outcome")
    func afterTheEnd() async throws {
        let harness = Harness(scene: scene)
        harness.start()
        harness.escape.press()
        _ = try await harness.outcome()
        let shown = harness.surface.updates.count

        harness.surface.press(.done)
        harness.surface.press(.cancel)
        harness.escape.press()
        harness.triggers.fire()
        try await Task.sleep(for: .milliseconds(50))

        #expect(harness.outcomes.count == 1)
        #expect(harness.surface.updates.count == shown)
        #expect(harness.surface.dismissCount == 1)
        #expect(harness.escape.stopped == 1)
        #expect(harness.triggers.stopped == 1)
    }

    @Test("without the Esc key the capture goes on, and the buttons work")
    func escapeRefused() async throws {
        let harness = Harness(scene: scene)
        harness.escape.accepts = false
        harness.start()

        harness.surface.press(.cancel)

        #expect(try await harness.outcome().isCancelled)
    }

    // MARK: Things that go wrong

    @Test("a change of the displays ends the capture with a failure that says so")
    func displaysChange() async throws {
        let harness = Harness(scene: scene)
        harness.start()

        harness.triggers.fire()

        let failure = try #require(try await harness.outcome().failure)
        #expect(failure as? ScrollFailure == .displayChanged)
        #expect(harness.surface.dismissCount == 1)
    }

    @Test("the system may tell of the change more than once: the capture ends once")
    func displaysChangeAgain() async throws {
        let harness = Harness(scene: scene)
        harness.start()

        harness.triggers.fire()
        harness.triggers.fire()
        let failure = try #require(try await harness.outcome().failure)
        // Where a second outcome would have come from.
        try await Task.sleep(for: .milliseconds(50))

        #expect(failure as? ScrollFailure == .displayChanged)
        #expect(harness.outcomes.count == 1)
        #expect(harness.surface.dismissCount == 1)
        #expect(harness.escape.stopped == 1)
        #expect(harness.triggers.stopped == 1)
    }

    @Test("a display that is gone ends the capture at once, with the error of the system")
    func displayGone() async throws {
        let harness = Harness(
            scene: scene, seeding: false,
            entries: { _ in
                [.init(result: .failure(CaptureEngine.Failure.displayNotFound))]
            })
        harness.start()

        let failure = try #require(try await harness.outcome().failure)
        #expect(failure as? CaptureEngine.Failure == .displayNotFound)
        #expect(harness.sampler.calls == 1)
    }

    @Test("a display that has other pixels than the area was chosen on ends the capture at once")
    func displayChangedItsPixels() async throws {
        let harness = Harness(
            scene: scene, seeding: false,
            entries: { _ in
                [.init(result: .failure(CaptureEngine.Failure.areaNotInPicture))]
            })
        harness.start()

        let failure = try #require(try await harness.outcome().failure)
        #expect(failure as? ScrollFailure == .displayChanged)
        #expect(harness.sampler.calls == 1)
    }

    @Test("pictures that cannot be taken, again and again, end the capture")
    func keepsFailing() async throws {
        let harness = Harness(
            scene: scene, seeding: false,
            entries: { _ in
                Array(
                    repeating: .init(result: .failure(SomeError())),
                    count: ScrollSession.failureLimit + 5)
            })
        harness.start()

        let failure = try #require(try await harness.outcome().failure)
        #expect(failure as? ScrollFailure == .captureKeepsFailing)
        #expect(harness.sampler.calls == ScrollSession.failureLimit)
        // Twenty pictures at 50 ms are about a second (F-101).
        #expect(ScrollSession.failureLimit == 20)
    }

    @Test("a picture that is taken in between starts the count of failures again")
    func failuresStartOver() async throws {
        let failures = ScrollSession.failureLimit - 1
        let harness = Harness(
            scene: scene,
            entries: { _ in
                let failing = ScriptedSampler.Entry(result: .failure(SomeError()))
                var entries = Array(repeating: failing, count: failures)
                entries += Harness.pictures(of: scene, at: [25])
                entries += Array(repeating: failing, count: failures)
                entries += Harness.pictures(of: scene, at: [50])
                entries[entries.count - 1].presses = [.done]
                return entries
            })
        harness.start()

        #expect(try await harness.outcome().capture != nil)
    }

    @Test("a picture that cannot be worked with ends the capture before anything is shown")
    func unusableFirstPicture() async throws {
        let harness = Harness(scene: scene, settings: ScrollStitchSettings(maximumHeight: 0))
        harness.start()

        let failure = try #require(try await harness.outcome().failure)
        #expect(failure as? ScrollFailure == .areaUnusable)
        #expect(harness.surface.presented == nil)
        #expect(harness.sampler.calls == 0)
    }

    // MARK: What the bar says

    @Test("pictures that did not fit are told after three, and the bar goes back when one fits")
    func lostTrack() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [25, 700, 700, 700, 50, 75, 100, 125], press: .done, atIndex: 6)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        let phases = harness.surface.updates.map(\.phase)
        let lost = try #require(phases.firstIndex(of: .lostTrack(.tooFast)))
        let back = try #require(phases.dropFirst(lost).firstIndex(of: .capturing))
        #expect(back > lost)
        // The pictures that did not fit are not in the picture, and the later ones are.
        #expect(!capture.isIncomplete)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 125))
    }

    @Test("pictures that change nothing on the bar draw nothing: only a change is shown")
    func drawsOnlyChanges() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(of: scene, at: [25, 25, 25, 25], press: .done, atIndex: 3)
            })
        harness.start()
        _ = try await harness.outcome()

        // The first picture moved the page. The others did not move it, so the bar stayed as it
        // was, until Done changed it.
        #expect(
            harness.surface.updates == [
                ScrollDisplay(phase: .capturing, height: 145),
                ScrollDisplay(phase: .finishing, height: 145),
            ])
    }

    @Test(
        "a page that stands still after it moved is asked about, and the bar goes back when it moves"
    )
    func paused() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [25, 25, 25, 50, 75],
                    times: [
                        .milliseconds(1_000), .milliseconds(2_900), .milliseconds(3_000),
                        .milliseconds(3_100), .milliseconds(3_200),
                    ],
                    press: .done, atIndex: 4)
            })
        harness.start()
        _ = try await harness.outcome()

        let updates = harness.surface.updates
        let pausedAt = try #require(updates.firstIndex { $0.phase == .paused })
        #expect(updates[pausedAt] == ScrollDisplay(phase: .paused, height: 145))
        #expect(updates[pausedAt + 1] == ScrollDisplay(phase: .capturing, height: 170))
        // Not before two seconds have passed since the page moved.
        #expect(updates[..<pausedAt].allSatisfy { $0.phase != .paused })
    }

    // MARK: Going back

    @Test("going back up takes rows out of the picture, on the bar and in what is delivered")
    func scrollingBack() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [40, 80, 120, 160, 100, 100], press: .done, atIndex: 5)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        let heights = harness.surface.updates.map(\.height)
        #expect(heights.contains(280))
        #expect(heights.contains(220))
        #expect(capture.shot.image.height == 220)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 100))
    }

    @Test("scrolling up from the first picture makes the picture grow upwards, and delivers it so")
    func scrollingUp() async throws {
        let harness = Harness(
            scene: scene, start: 500,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [460, 420, 380, 340, 340], press: .done, atIndex: 4)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(harness.surface.presented?.display == ScrollDisplay(phase: .ready, height: 120))
        let updates = harness.surface.updates
        #expect(updates.contains(ScrollDisplay(phase: .capturing, height: 160)))
        #expect(updates.contains(ScrollDisplay(phase: .capturing, height: 280)))
        #expect(capture.shot.image.height == 280)
        #expect(
            ScrollPicture.bytes(of: capture.shot.image)
                == scene.expectedPicture(from: 340, through: 500))
    }

    @Test("going back down after going up takes rows out of the picture above the first one")
    func scrollingBackDown() async throws {
        let harness = Harness(
            scene: scene, start: 500,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [460, 420, 380, 420, 420], press: .done, atIndex: 4)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        let heights = harness.surface.updates.map(\.height)
        #expect(heights.contains(240))
        #expect(heights.contains(200))
        #expect(capture.shot.image.height == 200)
        #expect(
            ScrollPicture.bytes(of: capture.shot.image)
                == scene.expectedPicture(from: 420, through: 500))
    }

    @Test("a window that goes up and then down past the first picture ends below it")
    func acrossTheStart() async throws {
        let harness = Harness(
            scene: scene, start: 500,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [460, 420, 460, 500, 540, 540], press: .done, atIndex: 5)
            })
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        #expect(capture.shot.image.height == 160)
        #expect(
            ScrollPicture.bytes(of: capture.shot.image)
                == scene.expectedPicture(from: 500, through: 540))
    }

    @Test("going back from the limit takes the bar back from it, and down again puts it there")
    func scrollingBackFromTheLimit() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: [40, 80, 120, 70, 70, 110, 150, 150], press: .done, atIndex: 7)
            },
            settings: ScrollStitchSettings(maximumHeight: 200))
        harness.start()

        let capture = try #require(try await harness.outcome().capture)

        let phases = harness.surface.updates.map(\.phase)
        let atLimit = try #require(phases.firstIndex(of: .atLimit))
        let back = try #require(phases[atLimit...].firstIndex { $0 != .atLimit })
        #expect(phases[back] == .nearLimit || phases[back] == .capturing)
        #expect(phases[back...].contains(.atLimit))
        #expect(capture.reachedLimit)
        #expect(capture.shot.image.height == 200)
    }

    // MARK: The limit

    @Test("a capture that reaches the limit says so, goes on, and ends only when the user is done")
    func limit() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in Harness.pictures(of: scene, at: [40, 80, 120, 160, 200]) },
            settings: ScrollStitchSettings(maximumHeight: 200))
        harness.start()
        await waitUntil { harness.surface.updates.contains { $0.phase == .atLimit } }
        let calls = harness.sampler.calls

        // It does not end by itself: it goes on taking pictures, which add nothing.
        await waitUntil { harness.sampler.calls >= calls + 3 }
        #expect(harness.outcomes.isEmpty)
        harness.surface.press(.done)

        let capture = try #require(try await harness.outcome().capture)
        #expect(capture.reachedLimit)
        #expect(capture.shot.image.height == 200)
        #expect(ScrollPicture.bytes(of: capture.shot.image) == scene.expectedPicture(through: 80))
        #expect(harness.surface.updates.contains(ScrollDisplay(phase: .atLimit, height: 200)))
    }

    @Test("the picture that takes the capture to the limit says so at once, not after the next")
    func limitIsReachedAtOnce() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in Harness.pictures(of: scene, at: [40, 80]) },
            settings: ScrollStitchSettings(maximumHeight: 200))
        harness.start()

        await waitUntil { harness.surface.updates.contains { $0.height == 200 } }
        // At the height of the limit the bar says it is the limit, never that it is near.
        let first = try #require(harness.surface.updates.first { $0.height == 200 })
        #expect(first.phase == .atLimit)

        harness.surface.press(.done)
        _ = try await harness.outcome()
    }

    @Test("a first picture near the limit of this capture is told so, however far the usual limit")
    func firstPictureNearTheLimit() async throws {
        let harness = Harness(scene: scene, settings: ScrollStitchSettings(maximumHeight: 130))
        harness.start()

        #expect(
            harness.surface.presented?.display == ScrollDisplay(phase: .nearLimit, height: 120))

        harness.surface.press(.done)
        _ = try await harness.outcome()
    }

    @Test("a first picture as tall as the limit is at the limit from the start")
    func firstPictureAtTheLimit() async throws {
        let harness = Harness(scene: scene, settings: ScrollStitchSettings(maximumHeight: 120))
        harness.start()

        #expect(harness.surface.presented?.display == ScrollDisplay(phase: .atLimit, height: 120))

        harness.surface.press(.done)
        let capture = try #require(try await harness.outcome().capture)
        #expect(capture.reachedLimit)
        #expect(capture.shot.image.height == 120)
    }

    // MARK: How the pictures are taken

    @Test("pictures are taken one at a time, however fast they come")
    func oneAtATime() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: Array(stride(from: 10, through: 200, by: 10)), press: .done,
                    atIndex: 19)
            })
        harness.start()
        _ = try await harness.outcome()

        #expect(harness.sampler.calls == 22)
        #expect(harness.sampler.peakInFlight == 1)
    }

    @Test("the pictures are a pause apart, and Done cuts the pause that would come after it short")
    func pause() async throws {
        let harness = Harness(
            scene: scene,
            entries: { _ in
                Harness.pictures(
                    of: scene, at: Array(stride(from: 10, through: 200, by: 10)), press: .done,
                    atIndex: 19)
            })
        harness.start()
        _ = try await harness.outcome()

        // Twenty-one pictures before Done, the first one among them, and a pause after each of
        // them but the last.
        let interval = Duration.milliseconds(1)
        #expect(harness.sleeps.withLock { $0 } == Array(repeating: interval, count: 20))
    }

    @Test("the limits are the ones that go with the width of the area, unless others are asked for")
    func limitsFollowTheWidth() {
        let narrow = Harness(scene: scene)
        #expect(narrow.session.settings.maximumHeight == 30_000)

        // 2,800 pixels wide: 80 million pixels are 28,571 rows, fewer than the 30,000.
        let wideScene = ScrollScene(page: ScrollDocument(width: 2_800, height: 400), height: 40)
        let wide = Harness(scene: wideScene)
        #expect(wide.session.settings.maximumHeight == 28_571)

        let asked = Harness(scene: scene, settings: ScrollStitchSettings(maximumHeight: 500))
        #expect(asked.session.settings.maximumHeight == 500)
    }

    #if DEBUG
        @Test("when the environment asks for it, every picture is saved, the first one first")
        func recording() async throws {
            let temporary = try TemporaryFolder()
            defer { temporary.remove() }
            let harness = Harness(
                scene: scene,
                entries: { _ in
                    Harness.pictures(of: scene, at: [25, 50, 75], press: .done, atIndex: 1)
                })
            let recorder = try #require(
                ScrollFrameRecorder(
                    environment: [ScrollFrameRecorder.variable: temporary.url.path]))
            harness.session.recorder = recorder
            harness.start()
            _ = try await harness.outcome()
            recorder.flush()

            // The cut of the frozen picture, then every picture that was taken.
            let names = try FileManager.default.contentsOfDirectory(atPath: recorder.folder.path)
            #expect(names.count == 1 + harness.sampler.calls)
        }
    #endif
}
