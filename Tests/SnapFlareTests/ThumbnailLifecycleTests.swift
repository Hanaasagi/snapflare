import Testing

@testable import SnapFlare

/// The rules of F-004 "停留与计时" and "一次一个与替换", one test each.
@Suite("ThumbnailLifecycle")
struct ThumbnailLifecycleTests {
    /// A lifecycle whose thumbnail has just appeared.
    private func shown(cursorInside: Bool = false) -> ThumbnailLifecycle {
        var lifecycle = ThumbnailLifecycle()
        _ = lifecycle.handle(.appeared(cursorInside: cursorInside))
        return lifecycle
    }

    /// A lifecycle whose thumbnail is being dragged.
    private func dragged() -> ThumbnailLifecycle {
        var lifecycle = shown(cursorInside: true)
        _ = lifecycle.handle(.dragBegan)
        return lifecycle
    }

    @Test("the thumbnail stays for four seconds")
    func dwellTime() {
        #expect(ThumbnailLifecycle.dwell == .seconds(4))
    }

    @Test("a thumbnail that appears starts the countdown")
    func appearingStartsTheCountdown() {
        var lifecycle = ThumbnailLifecycle()
        #expect(lifecycle.phase == .hidden)
        #expect(lifecycle.handle(.appeared(cursorInside: false)) == [.startTimer])
        #expect(lifecycle.phase == .visible)
    }

    @Test("a thumbnail that appears under the cursor waits until the cursor leaves")
    func appearingUnderTheCursor() {
        var lifecycle = ThumbnailLifecycle()
        #expect(lifecycle.handle(.appeared(cursorInside: true)) == [])
        #expect(lifecycle.isHovering)
        #expect(lifecycle.handle(.cursorExited) == [.startTimer])
        #expect(!lifecycle.isHovering)
    }

