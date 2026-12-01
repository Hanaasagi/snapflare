import Combine
import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

// MARK: Stand-ins for the detector and the clock (the overlay's tests use them too)

/// What takes the place of the clock of the controller: a sleep ends when the test says so, or
/// when the task that sleeps is cancelled, as the real one does.
final class ManualSleeper: @unchecked Sendable {
    private struct Sleeper {
        let id: Int
        let duration: Duration
        let continuation: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var sleepers: [Sleeper] = []
    private var cancelledEarly: Set<Int> = []
    private var nextID = 0

    /// The length of every sleep that is on now, the oldest first.
    var sleeping: [Duration] { lock.withLock { sleepers.map(\.duration) } }

    func sleep(_ duration: Duration) async {
        let id = lock.withLock { () -> Int in
            defer { nextID += 1 }
            return nextID
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let endsAtOnce = lock.withLock { () -> Bool in
                    if cancelledEarly.remove(id) != nil { return true }
                    sleepers.append(
                        Sleeper(id: id, duration: duration, continuation: continuation))
                    return false
                }
                if endsAtOnce { continuation.resume() }
            }
        } onCancel: {
            let sleeper = lock.withLock { () -> Sleeper? in
                guard let index = sleepers.firstIndex(where: { $0.id == id }) else {
                    cancelledEarly.insert(id)
                    return nil
                }
                return sleepers.remove(at: index)
            }
            sleeper?.continuation.resume()
        }
    }

    /// Ends every sleep: the ones a test has looked at, and whatever is left when it is over.
    func finishAll() {
        let ended = lock.withLock { () -> [Sleeper] in
            defer { sleepers.removeAll() }
            return sleepers
        }
        for sleeper in ended { sleeper.continuation.resume() }
    }

    /// Lets the other tasks run until `count` sleeps are on. The task that starts a sleep is on
    /// another thread, which a busy machine is slow to give a turn: this waits by the clock, not
    /// by the number of turns it gave away.
    func untilSleeping(_ count: Int) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while sleeping.count < count, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }
}

/// A detection that the test finishes: it waits until the test says how it ends. It does not
/// notice that it was cancelled, as the real one does not within the piece of the picture that
/// it is reading.
final class DetectionGate: @unchecked Sendable {
    struct Broken: Error {}

    private let lock = NSLock()
    private var waiting: [CheckedContinuation<[SensitiveRegion], any Error>] = []
    private var asked = 0

    /// How many times it was asked to detect.
    var calls: Int { lock.withLock { asked } }

    func detect() async throws -> [SensitiveRegion] {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock {
                asked += 1
                waiting.append(continuation)
            }
        }
    }

    private func oldest() -> CheckedContinuation<[SensitiveRegion], any Error>? {
        lock.withLock { waiting.isEmpty ? nil : waiting.removeFirst() }
    }

    /// Ends the oldest detection that waits, with these regions.
    func succeed(_ regions: [SensitiveRegion]) { oldest()?.resume(returning: regions) }

    /// Ends the oldest detection that waits, with a failure.
    func fail() { oldest()?.resume(throwing: Broken()) }

    /// Ends every detection that waits, so that nothing is left when a test is over.
    func releaseAll() {
        while let continuation = oldest() { continuation.resume(returning: []) }
    }

    /// Lets the other tasks run until it was asked `count` times, by the clock: see
    /// `ManualSleeper.untilSleeping`.
    func untilCalled(_ count: Int) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while calls < count, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }
}

/// The Copy and the Save that the controller let go, and what the picture had when it did.
@MainActor
private final class ExportLog {
    var exports: [AutoMosaic.Export] = []
    var regionCounts: [Int] = []
}

/// The notes that the picture is told of, as the overlay is: every one that is published, and
/// when it goes. A note that says what the one before said is told of again.
@MainActor
private final class NoteLog {
    var shown: [AutoMosaic.Toast?] = []
    var subscription: AnyCancellable?
}

