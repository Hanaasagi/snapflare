import Testing

@testable import SnapFlare

/// What the card of a code keeps while it is up (F-019, M11.3).
@MainActor
@Suite("QRCardModel")
struct QRCardModelTests {
    @Test("a new card is folded")
    func startsFolded() {
        let model = QRCardModel()

        #expect(!model.isExpanded)
    }

    @Test("a card has all the room there is until it is told how much it has")
    func startsWithAllTheRoom() {
        let model = QRCardModel()

        #expect(model.availableHeight == .infinity)
        model.availableHeight = 150
        #expect(model.availableHeight == 150)
    }

    @Test("Show All and Show Less turn the card over")
    func toggle() {
        let model = QRCardModel()

        model.toggleExpanded()
        #expect(model.isExpanded)
        model.toggleExpanded()
        #expect(!model.isExpanded)
    }
}
