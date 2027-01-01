import Foundation
import Testing

@testable import SnapFlare

/// The scheduler of the app, with the real clock. The times are short and the checks wait for
/// what they expect, so a busy machine makes them slow, not wrong.
@MainActor
@Suite("MainScheduler", MainActorWorkload())
struct MainSchedulerTests {
    private final class Counter {
        var count = 0
    }

    /// Lets the main actor run until `condition` holds, or fails after the limit.
    private func wait(
        sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
    ) async {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            if ContinuousClock.now > deadline {
                Issue.record("timed out", sourceLocation: sourceLocation)
                return
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    @Test("work runs once, after its delay")
    func runsOnce() async {
        let scheduler = MainScheduler()
        let counter = Counter()
        let started = ContinuousClock.now

        _ = scheduler.schedule(after: 0.05) { counter.count += 1 }
        #expect(counter.count == 0)
        await wait { counter.count == 1 }
        #expect(ContinuousClock.now - started >= .milliseconds(45))

        try? await Task.sleep(for: .milliseconds(120))
        #expect(counter.count == 1)
    }

    @Test("work that repeats runs again and again until it is cancelled")
    func repeats() async {
        let scheduler = MainScheduler()
        let counter = Counter()

        let work = scheduler.schedule(after: 0.01, every: 0.01) { counter.count += 1 }
        await wait { counter.count >= 4 }
        work.cancel()
        let stopped = counter.count

        try? await Task.sleep(for: .milliseconds(120))
        #expect(counter.count == stopped)
    }

    @Test("work that is cancelled before its time never runs, and cancelling twice is harmless")
    func cancelBeforeItRuns() async {
        let scheduler = MainScheduler()
        let counter = Counter()

        let work = scheduler.schedule(after: 0.05) { counter.count += 1 }
        work.cancel()
        work.cancel()

        try? await Task.sleep(for: .milliseconds(200))
        #expect(counter.count == 0)
    }
}
