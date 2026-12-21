import Combine
import Foundation
import Testing

@testable import SnapFlare

/// Which card is up while the pointer goes over the badges of the QR codes, and when it comes and
/// goes (F-019, M11.3), with a clock that is moved by hand.
@MainActor
@Suite("QRCodeHover")
struct QRCodeHoverTests {
    private func make() -> (hover: QRCodeHover, clock: ManualScheduler) {
        let clock = ManualScheduler()
        return (QRCodeHover(scheduler: clock), clock)
    }

    private let afterShow = QRCodeHover.showDelay + 0.01
    private let afterHide = QRCodeHover.hideDelay + 0.01

    @Test("the card of a badge comes up when the pointer has stayed on it for a moment")
    func cardComesAfterTheDelay() {
        let (hover, clock) = make()

        hover.badgeEntered(0)
        #expect(hover.hovered == 0)
        #expect(hover.shown == nil)
        // What the parked outline would be round is the code at once; the card is not.
        #expect(hover.outlined == 0)
        clock.advance(by: QRCodeHover.showDelay - 0.01)
        #expect(hover.shown == nil)
        clock.advance(by: 0.02)

        #expect(hover.shown == 0)
        #expect(!hover.isPinned)
        #expect(hover.outlined == 0)
    }

    @Test("a pointer that only crosses a badge brings no card")
    func crossingBringsNoCard() {
        let (hover, clock) = make()

        hover.badgeEntered(0)
        clock.advance(by: 0.05)
        hover.badgeExited(0)
        clock.advance(by: 2)

        #expect(hover.shown == nil)
        #expect(hover.hovered == nil)
        #expect(clock.pending == 0)
    }

