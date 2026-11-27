import Testing

@testable import SnapFlare

@Suite("PinRoster")
struct PinRosterTests {
    @Test("pins are numbered in the order they come, and a number is never used twice")
    func idsAreUnique() {
        var roster = PinRoster()
        let first = roster.add()
        let second = roster.add()
        roster.remove(first)
        let third = roster.add()
        #expect(Set([first, second, third]).count == 3)
        #expect(roster.ids == [second, third])
    }

    @Test("the count is what the menu shows: pins that are on the way out do not count")
    func countExcludesClosingPins() {
        var roster = PinRoster()
        let ids = [roster.add(), roster.add(), roster.add()]
        #expect(roster.count == 3)

        _ = roster.send(.unpinRequested, to: ids[0])
        #expect(roster.count == 2)
        _ = roster.send(.closeFinished, to: ids[0])
        #expect(roster.count == 2)
        roster.remove(ids[0])
        #expect(roster.count == 2)

        // A hidden pin and a pin being dragged out are still pins.
        _ = roster.send(.selectionBegan, to: ids[1])
        _ = roster.send(.dragOutBegan, to: ids[2])
        #expect(roster.count == 2)
    }

    @Test("an event for a pin the roster does not know does nothing")
    func unknownPin() {
        var roster = PinRoster()
        let id = roster.add()
        roster.remove(id)
        #expect(roster.send(.unpinRequested, to: id) == [])
        #expect(roster.lifecycle(of: id) == nil)
        #expect(roster.count == 0)
    }

    @Test("a broadcast tells every pin, in the order they came, and reports what each has to do")
    func broadcast() {
        var roster = PinRoster()
        let ids = [roster.add(), roster.add(), roster.add()]
        // The middle pin is being dragged out, so it can only wait; the last one is gone.
        _ = roster.send(.dragOutBegan, to: ids[1])
        _ = roster.send(.unpinRequested, to: ids[2])

        let results = roster.broadcast(.selectionBegan)
        #expect(results.map(\.id) == [ids[0]])
        #expect(results.first?.effects == [.hide])
        #expect(roster.lifecycle(of: ids[0])?.phase == .hidden)
        #expect(roster.lifecycle(of: ids[1])?.phase == .visible)
    }

    @Test("unpin all closes the pins, and a pin being dragged out closes when its drag ends")
    func unpinAll() {
        var roster = PinRoster()
        let ids = [roster.add(), roster.add(), roster.add()]
        _ = roster.send(.dragOutBegan, to: ids[1])
        #expect(roster.count == 3)

        let results = roster.broadcast(.unpinRequested)
        #expect(results.map(\.id) == [ids[0], ids[2]])
        #expect(results.allSatisfy { $0.effects == [.close] })
        #expect(roster.count == 1)

        #expect(roster.send(.dragOutEnded(accepted: true), to: ids[1]) == [.close])
        #expect(roster.count == 0)
    }
}
