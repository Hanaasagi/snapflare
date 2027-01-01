import AppKit
import Testing

@testable import SnapFlare

/// The parts of a selection session that touch the system, as far as a test can reach them
/// without a window, a real hot key or a change of the app in front. The panels and the Esc key
/// are not tried here: panels need a real screen, and a test never takes a global hot key. Both
/// are for the L4 steps of F-001 and F-002.
@MainActor
@Suite("SelectionRunner", MainActorWorkload())
struct SelectionRunnerTests {
    @Test("the live focus knows this app by its process ID")
    func ownProcess() {
        #expect(SelectionFocus.live.ownPID == ProcessInfo.processInfo.processIdentifier)
    }

    @Test("asking who is in front only reads, and gives a real process or nobody")
    func frontmost() {
        let pid = SelectionFocus.live.frontmostPID()

        #expect(pid == nil || pid! > 0)
    }

    @Test("giving the front to an app that has quit does nothing")
    func activateAnAppThatIsGone() {
        // No process has this ID, so there is nothing to bring forward and nothing may fail.
        SelectionFocus.live.activate(pid_t.max)
    }

    @Test("the live triggers can be started and stopped, and stopped again")
    func liveTriggers() {
        let triggers = SelectionTriggers.live

        triggers.stop()
        triggers.start {}
        triggers.stop()
        triggers.stop()
    }

    // MARK: - Hover timer

    /// Counts how often a wait fired.
    private final class Fired {
        var count = 0
    }

    // These tests never wait for a fixed time to see that something did not happen: the tests
    // of the suite share one main actor, and another one can hold it for seconds, which a fixed
    // time cannot be told from the wait not having had its turn. What did not fire is shown by
    // a second timer that was started later with the same delay: when it has fired, the first
    // would have, had it been alive.

    @Test("the live hover timer fires once, after the delay")
    func liveHoverTimerFires() async {
        let timer = HoverTimer.live
        let fired = Fired()

        timer.start(.milliseconds(20)) { fired.count += 1 }
        #expect(fired.count == 0)
        await waitUntil { fired.count > 0 }
        // A few more turns of the main actor, in which a timer that fires twice would show.
        for _ in 0..<20 { await Task.yield() }

        #expect(fired.count == 1)
    }

    @Test("a live hover timer that was cancelled does not fire, and can be cancelled again")
    func liveHoverTimerCancels() async {
        let timer = HoverTimer.live
        let witness = HoverTimer.live
        let fired = Fired()
        let witnessFired = Fired()

        timer.start(.milliseconds(20)) { fired.count += 1 }
        timer.cancel()
        timer.cancel()
        witness.start(.milliseconds(20)) { witnessFired.count += 1 }
        await waitUntil { witnessFired.count > 0 }

        #expect(witnessFired.count == 1)
        #expect(fired.count == 0)
    }

    @Test("starting a live hover timer again replaces the wait that was going on")
    func liveHoverTimerReplaces() async {
        let timer = HoverTimer.live
        let first = Fired()
        let second = Fired()

        timer.start(.milliseconds(20)) { first.count += 1 }
        timer.start(.milliseconds(20)) { second.count += 1 }
        await waitUntil { second.count > 0 }

        #expect(second.count == 1)
        #expect(first.count == 0)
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