/// The automatic mosaic of one editor window (F-103, M6.2): the button, the veil, the note at the
/// bottom and the Copy or Save that waits are all worked out in the controller, so that a test
/// drives the detection and the clock by hand. The real detector has tests of its own (M6.1) and
/// what the real clock does is for L4; here the detector and the clock are stand-ins.
@MainActor
@Suite("AutoMosaic")
struct AutoMosaicTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// What detection finds in these tests: two lines of text, one above the other.
    private var found: [SensitiveRegion] {
        [
            SensitiveRegion(rect: rect(20, 20, 120, 16), categories: [.phoneNumber]),
            SensitiveRegion(rect: rect(20, 60, 100, 16), categories: [.email]),
        ]
    }

    @MainActor
    private struct Rig {
        let auto: AutoMosaic
        let state: EditorState
        let gate: DetectionGate
        let sleeper: ManualSleeper
        let log: ExportLog

        /// Ends whatever is still waiting, so that no test leaves a task behind.
        func release() {
            auto.cancel()
            gate.releaseAll()
            sleeper.finishAll()
        }
    }

    /// A controller on a 400 × 300 image, with the stand-ins in place of the detector and the
    /// clock, and a log of the exports it lets go.
    private func makeRig(tool: EditorTool = .select) -> Rig {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        state.selectTool(tool)
        let gate = DetectionGate()
        let sleeper = ManualSleeper()
        let log = ExportLog()
        let auto = AutoMosaic(
            state: state, detect: { try await gate.detect() }, sleep: { await sleeper.sleep($0) })
        auto.perform = { [state] export in
            log.exports.append(export)
            log.regionCounts.append(state.autoRegionCount)
        }
        return Rig(auto: auto, state: state, gate: gate, sleeper: sleeper, log: log)
    }

    /// Taps the button, waits until the detector was asked, and gives the task that waits for it.
    private func startDetecting(_ rig: Rig, call: Int = 1) async throws -> Task<Void, Never> {
        rig.auto.buttonTapped()
        await rig.gate.untilCalled(call)
        return try #require(rig.auto.detection)
    }

    /// Starts to log the notes that come from now on.
    private func watchNotes(of auto: AutoMosaic) -> NoteLog {
        let log = NoteLog()
        log.subscription = auto.$toast.dropFirst().sink { [log] in log.shown.append($0) }
        return log
    }

    /// Lets the veil's time pass, so that the veil is on.
    private func showTheVeil(_ rig: Rig) async throws {
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.veilTimer)
        rig.sleeper.finishAll()
        await timer.value
        #expect(rig.auto.isVeilShown)
    }

    private func drag(_ state: EditorState, from: CGPoint, to: CGPoint) {
        state.pointerDown(at: from)
        state.pointerDragged(
            to: point((from.x + to.x) / 2, (from.y + to.y) / 2), constrained: false)
        state.pointerDragged(to: to, constrained: false)
        state.pointerUp(at: to, constrained: false)
    }

    // MARK: What the button is

    @Test("the button is worked out: detecting first, then regions nobody touched, then idle")
    func buttonStateIsWorkedOut() {
        #expect(AutoMosaic.ButtonState(isDetecting: false, regions: 0) == .idle)
        #expect(AutoMosaic.ButtonState(isDetecting: false, regions: 1) == .hasRegions(1))
        #expect(AutoMosaic.ButtonState(isDetecting: false, regions: 120) == .hasRegions(120))
        #expect(AutoMosaic.ButtonState(isDetecting: true, regions: 0) == .detecting)
        #expect(AutoMosaic.ButtonState(isDetecting: true, regions: 3) == .detecting)
    }

    @Test("the button can be used in every state but detecting: the Stop is on the picture")
    func buttonIsEnabledUnlessDetecting() {
        #expect(AutoMosaic.ButtonState.idle.isEnabled)
        #expect(AutoMosaic.ButtonState.hasRegions(1).isEnabled)
        #expect(AutoMosaic.ButtonState.hasRegions(2_000).isEnabled)
        #expect(!AutoMosaic.ButtonState.detecting.isEnabled)
    }

    @Test("the button follows the regions in the state, undo and redo included")
    func buttonFollowsTheState() {
        let rig = makeRig()
        defer { rig.release() }
        #expect(rig.auto.buttonState == .idle)

        rig.state.addAutoRegions(found.map(\.rect))
        #expect(rig.auto.buttonState == .hasRegions(2))
        rig.state.undo()
        #expect(rig.auto.buttonState == .idle)
        rig.state.redo()
        #expect(rig.auto.buttonState == .hasRegions(2))

        // One that the user moved is the user's now, and does not count.
        rig.state.pointerDown(at: point(60, 28))
        rig.state.pointerDragged(to: point(80, 120), constrained: false)
        rig.state.pointerUp(at: point(80, 120), constrained: false)
        #expect(rig.auto.buttonState == .hasRegions(1))
    }

    // MARK: Starting, and the veil

    @Test("a tap in the idle state starts detecting: the button changes at once, the veil does not")
    func tapStarts() async throws {
        let rig = makeRig()
        defer { rig.release() }
        _ = try await startDetecting(rig)

        #expect(rig.auto.isDetecting)
        #expect(rig.auto.buttonState == .detecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.gate.calls == 1)
        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.toast == nil)
    }

    @Test("starting does the same as a tap, and does nothing while it is already detecting")
    func startWhileDetecting() async throws {
        let rig = makeRig()
        defer { rig.release() }
        rig.auto.start()
        await rig.gate.untilCalled(1)
        #expect(rig.auto.isDetecting)

        rig.auto.start()
        for _ in 0..<5 { await Task.yield() }
        #expect(rig.gate.calls == 1)
    }

    @Test("the veil comes 0.2 seconds after the start, and not before")
    func veilComesLate() async throws {
        let rig = makeRig()
        defer { rig.release() }
        _ = try await startDetecting(rig)
        await rig.sleeper.untilSleeping(1)
        #expect(rig.sleeper.sleeping == [.milliseconds(200)])
        #expect(!rig.auto.isVeilShown)

        let timer = try #require(rig.auto.veilTimer)
        rig.sleeper.finishAll()
        await timer.value
        #expect(rig.auto.isVeilShown)
        #expect(rig.auto.isDetecting)
    }

    @Test("a detection that is over before the veil's time never shows the veil")
    func quickDetection() async throws {
        let rig = makeRig()
        defer { rig.release() }
        var seen: [Bool] = []
        let watching = rig.auto.$isVeilShown.sink { seen.append($0) }
        defer { watching.cancel() }
        let detection = try await startDetecting(rig)
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.veilTimer)

        rig.gate.succeed(found)
        await detection.value
        // Before the sleeps end: the one of the note is among them, and the note goes with it.
        #expect(rig.auto.toast == .applied(2))
        rig.sleeper.finishAll()
        await timer.value

        #expect(seen == [false])
    }

    @Test("the veil goes at the moment the regions are on")
    func veilGoesWithTheRegions() async throws {
        let rig = makeRig()
        defer { rig.release() }
        var regionsWhenItWent: [Int] = []
        let watching = rig.auto.$isVeilShown.dropFirst().sink { shown in
            if !shown { regionsWhenItWent.append(rig.state.autoRegionCount) }
        }
        defer { watching.cancel() }
        let detection = try await startDetecting(rig)
        try await showTheVeil(rig)

        rig.gate.succeed(found)
        await detection.value

        #expect(!rig.auto.isVeilShown)
        #expect(regionsWhenItWent == [2])
    }

    @Test("a veil that has not come yet does not come after the end")
    func veilTimerIsLetGo() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.veilTimer)

        rig.gate.succeed([])
        await detection.value
        // The timer was cancelled with the end, and its sleep ended with it.
        try #require(timer.isCancelled)
        await timer.value
        #expect(!rig.auto.isVeilShown)
        #expect(!rig.sleeper.sleeping.contains(.milliseconds(200)))
    }

    // MARK: The result

    @Test("the result puts the regions on and says how many")
    func resultIsPutOn() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value

        #expect(rig.state.annotations.filter(\.isAuto).map(\.box) == found.map(\.rect))
        #expect(!rig.auto.isDetecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.auto.buttonState == .hasRegions(2))
        #expect(rig.auto.toast == .applied(2))
    }

    @Test("a result of nothing says that nothing was found, and the button is idle again")
    func resultIsNothing() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed([])
        await detection.value

        #expect(rig.state.annotations.isEmpty)
        #expect(!rig.auto.isDetecting)
        #expect(rig.auto.buttonState == .idle)
        #expect(rig.auto.toast == .nothingFound)
    }

    @Test("what the user's own mosaics cover already is not put on again, and the note says so")
    func resultIsCovered() async throws {
        let rig = makeRig(tool: .mosaic)
        defer { rig.release() }
        // The brush is 28 points wide: it covers the line at y = 28, and the one at y = 68.
        drag(rig.state, from: point(10, 28), to: point(150, 28))
        drag(rig.state, from: point(10, 68), to: point(130, 68))
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value

        #expect(rig.state.autoRegionCount == 0)
        #expect(!rig.auto.isDetecting)
        #expect(rig.auto.buttonState == .idle)
        #expect(rig.auto.toast == .alreadyCovered)
    }

    @Test("a result that is some of it new puts on only the new, and counts only the new")
    func resultIsPartlyCovered() async throws {
        let rig = makeRig(tool: .mosaic)
        defer { rig.release() }
        drag(rig.state, from: point(10, 28), to: point(150, 28))
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value

        #expect(rig.state.autoRegionCount == 1)
        #expect(rig.auto.toast == .applied(1))
    }

    @Test("a failure says so, leaves the picture as it was, and the button is idle again")
    func resultIsFailure() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        try await showTheVeil(rig)
        rig.gate.fail()
        await detection.value

        #expect(rig.state.annotations.isEmpty)
        #expect(!rig.auto.isDetecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.auto.buttonState == .idle)
        #expect(rig.auto.toast == .failed)
    }

    @Test("the result is one step of the history, which undoes it all")
    func resultIsOneStep() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value

        rig.state.undo()
        #expect(rig.state.annotations.isEmpty)
        #expect(!rig.state.canUndo)
    }

    // MARK: A result that comes in the middle of something

    @Test("in a drag the result waits for the mouse to go up; the button and the veil wait too")
    func resultWaitsForADrag() async throws {
        let rig = makeRig(tool: .rectangle)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        try await showTheVeil(rig)
        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerDragged(to: point(100, 200), constrained: false)

        rig.gate.succeed(found)
        await detection.value
        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.isDetecting)
        #expect(rig.auto.isVeilShown)
        #expect(rig.auto.buttonState == .detecting)
        #expect(rig.auto.toast == nil)

        rig.state.pointerUp(at: point(100, 200), constrained: false)
        #expect(rig.state.autoRegionCount == 2)
        #expect(!rig.auto.isDetecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.auto.toast == .applied(2))
        // The drawing is the user's step, and the regions are another.
        #expect(rig.state.annotations.map(\.kind) == [.region, .region, .rectangle])
    }

    @Test("while a text is typed the result waits for the end of the typing")
    func resultWaitsForTheTyping() async throws {
        let rig = makeRig(tool: .text)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerUp(at: point(50, 150), constrained: false)
        rig.state.textChanged(to: "Hi")
        #expect(rig.state.isEditingText)

        rig.gate.succeed(found)
        await detection.value
        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.isDetecting)

        rig.state.endTextEditing()
        #expect(rig.state.autoRegionCount == 2)
        #expect(!rig.auto.isDetecting)
        #expect(rig.state.annotations.last?.text == "Hi")
    }

    @Test("a stop while the result waits for the drag throws the result away")
    func stopWhileTheResultWaits() async throws {
        let rig = makeRig(tool: .rectangle)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerDragged(to: point(100, 200), constrained: false)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.auto.isDetecting)

        rig.auto.stop()
        #expect(!rig.auto.isDetecting)
        rig.state.pointerUp(at: point(100, 200), constrained: false)

        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.toast == nil)
        #expect(rig.auto.buttonState == .idle)
    }

    // MARK: Stopping

    @Test("a stop ends the detection: the button, the veil and the note are as before")
    func stopStops() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        try await showTheVeil(rig)

        rig.auto.stop()

        #expect(!rig.auto.isDetecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.auto.buttonState == .idle)
        #expect(rig.auto.toast == nil)
        #expect(detection.isCancelled)
    }

    @Test("a tap while it detects does nothing: the button is dimmed, the Stop is the capsule's")
    func tapWhileDetectingDoesNothing() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        try await showTheVeil(rig)

        rig.auto.buttonTapped()

        #expect(rig.auto.isDetecting)
        #expect(rig.auto.isVeilShown)
        #expect(rig.auto.buttonState == .detecting)
        #expect(!detection.isCancelled)
        #expect(rig.gate.calls == 1)
        #expect(rig.state.autoRegionCount == 0)
    }

    @Test("the detector does not stop at once, and what it finds then is thrown away")
    func lateResultIsThrownAway() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.auto.stop()

        rig.gate.succeed(found)
        await detection.value
        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.toast == nil)
        #expect(rig.auto.buttonState == .idle)
    }

    @Test("nor is a failure that comes after the stop told to anyone")
    func lateFailureIsThrownAway() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.auto.stop()

        rig.gate.fail()
        await detection.value
        #expect(rig.auto.toast == nil)
        #expect(rig.auto.buttonState == .idle)
    }

    @Test("a tap after a stop starts again, and the result of the first try does not count")
    func startAgainAfterAStop() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let first = try await startDetecting(rig)
        rig.auto.stop()
        let second = try await startDetecting(rig, call: 2)
        #expect(rig.auto.isDetecting)

        // The first try ends, late, with both lines. It is not what the second one is after.
        rig.gate.succeed(found)
        await first.value
        #expect(rig.auto.isDetecting)
        #expect(rig.state.autoRegionCount == 0)

        rig.gate.succeed([found[0]])
        await second.value
        #expect(rig.state.autoRegionCount == 1)
        #expect(rig.auto.toast == .applied(1))
        #expect(rig.gate.calls == 2)
    }

    @Test("stopping with nothing to stop does nothing")
    func stopWithNothingToStop() {
        let rig = makeRig()
        defer { rig.release() }
        rig.auto.stop()
        rig.auto.cancel()
        #expect(rig.auto.buttonState == .idle)
        #expect(rig.auto.toast == nil)
    }

    // MARK: Putting on again, and clearing

    @Test("a tap on the button that clears takes off the regions nobody touched, in one step")
    func tapClears() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.auto.buttonState == .hasRegions(2))

        rig.auto.buttonTapped()
        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.buttonState == .idle)
        #expect(!rig.auto.isDetecting)

        rig.state.undo()
        #expect(rig.state.autoRegionCount == 2)
    }

    @Test("the next tap puts the same regions on again, with no new detection and no veil")
    func tapAgainUsesTheResult() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        rig.auto.buttonTapped()
        #expect(rig.state.autoRegionCount == 0)

        rig.auto.buttonTapped()

        #expect(rig.state.annotations.filter(\.isAuto).map(\.box) == found.map(\.rect))
        #expect(rig.auto.buttonState == .hasRegions(2))
        #expect(!rig.auto.isDetecting)
        #expect(!rig.auto.isVeilShown)
        #expect(rig.auto.toast == .applied(2))
        #expect(rig.gate.calls == 1)
    }

    @Test("a detection that found nothing is the answer next time too")
    func nothingIsTheAnswerToo() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let notes = watchNotes(of: rig.auto)
        let detection = try await startDetecting(rig)
        rig.gate.succeed([])
        await detection.value
        #expect(rig.auto.toast == .nothingFound)

        rig.auto.buttonTapped()

        #expect(rig.auto.toast == .nothingFound)
        // The same note again is a note the picture is told of again.
        #expect(notes.shown == [.nothingFound, .nothingFound])
        #expect(!rig.auto.isDetecting)
        #expect(rig.gate.calls == 1)
    }

    @Test("a failure is not the answer: the next tap detects again")
    func failureIsNotTheAnswer() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.fail()
        await detection.value

        _ = try await startDetecting(rig, call: 2)

        #expect(rig.auto.isDetecting)
        #expect(rig.gate.calls == 2)
    }

    @Test("what the result found is put on again where the user has covered some of it since")
    func tapAgainAfterTheUserCovered() async throws {
        let rig = makeRig(tool: .mosaic)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        rig.auto.buttonTapped()
        drag(rig.state, from: point(10, 28), to: point(150, 28))

        rig.auto.buttonTapped()

        #expect(rig.state.autoRegionCount == 1)
        #expect(rig.auto.toast == .applied(1))
    }

    @Test("when all of it is covered the tap says so")
    func tapAgainWhenAllIsCovered() async throws {
        let rig = makeRig(tool: .mosaic)
        defer { rig.release() }
        let notes = watchNotes(of: rig.auto)
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.auto.toast == .applied(2))
        rig.auto.buttonTapped()
        drag(rig.state, from: point(10, 28), to: point(150, 28))
        drag(rig.state, from: point(10, 68), to: point(130, 68))

        rig.auto.buttonTapped()

        #expect(rig.state.autoRegionCount == 0)
        #expect(rig.auto.toast == .alreadyCovered)
        #expect(notes.shown == [.applied(2), .alreadyCovered])
    }

    @Test(
        "a tap that puts the regions on again in the middle of a drag waits for the mouse to go up"
    )
    func tapAgainWaitsForADrag() async throws {
        let rig = makeRig(tool: .rectangle)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        rig.auto.buttonTapped()
        #expect(rig.state.autoRegionCount == 0)
        let notes = watchNotes(of: rig.auto)

        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerDragged(to: point(100, 200), constrained: false)
        rig.auto.buttonTapped()
        // A second tap while it waits is the same wish: it does not put them on twice.
        rig.auto.buttonTapped()

        // Nothing is put on in the middle of the drag, and the note does not say that the places
        // are covered: they are not, the tap is only waiting.
        #expect(rig.state.autoRegionCount == 0)
        #expect(notes.shown.isEmpty)

        rig.state.pointerUp(at: point(100, 200), constrained: false)

        #expect(rig.state.annotations.map(\.kind) == [.region, .region, .rectangle])
        #expect(notes.shown == [.applied(2)])
        #expect(rig.gate.calls == 1)
    }

    @Test("a tap that puts the regions on again while a text is typed ends the typing at once")
    func tapAgainEndsTheTyping() async throws {
        let rig = makeRig(tool: .text)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        rig.auto.buttonTapped()
        #expect(rig.state.autoRegionCount == 0)
        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerUp(at: point(50, 150), constrained: false)
        rig.state.textChanged(to: "Hi")
        #expect(rig.state.isEditingText)

        // The user asked for it, as a result that comes in does not: the typing ends and the
        // regions go on, as a tap on the button has always done.
        rig.auto.buttonTapped()

        #expect(!rig.state.isEditingText)
        #expect(rig.state.autoRegionCount == 2)
        #expect(rig.state.annotations.last?.text == "Hi")
        #expect(rig.auto.toast == .applied(2))
    }

    // MARK: Copy and Save wait for it

    @Test("Copy and Save are held while it detects, and are not when it does not")
    func queueWhileDetecting() async throws {
        let rig = makeRig()
        defer { rig.release() }
        #expect(!rig.auto.queueIfDetecting(.copy))
        #expect(rig.auto.queued == nil)

        _ = try await startDetecting(rig)
        #expect(rig.auto.queueIfDetecting(.copy))
        #expect(rig.auto.queued == .copy)
        #expect(rig.log.exports.isEmpty)
    }

    @Test("the one that was asked for last is the one that waits")
    func lastOneWins() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)
        _ = rig.auto.queueIfDetecting(.save)
        _ = rig.auto.queueIfDetecting(.copy)
        _ = rig.auto.queueIfDetecting(.save)
        #expect(rig.auto.queued == .save)

        rig.gate.succeed(found)
        await detection.value
        #expect(rig.log.exports == [.save])
    }

    @Test("when the regions are on the one that waited goes, and the picture has them")
    func queuedGoesAfterTheRegions() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)

        rig.gate.succeed(found)
        await detection.value

        #expect(rig.log.exports == [.copy])
        #expect(rig.log.regionCounts == [2])
        #expect(rig.auto.queued == nil)
        #expect(!rig.auto.isDetecting)
    }

    @Test("when nothing was found it goes too: detection did finish, and the user wants out")
    func queuedGoesWhenNothingWasFound() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.save)

        rig.gate.succeed([])
        await detection.value

        #expect(rig.log.exports == [.save])
        #expect(rig.log.regionCounts == [0])
        #expect(rig.auto.queued == nil)
    }

    @Test("when all of what was found is covered already it goes too")
    func queuedGoesWhenAllIsCovered() async throws {
        let rig = makeRig(tool: .mosaic)
        defer { rig.release() }
        drag(rig.state, from: point(10, 28), to: point(150, 28))
        drag(rig.state, from: point(10, 68), to: point(130, 68))
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)

        rig.gate.succeed(found)
        await detection.value

        #expect(rig.log.exports == [.copy])
    }

    @Test("when detection fails it does not go: the picture is not the one the user waited for")
    func queuedDoesNotGoOnFailure() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)

        rig.gate.fail()
        await detection.value

        #expect(rig.log.exports.isEmpty)
        #expect(rig.auto.queued == nil)
        #expect(rig.auto.toast == .failed)
    }

    @Test("a stop takes back what waited, and the result that comes late does not let it go")
    func stopTakesTheQueueBack() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)

        rig.auto.stop()
        #expect(rig.auto.queued == nil)

        rig.gate.succeed(found)
        await detection.value
        #expect(rig.log.exports.isEmpty)
    }

    @Test("closing the window takes back what waited and drops the result")
    func closingTakesTheQueueBack() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)

        rig.auto.cancel()
        rig.gate.succeed(found)
        await detection.value

        #expect(rig.auto.queued == nil)
        #expect(rig.log.exports.isEmpty)
        #expect(rig.state.autoRegionCount == 0)
        #expect(!rig.auto.isDetecting)
    }

    @Test("what waited goes after the drag, with the regions, and not before")
    func queuedWaitsForTheDrag() async throws {
        let rig = makeRig(tool: .rectangle)
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.state.pointerDown(at: point(50, 150))
        rig.state.pointerDragged(to: point(100, 200), constrained: false)
        _ = rig.auto.queueIfDetecting(.copy)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.log.exports.isEmpty)
        #expect(rig.auto.queued == .copy)

        rig.state.pointerUp(at: point(100, 200), constrained: false)

        #expect(rig.log.exports == [.copy])
        #expect(rig.log.regionCounts == [2])
    }

    @Test("what waited goes once, and what is asked for after the end is not held")
    func queuedGoesOnce() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        _ = rig.auto.queueIfDetecting(.copy)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.log.exports == [.copy])

        #expect(!rig.auto.queueIfDetecting(.save))
        #expect(rig.log.exports == [.copy])
    }

    // MARK: The note at the bottom

    @Test("the note stays 3 seconds, and then goes")
    func noteGoes() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed(found)
        await detection.value
        #expect(rig.auto.toast == .applied(2))

        await rig.sleeper.untilSleeping(1)
        #expect(rig.sleeper.sleeping == [.seconds(3)])
        let timer = try #require(rig.auto.toastTimer)
        rig.sleeper.finishAll()
        await timer.value

        #expect(rig.auto.toast == nil)
    }

    @Test("a new note takes the place of the one that is on, and has its own 3 seconds")
    func noteIsReplaced() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let notes = watchNotes(of: rig.auto)
        let detection = try await startDetecting(rig)
        rig.gate.succeed([])
        await detection.value
        await rig.sleeper.untilSleeping(1)
        let first = try #require(rig.auto.toastTimer)

        // The result is the same, so is the note; it is a new one all the same.
        rig.auto.buttonTapped()
        try #require(first.isCancelled)
        await first.value

        #expect(rig.auto.toast == .nothingFound)
        #expect(notes.shown == [.nothingFound, .nothingFound])
        await rig.sleeper.untilSleeping(1)
        #expect(rig.sleeper.sleeping == [.seconds(3)])
        let second = try #require(rig.auto.toastTimer)
        rig.sleeper.finishAll()
        await second.value
        #expect(rig.auto.toast == nil)
    }

    @Test("closing the window takes the note away, and its timer with it")
    func closingTakesTheNoteAway() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let detection = try await startDetecting(rig)
        rig.gate.succeed([])
        await detection.value
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.toastTimer)

        rig.auto.cancel()
        try #require(timer.isCancelled)
        await timer.value

        #expect(rig.auto.toast == nil)
        #expect(rig.sleeper.sleeping.isEmpty)
    }

    @Test("the times are the ones in the spec")
    func times() {
        #expect(AutoMosaic.veilDelay == .milliseconds(200))
        #expect(AutoMosaic.toastDuration == .seconds(3))
    }
}
