import Foundation
import Testing

@testable import SnapFlare

/// What a start does about another copy of the app (F-018): the first copy to take the lock runs,
/// one that finds it taken waits a moment in case that copy is just quitting, and then gives way.
/// Time is moved by hand, and the lock is a list of answers.
@Suite("InstanceGuard")
struct InstanceGuardTests {
    /// A way to try the lock that gives the answers one after the other, the last one for good,
    /// and a clock that only adds up what was waited.
    private final class Script {
        private var answers: [InstanceGuard.Attempt]
        private(set) var attempts = 0
        private(set) var waited: TimeInterval = 0

        init(_ answers: [InstanceGuard.Attempt]) {
            self.answers = answers
        }

        func attempt() -> InstanceGuard.Attempt {
            attempts += 1
            return answers.count > 1 ? answers.removeFirst() : answers[0]
        }

        func sleep(_ seconds: TimeInterval) {
            waited += seconds
        }
    }

    private func decide(waitsForLock: Bool = false, _ answers: [InstanceGuard.Attempt])
        -> (InstanceGuard.Decision, Script)
    {
        let script = Script(answers)
        let decision = InstanceGuard.decide(
            waitsForLock: waitsForLock, attempt: script.attempt, sleep: script.sleep)
        return (decision, script)
    }

    @Test("the first copy takes the lock at once and runs")
    func firstCopyRuns() {
        let (decision, script) = decide([.acquired])

        #expect(decision == .runTheApp)
        #expect(script.attempts == 1)
        #expect(script.waited == 0)
    }

    @Test("a copy that finds the lock taken for good gives way after half a second")
    func secondCopyGivesWay() {
        let (decision, script) = decide([.busy])

        #expect(decision == .giveWay)
        #expect(abs(script.waited - 0.5) < 1e-9, "\(script.waited)")
        // One try at the start and one after each of the ten waits of 50 ms.
        #expect(script.attempts == 11)
    }

    @Test("a copy that has just been quit lets go in the grace, and the next copy runs")
    func graceIsEnough() {
        let (decision, script) = decide([.busy, .busy, .busy, .acquired])

        #expect(decision == .runTheApp)
        #expect(script.attempts == 4)
        #expect(abs(script.waited - 0.15) < 1e-9, "\(script.waited)")
    }

    @Test("a copy that lets go only after the grace is too late for an ordinary start")
    func tooLate() {
        let (decision, _) = decide(Array(repeating: .busy, count: 11) + [.acquired])

        #expect(decision == .giveWay)
    }

    @Test("a start that the app made waits ten seconds for the copy that is quitting")
    func relaunchWaitsLonger() {
        let (decision, script) = decide(waitsForLock: true, [.busy])

        #expect(decision == .giveWay)
        #expect(abs(script.waited - 10) < 1e-6, "\(script.waited)")
    }

    @Test("a start that the app made takes over when the old copy lets go")
    func relaunchTakesOver() {
        let (decision, script) = decide(
            waitsForLock: true, Array(repeating: .busy, count: 40) + [.acquired])

        #expect(decision == .runTheApp)
        #expect(abs(script.waited - 2) < 1e-9, "\(script.waited)")
    }

    @Test("a lock that cannot be tried does not keep the user from the app")
    func failingGuardFailsOpen() {
        let (decision, script) = decide([.failed])

        #expect(decision == .runTheApp)
        #expect(script.attempts == 1)
        #expect(script.waited == 0)
    }

    @Test("a lock that fails after a busy one still lets the app run")
    func failureAfterBusy() {
        let (decision, _) = decide([.busy, .failed])

        #expect(decision == .runTheApp)
    }
}
