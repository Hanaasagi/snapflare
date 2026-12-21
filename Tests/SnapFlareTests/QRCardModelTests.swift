import Testing

@testable import SnapFlare

/// What the card of a code keeps while it is up (F-019, M11.3).
@MainActor
@Suite("QRCardModel")
struct QRCardModelTests {
    @Test("a new card is folded, with nothing copied")
    func startsFolded() {
        let model = QRCardModel(scheduler: ManualScheduler())

        #expect(!model.isExpanded)
        #expect(!model.didCopy)
    }

    @Test("a card has all the room there is until it is told how much it has")
    func startsWithAllTheRoom() {
        let model = QRCardModel(scheduler: ManualScheduler())

        #expect(model.availableHeight == .infinity)
        model.availableHeight = 150
        #expect(model.availableHeight == 150)
    }

    @Test("Show All and Show Less turn the card over")
    func toggle() {
        let model = QRCardModel(scheduler: ManualScheduler())

        model.toggleExpanded()
        #expect(model.isExpanded)
        model.toggleExpanded()
        #expect(!model.isExpanded)
    }

    @Test("Copy says so for a moment, 1.6 seconds, and goes back")
    func copiedForAMoment() {
        let clock = ManualScheduler()
        let model = QRCardModel(scheduler: clock)

        model.copied()
        #expect(model.didCopy)
        clock.advance(by: 1.59)
        #expect(model.didCopy)
        clock.advance(by: 0.02)

        #expect(!model.didCopy)
        #expect(clock.pending == 0)
    }

    @Test("copying again starts the moment over")
    func copyingAgain() {
        let clock = ManualScheduler()
        let model = QRCardModel(scheduler: clock)
        model.copied()
        clock.advance(by: 1.0)

        model.copied()
        clock.advance(by: 1.0)
        #expect(model.didCopy)
        clock.advance(by: QRCardModel.copiedDuration - 1.0 + 0.01)

        #expect(!model.didCopy)
    }
}
