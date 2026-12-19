import Foundation
import Testing

@testable import SnapFlare

/// A question that a test answers when it likes: each `ask` waits until `answer` is called.
@MainActor
final class ScriptedAsker {
    private(set) var asked = 0
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    func ask() async -> Bool {
        asked += 1
        return await withCheckedContinuation { waiting.append($0) }
    }

    /// How many questions have not been answered yet.
    var unanswered: Int { waiting.count }

    /// Answers the oldest question that is waiting.
    func answer(_ granted: Bool) {
        guard !waiting.isEmpty else {
            Issue.record("a question was answered that nobody had put")
            return
        }
        waiting.removeFirst().resume(returning: granted)
    }
}

/// Lets what is waiting on the main actor run, until `condition` holds or nothing more happens.
@MainActor
func settle(until condition: @MainActor () -> Bool = { false }) async {
    for _ in 0..<1000 {
        if condition() { return }
        await Task.yield()
    }
}

@Suite("PermissionPolling")
@MainActor
struct PermissionPollingTests {
    private final class Allowed {
        var count = 0
    }

    private func makePolling(
        _ scheduler: ManualScheduler, _ asker: ScriptedAsker, _ allowed: Allowed
    ) -> PermissionPolling {
        PermissionPolling(
            scheduler: scheduler, ask: { await asker.ask() }, onAllowed: { allowed.count += 1 })
    }

    @Test("nothing is asked until the first interval has passed")
    func firstQuestionAfterAnInterval() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let polling = makePolling(scheduler, asker, Allowed())
        polling.start()
        scheduler.advance(by: 1.4)
        await settle()
        #expect(asker.asked == 0)
        scheduler.advance(by: 0.1)
        await settle(until: { asker.asked == 1 })
        #expect(asker.asked == 1)
    }

    @Test("the question is put every 1.5 seconds while the answer is no")
    func askedEveryInterval() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let allowed = Allowed()
        let polling = makePolling(scheduler, asker, allowed)
        polling.start()
        for round in 1...4 {
            scheduler.advance(by: PermissionPolling.interval)
            await settle(until: { asker.asked == round })
            #expect(asker.asked == round)
            asker.answer(false)
            await settle()
        }
        #expect(allowed.count == 0)
        #expect(polling.isRunning)
    }

    @Test("a question that has no answer yet is not asked again")
    func oneAtATime() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let polling = makePolling(scheduler, asker, Allowed())
        polling.start()
        scheduler.advance(by: 1.5)
        await settle(until: { asker.asked == 1 })
        scheduler.advance(by: 4.5)
        await settle()
        #expect(asker.asked == 1)
        #expect(asker.unanswered == 1)
        asker.answer(false)
        await settle()
        scheduler.advance(by: 1.5)
        await settle(until: { asker.asked == 2 })
        #expect(asker.asked == 2)
    }

    @Test("a yes ends the polling and is told once")
    func yesEnds() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let allowed = Allowed()
        let polling = makePolling(scheduler, asker, allowed)
        polling.start()
        scheduler.advance(by: 1.5)
        await settle(until: { asker.asked == 1 })
        asker.answer(true)
        await settle(until: { allowed.count == 1 })
        #expect(allowed.count == 1)
        #expect(!polling.isRunning)
        #expect(scheduler.pending == 0)
        scheduler.advance(by: 30)
        await settle()
        #expect(asker.asked == 1)
        #expect(allowed.count == 1)
    }

    @Test("an answer that comes after the polling was stopped is let go")
    func lateAnswer() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let allowed = Allowed()
        let polling = makePolling(scheduler, asker, allowed)
        polling.start()
        scheduler.advance(by: 1.5)
        await settle(until: { asker.asked == 1 })
        polling.stop()
        asker.answer(true)
        await settle()
        #expect(allowed.count == 0)
        #expect(scheduler.pending == 0)
    }

    @Test("starting twice schedules one piece of work")
    func startTwice() {
        let scheduler = ManualScheduler()
        let polling = makePolling(scheduler, ScriptedAsker(), Allowed())
        polling.start()
        polling.start()
        #expect(scheduler.pending == 1)
    }

    @Test("stopping takes the work away, and it can be started again")
    func stopAndStart() async {
        let scheduler = ManualScheduler()
        let asker = ScriptedAsker()
        let polling = makePolling(scheduler, asker, Allowed())
        polling.start()
        polling.stop()
        #expect(scheduler.pending == 0)
        #expect(!polling.isRunning)
        scheduler.advance(by: 10)
        await settle()
        #expect(asker.asked == 0)
        polling.start()
        scheduler.advance(by: 1.5)
        await settle(until: { asker.asked == 1 })
        #expect(asker.asked == 1)
    }
}
