import AppKit
import Testing

@testable import SnapFlare

/// Stands in for the timer of a `CursorKeeper`: nothing ticks until a test says so, and a tick
/// that says no stops it, as it does the real one.
@MainActor
final class FakeRepeater {
    private(set) var started = 0
    private(set) var stopped = 0
    private(set) var intervals: [TimeInterval] = []
    private var tick: (@MainActor () -> Bool)?

    /// Whether a timer is going: started, and not yet stopped.
    var isRunning: Bool { tick != nil }

    var repeater: CursorKeeper.Repeater {
        { [self] interval, tick in
            started += 1
            intervals.append(interval)
            self.tick = tick
            return { [self] in
                stopped += 1
                self.tick = nil
            }
        }
    }

    /// Lets the timer tick `count` times, or as many as it goes on for.
    func fire(_ count: Int = 1) {
        for _ in 0..<count {
            guard let tick else { return }
            if !tick() {
                stopped += 1
                self.tick = nil
            }
        }
    }
}

/// The cursors a keeper set, in place of setting them: a real cursor needs the screen.
@MainActor
final class AppliedCursors {
    private(set) var all: [NSCursor] = []

    var apply: @MainActor (NSCursor) -> Void {
        { [self] cursor in all.append(cursor) }
    }
}

@MainActor
@Suite("CursorKeeper")
struct CursorKeeperTests {
    private func makeKeeper() -> (CursorKeeper, AppliedCursors, FakeRepeater) {
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let keeper = CursorKeeper(apply: applied.apply, repeater: timer.repeater)
        return (keeper, applied, timer)
    }

    @Test("holding sets the cursor at once")
    func holdSetsAtOnce() {
        let (keeper, applied, _) = makeKeeper()

        keeper.hold(.crosshair)

        #expect(applied.all.count == 1)
        #expect(applied.all.first === NSCursor.crosshair)
    }

    @Test("it sets the cursor again with each tick, for the length of the hold")
    func setsAgainWithEachTick() {
        let (keeper, applied, timer) = makeKeeper()

        keeper.hold(.crosshair)
        timer.fire(5)

        #expect(applied.all.count == 1 + 5)
        #expect(applied.all.allSatisfy { $0 === NSCursor.crosshair })
        #expect(timer.isRunning)
    }

    @Test("the timer is given the interval of the keeper")
    func timerInterval() {
        let (keeper, _, timer) = makeKeeper()

        keeper.hold(.crosshair)

        #expect(timer.intervals == [CursorKeeper.interval])
    }

    @Test("when the ticks are used up the timer stops, and nothing is set after")
    func stopsWhenUsedUp() {
        let (keeper, applied, timer) = makeKeeper()

        keeper.hold(.crosshair)
        timer.fire(CursorKeeper.repeats)

        #expect(applied.all.count == 1 + CursorKeeper.repeats)
        #expect(!timer.isRunning)
        #expect(timer.stopped == 1)

        timer.fire(3)

        #expect(applied.all.count == 1 + CursorKeeper.repeats)
    }

    @Test("holding again starts the ticks over, on the same timer")
    func holdingAgainStartsOver() {
        let (keeper, applied, timer) = makeKeeper()

        keeper.hold(.crosshair)
        timer.fire(10)
        keeper.hold(.crosshair)

        // The second hold sets at once.
        #expect(applied.all.count == 1 + 10 + 1)

        timer.fire(CursorKeeper.repeats)

        #expect(applied.all.count == 1 + 10 + 1 + CursorKeeper.repeats)
        #expect(timer.started == 1)
        #expect(!timer.isRunning)
    }

    @Test("holding after the ticks were used up starts a new timer")
    func holdingAfterTheEnd() {
        let (keeper, applied, timer) = makeKeeper()
        keeper.hold(.crosshair)
        timer.fire(CursorKeeper.repeats)

        keeper.hold(.crosshair)

        #expect(timer.started == 2)
        #expect(timer.isRunning)
        #expect(applied.all.count == 1 + CursorKeeper.repeats + 1)
    }

    @Test("what is held last is what is set")
    func lastHoldWins() {
        let (keeper, applied, timer) = makeKeeper()

        keeper.hold(.crosshair)
        keeper.hold(.pointingHand)
        timer.fire()

        #expect(applied.all.count == 3)
        #expect(applied.all.last === NSCursor.pointingHand)
    }

    @Test("releasing stops the timer, and nothing is set after")
    func releaseStops() {
        let (keeper, applied, timer) = makeKeeper()
        keeper.hold(.crosshair)
        timer.fire(3)

        keeper.release()

        #expect(timer.stopped == 1)
        #expect(!timer.isRunning)

        timer.fire(3)

        #expect(applied.all.count == 1 + 3)
    }

    @Test("releasing what is not held does nothing")
    func releaseWithoutHold() {
        let (keeper, applied, timer) = makeKeeper()

        keeper.release()

        #expect(applied.all.isEmpty)
        #expect(timer.stopped == 0)

        keeper.hold(.crosshair)
        timer.fire(CursorKeeper.repeats)
        keeper.release()

        // The timer had stopped by itself: it is not stopped twice.
        #expect(timer.stopped == 1)
    }

    @Test("a keeper that is gone lets its timer stop with the next tick")
    func goneKeeper() {
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        do {
            let keeper = CursorKeeper(apply: applied.apply, repeater: timer.repeater)
            keeper.hold(.crosshair)
        }

        timer.fire()

        #expect(applied.all.count == 1)
        #expect(!timer.isRunning)
        #expect(timer.stopped == 1)
    }

    // The probe of the system saw the cursor taken back up to about 70 ms after a cursor update,
    // and a cursor set 3 ms or more after one stay (ADR-017). The ticks are close enough for the
    // arrow not to show for long, and the hold is more than four times the longest taking back.
    @Test("the ticks come often enough, and last long enough, to outlast what takes the cursor")
    func windowOfTheHold() {
        #expect(CursorKeeper.interval <= 0.03)
        #expect(CursorKeeper.interval * Double(CursorKeeper.repeats) >= 0.3)
    }

    /// Lets the main run loop go on until `condition` holds, or three seconds have passed, which
    /// a test that is waiting for a timer does not need on an idle machine.
    private func wait(until condition: () -> Bool) async throws {
        var waited = 0
        while !condition(), waited < 300 {
            try await Task.sleep(for: .milliseconds(10))
            waited += 1
        }
    }

    @Test("the real timer ticks every interval until its tick says no, and then no more")
    func liveRepeaterEndsWithTheTick() async throws {
        var ticks = 0
        _ = CursorKeeper.live(0.005) {
            ticks += 1
            return ticks < 4
        }

        try await wait(until: { ticks >= 4 })
        // A tick that should not come has time to come.
        try await Task.sleep(for: .milliseconds(100))

        #expect(ticks == 4)
    }

    @Test("what the real timer returns stops it at once")
    func liveRepeaterStops() async throws {
        var ticks = 0
        let stop = CursorKeeper.live(0.005) {
            ticks += 1
            return true
        }

        try await wait(until: { ticks >= 2 })
        stop()
        let atStop = ticks
        try await Task.sleep(for: .milliseconds(100))

        #expect(atStop >= 2)
        #expect(ticks == atStop)
    }
}
