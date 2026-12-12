import Foundation
import Testing

@testable import SnapFlare

/// When the panel of the decoration comes out of the edge and when it goes back (F-005, M10.3):
/// where the pointer is, and how long it has been there, with a clock that is moved by hand and a
/// window that is a few variables. How the pointer is found over the real view is
/// `EditorContentViewTests`'s, and how it feels is for the L4 steps.
@MainActor
@Suite("EdgeReveal")
struct EdgeRevealTests {
    /// The window, as far as the reveal knows it. Like the state, it does not let the panel out
    /// while it must not.
    @MainActor
    private final class Target: EdgeRevealTarget {
        var isPanelShown = false
        var canShowPanel = true
        var isPanelHeld = false
        /// Every call of `setPanel(shown:)`, in order.
        private(set) var calls: [Bool] = []

        func setPanel(shown: Bool) {
            calls.append(shown)
            guard !shown || canShowPanel else { return }
            isPanelShown = shown
        }
    }

    private func make() -> (reveal: EdgeReveal, target: Target, clock: ManualScheduler) {
        let clock = ManualScheduler()
        let reveal = EdgeReveal(scheduler: clock)
        let target = Target()
        reveal.target = target
        return (reveal, target, clock)
    }

    private let show = EdgeReveal.showDelay
    private let hide = EdgeReveal.hideDelay

    @Test(
        "the panel comes out 0.15 seconds after the pointer is on the tab, and goes 0.4 after it left"
    )
    func delays() {
        #expect(EdgeReveal.showDelay == 0.15)
        #expect(EdgeReveal.hideDelay == 0.4)
    }

    // MARK: Coming out

