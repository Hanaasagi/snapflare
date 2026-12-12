import Foundation
import Testing

@testable import SnapFlare

/// When the handle comes up at the edge, and when the panel of the decoration comes out of it and
/// goes back (F-005, M10.3): where the pointer is, how long it has been there, and a click on the
/// handle, with a clock that is moved by hand and a window that is a few variables. How the
/// pointer is found over the real view is `EditorContentViewTests`'s, and how it feels is for the
/// L4 steps.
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
        /// Whether a panel that is put away says so to the reveal, as the window does when the
        /// state tells it that the panel is not open any more.
        var tellsWhenTheyClose = false
        weak var reveal: EdgeReveal?
        /// Every call of `setHandle(raised:)`, in order.
        private(set) var handleCalls: [Bool] = []
        /// Every call of `setPanel(shown:)`, in order.
        private(set) var panelCalls: [Bool] = []

        func setHandle(raised: Bool) {
            handleCalls.append(raised)
        }

        func setPanel(shown: Bool) {
            panelCalls.append(shown)
            guard !shown || canShowPanel else { return }
            isPanelShown = shown
            if !shown, tellsWhenTheyClose { reveal?.panelDidClose() }
        }
    }

    private func make() -> (reveal: EdgeReveal, target: Target, clock: ManualScheduler) {
        let clock = ManualScheduler()
        let reveal = EdgeReveal(scheduler: clock)
        let target = Target()
        reveal.target = target
        target.reveal = reveal
        return (reveal, target, clock)
    }

    private let show = EdgeReveal.showDelay
    private let hide = EdgeReveal.hideDelay

    /// The handle is up, with the pointer on it.
    private func raised() -> (reveal: EdgeReveal, target: Target, clock: ManualScheduler) {
        let made = make()
        made.reveal.pointerMoved(to: .edge)
        made.clock.advance(by: show)
        made.reveal.pointerMoved(to: .handle)
        return made
    }

    /// The panel is out, brought by a click on the handle, and the pointer is on the panel.
    private func out() -> (reveal: EdgeReveal, target: Target, clock: ManualScheduler) {
        let made = raised()
        made.reveal.handleClicked()
        made.reveal.pointerMoved(to: .panel)
        return made
    }

    @Test(
        "the handle comes up 0.1 seconds after the pointer is at the edge, and the panel goes 0.3")
    func delays() {
        #expect(EdgeReveal.showDelay == 0.1)
        #expect(EdgeReveal.hideDelay == 0.3)
    }

    // MARK: The handle comes up

    @Test("the pointer at the edge brings the handle up, but not at once")
    func handleComesUpAfterTheDelay() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        #expect(!reveal.isHandleRaised)
        clock.advance(by: show - 0.001)
        #expect(!reveal.isHandleRaised)
        clock.advance(by: 0.001)
        #expect(reveal.isHandleRaised)
        #expect(target.handleCalls == [true])
    }

    @Test(
        "the pointer does not bring the panel out, at the edge or on the handle, for as long as it likes"
    )
    func pointerAloneDoesNotBringThePanel() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        clock.advance(by: 60)
        reveal.pointerMoved(to: .handle)
        clock.advance(by: 60)

        #expect(reveal.isHandleRaised)
        #expect(target.panelCalls.isEmpty)
        #expect(!target.isPanelShown)
    }

    @Test("a pointer that only crosses the edge on its way does not bring the handle up")
    func crossingTheEdge() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        clock.advance(by: show - 0.05)
        reveal.pointerMoved(to: .away)
        clock.advance(by: 10)

        #expect(target.handleCalls.isEmpty)
        #expect(clock.pending == 0)
    }

    @Test("a pointer that comes back to the edge starts the delay again")
    func delayStartsAgain() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        clock.advance(by: 0.06)
        reveal.pointerMoved(to: .away)
        clock.advance(by: 0.06)
        reveal.pointerMoved(to: .edge)
        clock.advance(by: 0.06)
        #expect(target.handleCalls.isEmpty)
        clock.advance(by: 0.04)
        #expect(target.handleCalls == [true])
    }

    @Test("a pointer that is back at the edge before the first delay was over has a whole new one")
    func delayStartsAgainBeforeTheFirstWasOver() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        clock.advance(by: show * 0.6)
        reveal.pointerMoved(to: .away)
        clock.advance(by: show * 0.2)
        reveal.pointerMoved(to: .edge)
        // The first delay would be over by now, and the one that began on the way back is not.
        clock.advance(by: show * 0.5)
        #expect(target.handleCalls.isEmpty)
        clock.advance(by: show * 0.4)
        #expect(target.handleCalls.isEmpty)
        clock.advance(by: show * 0.2)
        #expect(target.handleCalls == [true])
        #expect(clock.pending == 0)
    }

    @Test("moving at the edge does not move the delay")
    func movingAtTheEdge() {
        let (reveal, target, clock) = make()

        for _ in 0..<5 {
            reveal.pointerMoved(to: .edge)
            clock.advance(by: 0.025)
        }

        #expect(target.handleCalls == [true])
    }

    @Test("from the edge to the handle, which is up by then, is not a new delay")
    func edgeThenHandle() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        clock.advance(by: show)
        reveal.pointerMoved(to: .handle)
        reveal.pointerMoved(to: .edge)
        clock.advance(by: 60)

        #expect(target.handleCalls == [true])
        #expect(clock.pending == 0)
    }

    @Test("the pointer that goes to the handle at once, with it down, brings it up after the delay")
    func straightToTheHandle() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .handle)
        clock.advance(by: show)

        #expect(target.handleCalls == [true])
    }

    @Test("the handle does not come up while it must not, and comes up with the next move after")
    func notWhileBusy() {
        let (reveal, target, clock) = make()
        target.canShowPanel = false

        reveal.pointerMoved(to: .edge)
        #expect(clock.pending == 0)
        clock.advance(by: 10)
        #expect(target.handleCalls.isEmpty)

        // The pointer has been resting at the edge: its next move is the one that counts.
        target.canShowPanel = true
        reveal.pointerMoved(to: .edge)
        clock.advance(by: show)
        #expect(target.handleCalls == [true])
    }

    @Test("a handle that must not come up when the time is up stays down")
    func notWhenTheTimeIsUp() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .edge)
        target.canShowPanel = false
        clock.advance(by: show)

        #expect(target.handleCalls.isEmpty)
        #expect(!reveal.isHandleRaised)
    }

    @Test("a pointer on the panel, which is not at the edge, does not bring the handle up")
    func panelZoneBringsNothing() {
        let (reveal, target, clock) = make()

        reveal.pointerMoved(to: .panel)
        clock.advance(by: 60)

        #expect(target.handleCalls.isEmpty)
        #expect(clock.pending == 0)
    }

    // MARK: The handle goes down

    @Test(
        "a handle that the pointer has left goes down after the delay, and the panel is not touched"
    )
    func handleGoesDown() {
        let (reveal, target, clock) = raised()

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide - 0.001)
        #expect(reveal.isHandleRaised)
        clock.advance(by: 0.001)
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])
        #expect(target.panelCalls.isEmpty)
    }

    @Test("the handle stays up for as long as the pointer is at the edge or on it")
    func handleStaysWhileTheyAreOn() {
        let (reveal, target, clock) = raised()

        clock.advance(by: 60)
        reveal.pointerMoved(to: .edge)
        clock.advance(by: 60)
        reveal.pointerMoved(to: .handle)
        clock.advance(by: 60)

        #expect(reveal.isHandleRaised)
        #expect(target.handleCalls == [true])
    }

    @Test("a pointer that strays out for a moment and comes back finds the handle there")
    func handleStraying() {
        let (reveal, target, clock) = raised()

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide - 0.1)
        reveal.pointerMoved(to: .handle)
        clock.advance(by: 60)

        #expect(reveal.isHandleRaised)
        #expect(target.handleCalls == [true])
    }

    @Test("a handle that goes down and is called again comes up after the delay, not before")
    func handleBackAgain() {
        let (reveal, target, clock) = raised()
        reveal.pointerMoved(to: .away)
        clock.advance(by: hide)

        reveal.pointerMoved(to: .edge)
        clock.advance(by: show - 0.001)
        #expect(!reveal.isHandleRaised)
        clock.advance(by: 0.001)
        #expect(target.handleCalls == [true, false, true])
    }

    // MARK: The panel comes out

    @Test("a click on the handle brings the panel out, with the handle still up")
    func clickBringsThePanelOut() {
        let (reveal, target, _) = raised()

        reveal.handleClicked()

        #expect(target.isPanelShown)
        #expect(target.panelCalls == [true])
        #expect(reveal.isHandleRaised)
        #expect(target.handleCalls == [true])
    }

    @Test("a click with no pointer at the edge, as a key or a voice does it, brings it out too")
    func clickWithoutThePointer() {
        let (reveal, target, clock) = make()

        reveal.handleClicked()

        #expect(target.isPanelShown)
        #expect(reveal.isHandleRaised)
        #expect(target.handleCalls == [true])
        // Nothing sends it back: no pointer has been away from anything.
        clock.advance(by: 60)
        #expect(target.isPanelShown)
    }

    @Test("a click while the handle must not come up does nothing")
    func clickWhileBusy() {
        let (reveal, target, _) = make()
        target.canShowPanel = false

        reveal.handleClicked()

        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls.isEmpty)
    }

    @Test("a click takes the delays that were running with it")
    func clickEndsTheDelays() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .edge)
        #expect(clock.pending == 1)

        reveal.handleClicked()

        #expect(clock.pending == 0)
        #expect(target.isPanelShown)
        // The handle is up, and the delay that would have brought it is not what does it.
        #expect(target.handleCalls == [true])
    }

    // MARK: The panel goes back

    @Test("a second click puts the panel away, and the handle goes down with it")
    func secondClickPutsThePanelAway() {
        let (reveal, target, clock) = out()

        reveal.handleClicked()

        #expect(!target.isPanelShown)
        #expect(target.panelCalls == [true, false])
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])
        clock.advance(by: 60)
        #expect(!target.isPanelShown)
        #expect(clock.pending == 0)
    }

    @Test(
        "the handle that was put away by a click comes up again at the next time the pointer is at the edge"
    )
    func upAgainAfterAClick() {
        let (reveal, target, clock) = out()
        reveal.handleClicked()

        reveal.pointerMoved(to: .away)
        reveal.pointerMoved(to: .edge)
        clock.advance(by: show)

        #expect(target.handleCalls == [true, false, true])
        #expect(!target.isPanelShown)
    }

    @Test("a panel that the pointer has left goes back after the delay, and the handle with it")
    func goesBackAfterTheDelay() {
        let (reveal, target, clock) = out()

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide - 0.001)
        #expect(target.isPanelShown)
        #expect(reveal.isHandleRaised)
        clock.advance(by: 0.001)

        #expect(!target.isPanelShown)
        #expect(target.panelCalls == [true, false])
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])
    }

    @Test("the panel stays for as long as the pointer is on it or on its handle")
    func staysWhileTheyAreOn() {
        let (reveal, target, clock) = out()

        clock.advance(by: 60)
        reveal.pointerMoved(to: .handle)
        clock.advance(by: 60)
        reveal.pointerMoved(to: .panel)
        clock.advance(by: 60)

        #expect(target.isPanelShown)
        #expect(target.panelCalls == [true])
    }

    @Test("a pointer that strays out of the panel for a moment and comes back finds it there")
    func strayingForAMoment() {
        for back in [EdgeReveal.Zone.panel, .handle] {
            let (reveal, target, clock) = out()

            reveal.pointerMoved(to: .away)
            clock.advance(by: hide - 0.1)
            reveal.pointerMoved(to: back)
            clock.advance(by: 60)

            #expect(target.isPanelShown, "back on the \(back)")
            #expect(reveal.isHandleRaised, "back on the \(back)")
            #expect(target.panelCalls == [true], "back on the \(back)")
        }
    }

    @Test("a pointer that strays out, comes back and strays out again has the whole delay again")
    func strayingTwice() {
        for back in [EdgeReveal.Zone.panel, .handle] {
            let (reveal, target, clock) = out()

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
            #expect(target.panelCalls == [true, false], "back on the \(back)")
        }
    }

    @Test("a panel is not put away from under what the user is typing in it, or choosing for it")
    func heldPanelStays() {
        let (reveal, target, clock) = out()
        target.isPanelHeld = true

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide * 5)
        #expect(target.isPanelShown)
        #expect(reveal.isHandleRaised)

        // It goes when that is over: the next time the delay is up.
        target.isPanelHeld = false
        clock.advance(by: hide)
        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
        #expect(target.panelCalls == [true, false])
    }

    @Test("a pointer that is back on the panel while it is held has nothing to go away from")
    func heldPanelAndTheReturn() {
        let (reveal, target, clock) = out()
        target.isPanelHeld = true
        reveal.pointerMoved(to: .away)
        clock.advance(by: hide)

        reveal.pointerMoved(to: .panel)
        target.isPanelHeld = false
        clock.advance(by: 60)

        #expect(target.isPanelShown)
        #expect(clock.pending == 0)
    }

    @Test(
        "a panel that was brought out with no pointer goes when the pointer has been on it and left"
    )
    func panelOfTheKeyboardAndThePointer() {
        let (reveal, target, clock) = make()
        reveal.handleClicked()

        reveal.pointerMoved(to: .handle)
        clock.advance(by: 60)
        #expect(target.isPanelShown)
        #expect(clock.pending == 0)

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide)
        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
    }

    // MARK: When it is put away by someone else

    @Test("a panel that something else put away takes the handle down with it, at once")
    func closedByOthers() {
        let (reveal, target, clock) = out()
        target.isPanelShown = false

        reveal.panelDidClose()

        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])
        #expect(clock.pending == 0)
    }

    @Test("a panel that goes back and tells that it did is not taken down twice")
    func closedAndToldOnce() {
        let (reveal, target, clock) = out()
        target.tellsWhenTheyClose = true

        reveal.pointerMoved(to: .away)
        clock.advance(by: hide)

        #expect(target.panelCalls == [true, false])
        #expect(target.handleCalls == [true, false])
        #expect(clock.pending == 0)
    }

    @Test(
        "a click that puts the panel away, and the window tells that it is, is not taken down twice"
    )
    func clickedAndToldOnce() {
        let (reveal, target, _) = out()
        target.tellsWhenTheyClose = true

        reveal.handleClicked()

        #expect(target.panelCalls == [true, false])
        #expect(target.handleCalls == [true, false])
    }

    @Test(
        "with the panel put away by someone else, the pointer on the handle's old place is nothing")
    func closedByOthersAndThePointerRests() {
        let (reveal, target, clock) = out()
        reveal.pointerMoved(to: .handle)
        target.isPanelShown = false
        reveal.panelDidClose()

        // The next move: the handle has to be called up again, as it would for a new pointer.
        reveal.pointerMoved(to: .handle)
        clock.advance(by: show)

        #expect(target.handleCalls == [true, false, true])
    }

    // MARK: Not there

    @Test("with no panel at all, the panel is put away, the handle goes down, and nothing comes up")
    func notAvailable() {
        let (reveal, target, clock) = out()
        target.tellsWhenTheyClose = true

        reveal.isAvailable = false
        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
        #expect(target.panelCalls == [true, false])
        #expect(target.handleCalls == [true, false])

        reveal.pointerMoved(to: .edge)
        clock.advance(by: 60)
        reveal.handleClicked()
        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])

        // It does not come back with the panel: that is for the pointer to ask.
        reveal.isAvailable = true
        #expect(!target.isPanelShown)
        #expect(!reveal.isHandleRaised)
        reveal.pointerMoved(to: .away)
        reveal.pointerMoved(to: .edge)
        clock.advance(by: show)
        #expect(reveal.isHandleRaised)
    }

    @Test("with no panel, a handle that is up and was not clicked goes down")
    func notAvailableLowersTheHandle() {
        let (reveal, target, clock) = raised()
        #expect(reveal.isHandleRaised)

        reveal.isAvailable = false
        #expect(!reveal.isHandleRaised)
        #expect(target.handleCalls == [true, false])
        #expect(target.panelCalls.isEmpty)
        clock.advance(by: 60)
        #expect(target.handleCalls == [true, false])
        #expect(clock.pending == 0)
    }

    @Test("with no panel, the delays that were running do nothing")
    func notAvailableCancelsTheDelays() {
        let (reveal, target, clock) = make()
        reveal.pointerMoved(to: .edge)
        reveal.isAvailable = false
        clock.advance(by: 60)
        #expect(target.handleCalls.isEmpty)
        #expect(clock.pending == 0)

        reveal.isAvailable = true
        reveal.pointerMoved(to: .handle)
        reveal.pointerMoved(to: .away)
        reveal.isAvailable = false
        clock.advance(by: 60)
        #expect(clock.pending == 0)
    }

    @Test("a window that is gone leaves nothing to ask")
    func targetGone() {
        let clock = ManualScheduler()
        let reveal = EdgeReveal(scheduler: clock)
        var target: Target? = Target()
        reveal.target = target
        reveal.pointerMoved(to: .edge)
        target = nil

        clock.advance(by: 60)
        reveal.handleClicked()
        reveal.pointerMoved(to: .away)
        clock.advance(by: 60)

        #expect(target == nil)
        #expect(!reveal.isHandleRaised)
    }
}