    @Test("when the countdown runs out the thumbnail slides out and is gone afterwards")
    func countdownEnds() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.timerFired) == [.slideOut])
        #expect(lifecycle.phase == .closing)
        #expect(lifecycle.handle(.slideOutFinished) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("the cursor on the thumbnail pauses the countdown, leaving it starts a full one")
    func hoverPausesAndRestarts() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.cursorEntered) == [.cancelTimer])
        #expect(lifecycle.isHovering)
        #expect(lifecycle.handle(.cursorExited) == [.startTimer])
        #expect(!lifecycle.isHovering)
    }

    @Test("a countdown that fires while the cursor is on the thumbnail changes nothing")
    func staleTimerWhileHovering() {
        var lifecycle = shown()
        _ = lifecycle.handle(.cursorEntered)
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.phase == .visible)
    }

    @Test(
        "a countdown that fires during a drag changes nothing, with the cursor on the thumbnail or off it"
    )
    func staleTimerWhileDragging() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.phase == .visible)

        // Off the thumbnail, it is the drag alone that holds it.
        _ = lifecycle.handle(.cursorExited)
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.phase == .visible)
    }

    @Test("a drag pauses the countdown, and the cursor moving about does not restart it")
    func dragPauses() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.dragBegan) == [.cancelTimer])
        #expect(lifecycle.isDragging)
        #expect(lifecycle.handle(.cursorExited) == [])
        #expect(lifecycle.handle(.cursorEntered) == [])
    }

    @Test("a drag that the destination accepts closes the thumbnail at once")
    func acceptedDragCloses() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.dragEnded(accepted: true, cursorInside: false)) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
        #expect(!lifecycle.isDragging)
    }

    @Test("a drag that nobody accepts leaves the thumbnail and starts a full countdown")
    func rejectedDragRestarts() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.dragEnded(accepted: false, cursorInside: false)) == [.startTimer])
        #expect(lifecycle.phase == .visible)
        #expect(!lifecycle.isDragging)
        #expect(!lifecycle.isHovering)
    }

    @Test("a drag that nobody accepts, ending over the thumbnail, keeps the countdown paused")
    func rejectedDragEndingOverTheThumbnail() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.dragEnded(accepted: false, cursorInside: true)) == [])
        #expect(lifecycle.isHovering)
        #expect(lifecycle.handle(.cursorExited) == [.startTimer])
    }

    @Test("the close button slides the thumbnail out at once")
    func closeButton() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.closeClicked) == [.cancelTimer, .slideOut])
        #expect(lifecycle.phase == .closing)
        #expect(lifecycle.handle(.slideOutFinished) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("the pin button hands the thumbnail to a pin at once, with no slide-out")
    func pinButton() {
        var lifecycle = shown(cursorInside: true)
        #expect(lifecycle.handle(.pinClicked) == [.cancelTimer, .handOffToPin, .closeNow])
        #expect(lifecycle.phase == .hidden)
        // Nothing of the thumbnail is left to act: a late countdown changes nothing.
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.handle(.slideOutFinished) == [])
    }

    @Test("a thumbnail that was pinned leaves nothing behind for the next one")
    func pinButtonLeavesNothingBehind() {
        var lifecycle = shown()
        _ = lifecycle.handle(.pinClicked)
        #expect(lifecycle.handle(.shotStaged) == [.showStaged])
        #expect(lifecycle.handle(.appeared(cursorInside: false)) == [.startTimer])
        #expect(lifecycle.phase == .visible)
    }

    @Test("a drag holds the thumbnail: a click on the pin button during it does nothing")
    func pinButtonDuringDrag() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.pinClicked) == [])
        #expect(lifecycle.phase == .visible)
        #expect(lifecycle.isDragging)
    }

    @Test("the end of an old slide-out does not close the thumbnail that replaced it")
    func staleSlideOutFinished() {
        var lifecycle = shown()
        _ = lifecycle.handle(.timerFired)
        _ = lifecycle.handle(.shotStaged)
        _ = lifecycle.handle(.appeared(cursorInside: false))
        #expect(lifecycle.handle(.slideOutFinished) == [])
        #expect(lifecycle.phase == .visible)
    }

    @Test("a sliding thumbnail cannot be called back by the cursor")
    func slideOutIsNotInterrupted() {
        var lifecycle = shown()
        _ = lifecycle.handle(.timerFired)
        #expect(lifecycle.handle(.cursorEntered) == [])
        #expect(lifecycle.handle(.dragBegan) == [])
        #expect(lifecycle.handle(.closeClicked) == [])
        #expect(lifecycle.handle(.pinClicked) == [])
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.phase == .closing)
    }

    @Test("a new screenshot replaces the thumbnail on screen at once")
    func newShotReplaces() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.shotStaged) == [.cancelTimer, .closeNow, .showStaged])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a new screenshot is shown straight away when nothing is on screen")
    func newShotWithNothingOnScreen() {
        var lifecycle = ThumbnailLifecycle()
        #expect(lifecycle.handle(.shotStaged) == [.showStaged])
    }

    @Test("a new screenshot replaces a thumbnail that is sliding out")
    func newShotWhileSliding() {
        var lifecycle = shown()
        _ = lifecycle.handle(.timerFired)
        #expect(lifecycle.handle(.shotStaged) == [.closeNow, .showStaged])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a new screenshot waits for a drag, then follows an accepted drop")
    func newShotDuringDragThenAccepted() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.shotStaged) == [])
        #expect(lifecycle.phase == .visible)
        #expect(
            lifecycle.handle(.dragEnded(accepted: true, cursorInside: false))
                == [.closeNow, .showStaged])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a new screenshot waits for a drag, then replaces the thumbnail nobody accepted")
    func newShotDuringDragThenRejected() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.shotStaged)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: true))
                == [.closeNow, .showStaged])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("several screenshots during one drag ask for one new thumbnail")
    func severalShotsDuringDrag() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.shotStaged)
        _ = lifecycle.handle(.shotStaged)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: false))
                == [.closeNow, .showStaged])
        #expect(lifecycle.handle(.shotStaged) == [.showStaged])
    }

    @Test("a screenshot staged before the drag ended is not remembered for the next drag")
    func stagedShotIsUsedUp() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.shotStaged)
        _ = lifecycle.handle(.dragEnded(accepted: false, cursorInside: false))
        _ = lifecycle.handle(.appeared(cursorInside: true))
        _ = lifecycle.handle(.dragBegan)
        #expect(lifecycle.handle(.dragEnded(accepted: false, cursorInside: true)) == [])
        #expect(lifecycle.phase == .visible)
    }

    @Test("a change of the displays closes the thumbnail at once")
    func displaysChanged() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.displaysChanged) == [.cancelTimer, .closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a change of the displays closes a sliding thumbnail at once")
    func displaysChangedWhileSliding() {
        var lifecycle = shown()
        _ = lifecycle.handle(.timerFired)
        #expect(lifecycle.handle(.displaysChanged) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a change of the displays during a drag closes the thumbnail after the drag")
    func displaysChangedDuringDrag() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.displaysChanged) == [])
        #expect(lifecycle.phase == .visible)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: true)) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a change of the displays during a drag still lets a waiting screenshot through")
    func displaysChangedDuringDragWithAWaitingShot() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.displaysChanged)
        _ = lifecycle.handle(.shotStaged)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: false))
                == [.closeNow, .showStaged])
    }

    @Test("a request to dismiss closes the thumbnail at once, without the slide-out")
    func dismissRequested() {
        var lifecycle = shown()
        #expect(lifecycle.handle(.dismissRequested) == [.cancelTimer, .closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a request to dismiss closes a sliding thumbnail at once")
    func dismissRequestedWhileSliding() {
        var lifecycle = shown()
        _ = lifecycle.handle(.timerFired)
        #expect(lifecycle.handle(.dismissRequested) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a request to dismiss during a drag closes the thumbnail after the drag")
    func dismissRequestedDuringDrag() {
        var lifecycle = dragged()
        #expect(lifecycle.handle(.dismissRequested) == [])
        #expect(lifecycle.phase == .visible)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: true)) == [.closeNow])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a request to dismiss with nothing on screen does nothing")
    func dismissRequestedWhileHidden() {
        var lifecycle = ThumbnailLifecycle()
        #expect(lifecycle.handle(.dismissRequested) == [])
        #expect(lifecycle.phase == .hidden)
    }

    @Test("a thumbnail that comes after a request to dismiss is an ordinary one")
    func dismissRequestedLeavesNothingBehind() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.dismissRequested)
        _ = lifecycle.handle(.dragEnded(accepted: false, cursorInside: false))

        _ = lifecycle.handle(.appeared(cursorInside: false))
        _ = lifecycle.handle(.dragBegan)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: false)) == [.startTimer])
        #expect(lifecycle.phase == .visible)
    }

    @Test("what a replaced thumbnail left behind does not touch the next one")
    func nothingLeftBehindAfterAReplacement() {
        var lifecycle = dragged()
        _ = lifecycle.handle(.shotStaged)
        _ = lifecycle.handle(.displaysChanged)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: false))
                == [.closeNow, .showStaged])

        // The replacement is an ordinary thumbnail: a drag that nobody accepts leaves it there.
        _ = lifecycle.handle(.appeared(cursorInside: false))
        _ = lifecycle.handle(.dragBegan)
        #expect(
            lifecycle.handle(.dragEnded(accepted: false, cursorInside: false)) == [.startTimer])
        #expect(lifecycle.phase == .visible)
    }

    @Test("with nothing on screen, everything but a new screenshot is ignored")
    func ignoredWhileHidden() {
        var lifecycle = ThumbnailLifecycle()
        #expect(lifecycle.handle(.cursorEntered) == [])
        #expect(lifecycle.handle(.cursorExited) == [])
        #expect(lifecycle.handle(.dragBegan) == [])
        #expect(lifecycle.handle(.dragEnded(accepted: true, cursorInside: false)) == [])
        #expect(lifecycle.handle(.timerFired) == [])
        #expect(lifecycle.handle(.closeClicked) == [])
        #expect(lifecycle.handle(.pinClicked) == [])
        #expect(lifecycle.handle(.slideOutFinished) == [])
        #expect(lifecycle.handle(.displaysChanged) == [])
        #expect(lifecycle.phase == .hidden)
    }
}
