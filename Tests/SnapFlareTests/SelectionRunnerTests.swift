import AppKit
import Testing

@testable import SnapFlare

/// The parts of a selection session that touch the system, as far as a test can reach them
/// without a window, a real hot key or a change of the app in front. The panels and the Esc key
/// are not tried here: panels need a real screen, and a test never takes a global hot key. Both
/// are for the L4 steps of F-001 and F-002.
@MainActor
@Suite("SelectionRunner")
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
}