    @Test("the pointer on the tab brings the panel out, but not at once")
    func comesOutAfterTheDelay() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .tab)
        #expect(!target.isPanelShown)
        clock.advance(by: show - 0.001)
        #expect(!target.isPanelShown)
        clock.advance(by: 0.001)
        #expect(target.isPanelShown)
        #expect(target.calls == [true])
        #expect(!reveal.isKept)
    }

    @Test("a pointer that only crosses the tab on its way does not bring the panel out")
    func crossingTheTab() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .tab)
        clock.advance(by: show - 0.05)
        reveal.pointerMoved(to: .away)
        clock.advance(by: 10)

        #expect(target.calls.isEmpty)
        #expect(clock.pending == 0)
    }

    @Test("a pointer that comes back to the tab starts the delay again")
    func delayStartsAgain() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .tab)
        clock.advance(by: 0.1)
        reveal.pointerMoved(to: .away)
        clock.advance(by: 0.1)
        reveal.pointerMoved(to: .tab)
        clock.advance(by: 0.1)
        #expect(!target.isPanelShown)
        clock.advance(by: 0.05)
        #expect(target.calls == [true])
    }

    @Test("moving on the tab does not move the delay")
    func movingOnTheTab() {
        let (reveal, target, clock) = make()

        for _ in 0..<5 {
            reveal.pointerMoved(to: .tab)
            clock.advance(by: 0.03)
        }
        #expect(target.calls == [true])
    }

    @Test("the panel does not come out while it must not, and comes out with the next move after")
    func notWhileBusy() {
        let (reveal, target, clock) = make()
        target.canShowPanel = false

        reveal.pointerMoved(to: .tab)
        #expect(clock.pending == 0)
        clock.advance(by: 10)
        #expect(target.calls.isEmpty)

        // The pointer has been resting on the tab: its next move is the one that counts.
        target.canShowPanel = true
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        #expect(target.calls == [true])
    }

    @Test("a panel that must not come out when the time is up stays where it is")
    func notWhenTheTimeIsUp() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .tab)
        target.canShowPanel = false
        clock.advance(by: show)

        #expect(target.calls.isEmpty)
        #expect(!target.isPanelShown)
    }

    // MARK: Going back

    @Test("a panel that the pointer has left goes back after the delay")
    func goesBackAfterTheDelay() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        reveal.pointerMoved(to: .panel)

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide - 0.001)
        #expect(target.isPanelShown)
        clock.advance(by: 0.001)
        #expect(!target.isPanelShown)
        #expect(target.calls == [true, false])
    }

    @Test("the panel stays for as long as the pointer is on it or on its tab")
    func staysWhileTheyAreOn() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)

        reveal.pointerMoved(to: .panel)
        clock.advance(by: 60)
        reveal.pointerMoved(to: .tab)
        clock.advance(by: 60)
        reveal.pointerMoved(to: .panel)
        clock.advance(by: 60)

        #expect(target.isPanelShown)
        #expect(target.calls == [true])
    }

    @Test("a pointer that strays out for a moment and comes back finds the panel there")
    func strayingForAMoment() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        reveal.pointerMoved(to: .panel)

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide - 0.1)
        reveal.pointerMoved(to: .panel)
        clock.advance(by: 60)

        #expect(target.isPanelShown)
        #expect(target.calls == [true])
    }

    @Test("a pointer that strays out, comes back and strays out again has the whole delay again")
    func strayingTwice() {
        for back in [EdgeReveal.Zone.panel, .tab] {
            let (reveal, target, clock) = make()
            reveal.pointerMoved(to: .tab)
            clock.advance(by: show)
            reveal.pointerMoved(to: .panel)

            reveal.pointerMoved(to: .away)
            clock.advance(by: hide - 0.1)
            reveal.pointerMoved(to: back)
            clock.advance(by: 0.05)
            reveal.pointerMoved(to: .away)

            // What was left of the first delay does not count: the panel goes `hide` after the
            // pointer left the last time.
            clock.advance(by: hide - 0.001)
            #expect(target.isPanelShown, "back on the \(back)")
            clock.advance(by: 0.001)
            #expect(!target.isPanelShown, "back on the \(back)")
            #expect(target.calls == [true, false], "back on the \(back)")
        }
    }

    @Test("a panel is not put away from under what the user is typing in it")
    func heldPanelStays() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        reveal.pointerMoved(to: .panel)
        target.isPanelHeld = true

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide * 5)
        #expect(target.isPanelShown)

        // It goes when the typing is over: the next time the delay is up.
        target.isPanelHeld = false
        clock.advance(by: hide)
        #expect(!target.isPanelShown)
        #expect(target.calls == [true, false])
    }

    @Test("a pointer that is back on the panel while it is held has nothing to go away from")
    func heldPanelAndTheReturn() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        target.isPanelHeld = true
        reveal.pointerMoved(to: .away)
        clock.advance(by: hide)
        reveal.pointerMoved(to: .panel)
        target.isPanelHeld = false
        clock.advance(by: 60)

        #expect(target.isPanelShown)
        #expect(clock.pending == 0)
    }

    // MARK: Keeping

    @Test("a click on the tab keeps the panel out, which stays when the pointer is gone")
    func clickKeeps() {
        let (reveal, target, clock) = make()
        var told: [Bool] = []
        reveal.onKeptChanged = { told.append($0) }
        reveal.pointerMoved(to: .tab)

        reveal.tabClicked()
        #expect(target.isPanelShown)
        #expect(reveal.isKept)
        #expect(told == [true])

        reveal.pointerMoved(to: .away)
        clock.advance(by: 60)
        #expect(target.isPanelShown)
        #expect(clock.pending == 0)
    }

    @Test("a click on the tab of a panel that is out already keeps it, and asks for it once")
    func clickKeepsThePanelThatIsOut() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)

        reveal.tabClicked()

        #expect(reveal.isKept)
        #expect(target.isPanelShown)
        #expect(clock.pending == 0)
    }

    @Test("a second click lets the panel go, and it does not come out again under the pointer")
    func clickLetsGo() {
        let (reveal, target, clock) = make()
        var told: [Bool] = []
        reveal.onKeptChanged = { told.append($0) }
        reveal.pointerMoved(to: .tab)
        reveal.tabClicked()

        reveal.tabClicked()
        #expect(!target.isPanelShown)
        #expect(!reveal.isKept)
        #expect(told == [true, false])

        // The pointer is still on the tab.
        reveal.pointerMoved(to: .tab)
        clock.advance(by: 60)
        #expect(!target.isPanelShown)

        // It is out again at the next time the pointer comes to the tab.
        reveal.pointerMoved(to: .away)
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        #expect(target.isPanelShown)
    }

    @Test("a click with no pointer on the tab, as a key or a voice does it, keeps the panel too")
    func clickWithoutThePointer() {
        let (reveal, target, _) = make()

        reveal.tabClicked()
        #expect(target.isPanelShown)
        #expect(reveal.isKept)

        reveal.tabClicked()
        #expect(!target.isPanelShown)
        #expect(!reveal.isKept)
    }

    @Test("a click while the panel must not come out keeps nothing")
    func clickWhileBusy() {
        let (reveal, target, _) = make()
        target.canShowPanel = false

        reveal.tabClicked()

        #expect(!target.isPanelShown)
        #expect(!reveal.isKept)
    }

    @Test("a click takes the delay that was running with it")
    func clickEndsTheDelays() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        #expect(clock.pending == 1)

        reveal.tabClicked()
        #expect(clock.pending == 0)
        #expect(target.isPanelShown)
    }

    @Test("a panel that something else put away is not kept any more")
    func closedByOthers() {
        let (reveal, target, _) = make()
        var told: [Bool] = []
        reveal.onKeptChanged = { told.append($0) }
        reveal.tabClicked()
        #expect(reveal.isKept)

        target.isPanelShown = false
        reveal.panelDidClose()

        #expect(!reveal.isKept)
        #expect(told == [true, false])
    }

    // MARK: Not there

    @Test("with no panel at all, the kept one is let go and put away, and nothing comes out")
    func notAvailable() {
        let (reveal, target, clock) = make()
        var told: [Bool] = []
        reveal.onKeptChanged = { told.append($0) }
        reveal.tabClicked()
        #expect(target.isPanelShown)

        reveal.isAvailable = false
        #expect(!target.isPanelShown)
        #expect(!reveal.isKept)
        #expect(told == [true, false])

        reveal.pointerMoved(to: .tab)
        clock.advance(by: 60)
        reveal.tabClicked()
        #expect(!target.isPanelShown)
        #expect(!reveal.isKept)

        // It does not come back with the panel: that is for the pointer to ask.
        reveal.isAvailable = true
        #expect(!target.isPanelShown)
        reveal.pointerMoved(to: .away)
        reveal.pointerMoved(to: .tab)
        clock.advance(by: show)
        #expect(target.isPanelShown)
    }

    @Test("with no panel, the delays that were running do nothing")
    func notAvailableCancelsTheDelays() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .tab)
        reveal.isAvailable = false
        clock.advance(by: 60)
        #expect(target.calls.isEmpty)
        #expect(clock.pending == 0)
    }

    @Test("a window that is gone leaves nothing to ask")
    func targetGone() {
        let clock = ManualScheduler()
        let reveal = EdgeReveal(scheduler: clock)
        var target: Target? = Target()
        reveal.target = target
        reveal.pointerMoved(to: .tab)
        target = nil

        clock.advance(by: 60)
        reveal.tabClicked()
        reveal.pointerMoved(to: .away)
        clock.advance(by: 60)

        #expect(target == nil)
        #expect(!reveal.isKept)
    }
}