    @Test("a card goes a moment after the pointer has left the badge")
    func cardGoesAfterTheDelay() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)

        hover.badgeExited(0)
        #expect(hover.hovered == nil)
        // What the parked outline would be round stays the code that the card is of.
        #expect(hover.outlined == 0)
        clock.advance(by: QRCodeHover.hideDelay - 0.01)
        #expect(hover.shown == 0)
        clock.advance(by: 0.02)

        #expect(hover.shown == nil)
        #expect(hover.outlined == nil)
    }

    @Test("the moments are those of the specification: 0.15 seconds to come, 0.3 to go")
    func momentsAreThoseOfTheSpecification() {
        let (hover, clock) = make()

        hover.badgeEntered(0)
        clock.advance(by: 0.14)
        #expect(hover.shown == nil)
        clock.advance(by: 0.02)
        #expect(hover.shown == 0)

        hover.badgeExited(0)
        clock.advance(by: 0.29)
        #expect(hover.shown == 0)
        clock.advance(by: 0.02)
        #expect(hover.shown == nil)
    }

    @Test("the pointer on the card keeps it, and leaving it takes it down after the same moment")
    func pointerOnTheCard() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeExited(0)

        // The gap between the badge and the card is crossed in less than the moment.
        clock.advance(by: 0.1)
        hover.cardEntered()
        // What was to take the card down is taken back.
        #expect(clock.pending == 0)
        clock.advance(by: 5)
        #expect(hover.shown == 0)

        hover.cardExited()
        clock.advance(by: QRCodeHover.hideDelay - 0.01)
        #expect(hover.shown == 0)
        clock.advance(by: 0.02)
        #expect(hover.shown == nil)
    }

    @Test("coming back to the badge before the moment is up keeps the card")
    func comingBack() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeExited(0)
        clock.advance(by: 0.1)

        hover.badgeEntered(0)
        clock.advance(by: 5)

        #expect(hover.shown == 0)
        #expect(hover.hovered == 0)
        #expect(clock.pending == 0)
    }

    @Test(
        "news that the pointer has left a badge, late, does not take the card of the one it is on")
    func lateExitOfTheOldBadge() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeEntered(1)
        // The pointer is on the second badge; the first one tells only now that it was left.
        hover.badgeExited(0)

        clock.advance(by: 5)

        #expect(hover.hovered == 1)
        #expect(hover.shown == 1)
    }

    @Test("news that a badge was left, late, does not take down a card that the pointer is on")
    func lateExitWhileOnTheCard() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeExited(0)
        hover.cardEntered()
        hover.badgeExited(0)

        clock.advance(by: 5)

        #expect(hover.shown == 0)
    }

    @Test("another badge takes the card over at once, with no delay")
    func anotherBadgeReplacesAtOnce() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeExited(0)

        hover.badgeEntered(1)

        #expect(hover.shown == 1)
        #expect(hover.hovered == 1)
        // What was to take the card of the first down is not to take that of the second.
        clock.advance(by: 5)
        #expect(hover.shown == 1)
    }

    @Test(
        "the pointer that goes from a badge to another before the first has its card has the second"
    )
    func twoBadgesInARow() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: 0.05)
        hover.badgeExited(0)
        hover.badgeEntered(1)

        clock.advance(by: afterShow)

        #expect(hover.shown == 1)
    }

    @Test("a press keeps the card up whatever the pointer does, and the next press takes it down")
    func pressKeepsTheCard() {
        let (hover, clock) = make()

        hover.badgePressed(0)
        #expect(hover.shown == 0)
        #expect(hover.isPinned)

        hover.badgeEntered(0)
        hover.badgeExited(0)
        hover.cardEntered()
        hover.cardExited()
        clock.advance(by: 10)
        #expect(hover.shown == 0)
        #expect(hover.isPinned)

        hover.badgePressed(0)
        #expect(hover.shown == nil)
        #expect(!hover.isPinned)
    }

    @Test("a press on a badge when the card of another is kept moves the card")
    func pressOnAnother() {
        let (hover, _) = make()
        hover.badgePressed(0)

        hover.badgePressed(2)

        #expect(hover.shown == 2)
        #expect(hover.isPinned)
    }

    @Test("a press on the badge of a card that is up only from hovering keeps it")
    func pressKeepsAHoveredCard() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        #expect(!hover.isPinned)

        hover.badgePressed(0)

        #expect(hover.shown == 0)
        #expect(hover.isPinned)
    }

    @Test("a press on a card that is up only from hovering keeps it, as one on its badge does")
    func pressOnTheCardKeepsIt() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.cardEntered()
        #expect(!hover.isPinned)

        hover.cardPressed()

        #expect(hover.shown == 0)
        #expect(hover.isPinned)
        // The pointer going away, or the card moving from under it, does not take it down.
        hover.cardExited()
        hover.badgeExited(0)
        clock.advance(by: 5)
        #expect(hover.shown == 0)
        #expect(hover.isPinned)
    }

    @Test("a press on the card stops the card that was about to go")
    func pressStopsTheGoing() {
        let (hover, clock) = make()
        hover.badgeEntered(0)
        clock.advance(by: afterShow)
        hover.badgeExited(0)
        #expect(clock.pending == 1)

        hover.cardPressed()
        clock.advance(by: 5)

        #expect(hover.shown == 0)
        #expect(clock.pending == 0)
    }

    @Test("a press on the card when none is up is nothing")
    func pressOnTheCardWithNoCard() {
        let (hover, clock) = make()
        var told = 0
        let subscription = hover.changed.sink { told += 1 }
        defer { subscription.cancel() }

        hover.cardPressed()
        // A card that was about to come is not brought up by a press on a card that is not there.
        hover.badgeEntered(0)
        hover.cardPressed()
        #expect(hover.shown == nil)
        #expect(!hover.isPinned)
        clock.advance(by: afterShow)
        #expect(hover.shown == 0)
        #expect(!hover.isPinned)
        #expect(told == 2)
    }

    @Test("a press on the card of a card that is kept already changes nothing and tells nothing")
    func pressOnAKeptCard() {
        let (hover, _) = make()
        hover.badgePressed(1)
        var told = 0
        let subscription = hover.changed.sink { told += 1 }
        defer { subscription.cancel() }

        hover.cardPressed()

        #expect(hover.shown == 1)
        #expect(hover.isPinned)
        #expect(told == 0)
    }

    @Test("a hovered badge while a card is kept does not move it")
    func hoverDoesNotMoveAKeptCard() {
        let (hover, clock) = make()
        hover.badgePressed(0)

        hover.badgeEntered(1)
        clock.advance(by: 1)

        // The card is still the one that was kept, and so is the outline: the pointer is on the
        // badge of another code, which is told by that badge alone.
        #expect(hover.shown == 0)
        #expect(hover.isPinned)
        #expect(hover.hovered == 1)
        #expect(hover.outlined == 0)
    }

    @Test("dismissing takes the card down at once, kept or not")
    func dismiss() {
        let (hover, clock) = make()
        hover.badgePressed(1)
        hover.badgeEntered(1)

        hover.dismiss()

        #expect(hover.shown == nil)
        #expect(hover.hovered == nil)
        #expect(!hover.isPinned)
        clock.advance(by: 5)
        #expect(hover.shown == nil)
    }

    @Test("dismissing stops a card that was about to come")
    func dismissStopsWhatWasComing() {
        let (hover, clock) = make()
        hover.badgeEntered(0)

        hover.dismiss()
        clock.advance(by: 5)

        #expect(hover.shown == nil)
        #expect(clock.pending == 0)
    }

    @Test("a code that is gone takes its card and its outline with it")
    func codesChanged() {
        let (hover, clock) = make()
        hover.badgeEntered(2)
        clock.advance(by: afterShow)
        #expect(hover.shown == 2)

        hover.codesChanged(count: 3)
        #expect(hover.shown == 2)
        #expect(hover.hovered == 2)

        hover.codesChanged(count: 2)
        #expect(hover.shown == nil)
        #expect(hover.hovered == nil)
        #expect(!hover.isPinned)
    }

    @Test("a kept card goes with its code too")
    func keptCardGoes() {
        let (hover, _) = make()
        hover.badgePressed(1)

        hover.codesChanged(count: 1)

        #expect(hover.shown == nil)
        #expect(!hover.isPinned)
    }

    @Test("it tells of each change that is made, and of no other")
    func changesAreToldOnce() {
        let (hover, clock) = make()
        var told = 0
        let subscription = hover.changed.sink { told += 1 }
        defer { subscription.cancel() }

        hover.badgeEntered(0)
        #expect(told == 1)
        // The same thing again is no change.
        hover.badgeEntered(0)
        #expect(told == 1)
        clock.advance(by: afterShow)
        #expect(told == 2)
        hover.badgeExited(0)
        #expect(told == 3)
        clock.advance(by: afterHide)
        #expect(told == 4)
        hover.dismiss()
        #expect(told == 4)
        hover.codesChanged(count: 0)
        #expect(told == 4)
    }
}
