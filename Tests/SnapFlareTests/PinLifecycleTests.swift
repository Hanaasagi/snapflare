import Testing

@testable import SnapFlare

/// A lifecycle to send events to.
private struct Driver {
    var lifecycle = PinLifecycle()

    /// Sends the events one after the other, and returns what the last one asked for.
    @discardableResult
    mutating func send(_ events: PinLifecycle.Event...) -> [PinLifecycle.Effect] {
        var effects: [PinLifecycle.Effect] = []
        for event in events {
            effects = lifecycle.handle(event)
        }
        return effects
    }
}

@Suite("PinLifecycle")
struct PinLifecycleTests {

    @Test("a new pin is on screen, counts, and has nothing to do")
    func initialState() {
        let lifecycle = PinLifecycle()
        #expect(lifecycle.phase == .visible)
        #expect(!lifecycle.isDraggingOut)
        #expect(lifecycle.isCounted)
    }

    // MARK: Dragging out

    @Test("a drag out fades the pin to a source while it lasts")
    func dragOutFadesTheSource() {
        var test = Driver()
        #expect(test.send(.dragOutBegan) == [.fadeSource(true)])
        #expect(test.lifecycle.isDraggingOut)
        #expect(test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false)])
        #expect(!test.lifecycle.isDraggingOut)
    }

    @Test("a drop that was accepted brings the badge, and the pin stays")
    func acceptedDropBringsTheBadge() {
        var test = Driver()
        test.send(.dragOutBegan)
        #expect(
            test.send(.dragOutEnded(accepted: true)) == [.fadeSource(false), .showDropBadge])
        #expect(test.lifecycle.phase == .visible)
        #expect(test.lifecycle.isCounted)
    }

    @Test("a pin can be dragged out again and again, accepted or not")
    func manyDragsOut() {
        var test = Driver()
        for round in 0..<5 {
            let accepted = round % 2 == 0
            #expect(test.send(.dragOutBegan) == [.fadeSource(true)])
            let expected: [PinLifecycle.Effect] =
                accepted ? [.fadeSource(false), .showDropBadge] : [.fadeSource(false)]
            #expect(test.send(.dragOutEnded(accepted: accepted)) == expected)
            #expect(test.lifecycle.phase == .visible)
        }
    }

    @Test("a drag out that did not begin cannot end, and one cannot begin twice")
    func dragOutOnlyInOrder() {
        var test = Driver()
        #expect(test.send(.dragOutEnded(accepted: true)) == [])
        test.send(.dragOutBegan)
        #expect(test.send(.dragOutBegan) == [])
        #expect(test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false)])
        #expect(test.send(.dragOutEnded(accepted: false)) == [])
    }

    // MARK: Selection sessions

    @Test("a selection session hides the pin at once, and the end brings it back")
    func selectionSession() {
        var test = Driver()
        #expect(test.send(.selectionBegan) == [.hide])
        #expect(test.lifecycle.phase == .hidden)
        #expect(test.lifecycle.isCounted)
        #expect(test.send(.selectionEnded) == [.reveal])
        #expect(test.lifecycle.phase == .visible)
    }

    @Test("a session that ends without having begun, or begins twice, changes nothing")
    func selectionSessionOnlyInOrder() {
        var test = Driver()
        #expect(test.send(.selectionEnded) == [])
        test.send(.selectionBegan)
        #expect(test.send(.selectionBegan) == [])
        #expect(test.send(.selectionEnded) == [.reveal])
    }

    @Test("a hidden pin cannot be dragged out")
    func hiddenPinIsNotDragged() {
        var test = Driver()
        test.send(.selectionBegan)
        #expect(test.send(.dragOutBegan) == [])
        #expect(!test.lifecycle.isDraggingOut)
    }

    @Test("a session that begins during a drag out hides the pin when the drag has ended")
    func selectionDuringADragWaits() {
        var test = Driver()
        test.send(.dragOutBegan)
        #expect(test.send(.selectionBegan) == [])
        #expect(test.lifecycle.phase == .visible)
        #expect(
            test.send(.dragOutEnded(accepted: true))
                == [.fadeSource(false), .showDropBadge, .hide])
        #expect(test.lifecycle.phase == .hidden)
        #expect(test.send(.selectionEnded) == [.reveal])
    }

    @Test("a session that begins and ends during a drag out never hides the pin")
    func selectionThatIsOverBeforeTheDragEnds() {
        var test = Driver()
        test.send(.dragOutBegan)
        test.send(.selectionBegan)
        #expect(test.send(.selectionEnded) == [])
        #expect(test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false)])
        #expect(test.lifecycle.phase == .visible)
    }

    // MARK: Displays

    @Test("a change of displays moves the pin back on screen at once")
    func displaysChanged() {
        var test = Driver()
        #expect(test.send(.displaysChanged) == [.relocate])
        // Also while it is hidden, so that it is in the right place when it comes back.
        test.send(.selectionBegan)
        #expect(test.send(.displaysChanged) == [.relocate])
    }

    @Test("a change of displays during a drag out is dealt with when the drag has ended")
    func displaysChangedDuringADrag() {
        var test = Driver()
        test.send(.dragOutBegan)
        #expect(test.send(.displaysChanged) == [])
        #expect(test.send(.displaysChanged) == [])
        #expect(test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false), .relocate])
        // Once only.
        test.send(.dragOutBegan)
        #expect(test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false)])
    }

    @Test("a hide and a move waiting for a drag out both happen, the hide first")
    func hideAndRelocateWait() {
        var test = Driver()
        test.send(.dragOutBegan)
        test.send(.selectionBegan)
        test.send(.displaysChanged)
        #expect(
            test.send(.dragOutEnded(accepted: false)) == [.fadeSource(false), .hide, .relocate])
    }

    // MARK: Unpinning

    @Test("unpinning closes the pin, which then no longer counts")
    func unpin() {
        var test = Driver()
        #expect(test.send(.unpinRequested) == [.close])
        #expect(test.lifecycle.phase == .closing)
        #expect(!test.lifecycle.isCounted)
        #expect(test.send(.closeFinished) == [])
        #expect(test.lifecycle.phase == .closed)
        #expect(!test.lifecycle.isCounted)
    }

    @Test("a pin that is closing ignores everything but the end of its animation")
    func closingPinIgnoresEvents() {
        var test = Driver()
        test.send(.unpinRequested)
        #expect(test.send(.unpinRequested) == [])
        #expect(test.send(.selectionBegan) == [])
        #expect(test.send(.selectionEnded) == [])
        #expect(test.send(.displaysChanged) == [])
        #expect(test.send(.dragOutBegan) == [])
        #expect(test.lifecycle.phase == .closing)
        test.send(.closeFinished)
        #expect(test.send(.unpinRequested) == [])
        #expect(test.send(.displaysChanged) == [])
        #expect(test.lifecycle.phase == .closed)
    }

    @Test("unpinning a hidden pin closes it as well")
    func unpinWhileHidden() {
        var test = Driver()
        test.send(.selectionBegan)
        #expect(test.send(.unpinRequested) == [.close])
    }

    @Test("unpinning during a drag out waits for it, and then only closes")
    func unpinDuringADragWaits() {
        var test = Driver()
        test.send(.dragOutBegan)
        #expect(test.send(.unpinRequested) == [])
        #expect(test.lifecycle.phase == .visible)
        #expect(test.lifecycle.isCounted)
        test.send(.selectionBegan)
        test.send(.displaysChanged)
        #expect(test.send(.dragOutEnded(accepted: true)) == [.close])
        #expect(test.lifecycle.phase == .closing)
    }
}
