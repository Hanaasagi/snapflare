import Combine
import Foundation

/// Which card is up while the pointer goes over the badges of the QR codes (F-019, M11.3), and
/// when it comes and goes. The overlay tells it what the pointer does; it tells the overlay which
/// code has the card, and which one the pointer is on, and the overlay draws that.
///
/// The card comes up a moment after the pointer is on a badge, so that a pointer that only goes
/// across a badge does not make one flash; but when a card is up already, the card of the next
/// badge replaces it at once. It goes a moment after the pointer has left both the badge and the
/// card, so that the pointer can cross the gap between them. A press on a badge keeps its card up
/// until another press on the badge, or until it is dismissed (`dismiss()`): that is also what
/// VoiceOver does, which has no pointer to hover with.
@MainActor
final class QRCodeHover: ObservableObject {
    /// How long the pointer is on a badge before its card comes up.
    static let showDelay: TimeInterval = 0.15
    /// How long the pointer is away from the badge and the card before the card goes.
    static let hideDelay: TimeInterval = 0.3

    /// The code, by its place in reading order, whose card is up.
    @Published private(set) var shown: Int?
    /// The code whose badge the pointer is on.
    @Published private(set) var hovered: Int?
    /// Whether the card stays up whatever the pointer does: a press put it so.
    @Published private(set) var isPinned = false

    /// Sends after each change of what is published, when the change is made.
    let changed = PassthroughSubject<Void, Never>()

    private let scheduler: any Scheduler
    private var pending: ScheduledWork?
    private var isOnCard = false

    init(scheduler: any Scheduler = MainScheduler()) {
        self.scheduler = scheduler
    }

    /// The code that has the outline round it: the one the pointer is on, else the one that has
    /// the card. A card that was kept is about its own code, and the outline stays on that one
    /// while the pointer goes over the badges of the others. (PARKED, outline round the code under
    /// the pointer: nothing draws the outline now, see `QRCodeOutlineView`.)
    var outlined: Int? { isPinned ? shown : (hovered ?? shown) }

    // MARK: What the pointer does

    func badgeEntered(_ index: Int) {
        changing {
            cancelPending()
            hovered = index
            // A card that was kept stays where it is: the next press on a badge moves it.
            if isPinned { return }
            if shown != nil {
                // A card is up: this badge's card takes its place at once.
                show(index, pinned: false)
            } else {
                pending = scheduler.schedule(after: Self.showDelay) { [weak self] in
                    guard let self else { return }
                    self.changing {
                        self.pending = nil
                        self.show(index, pinned: false)
                    }
                }
            }
        }
    }

    func badgeExited(_ index: Int) {
        changing {
            if hovered == index { hovered = nil }
            scheduleHide()
        }
    }

    func cardEntered() {
        isOnCard = true
        cancelPending()
    }

    func cardExited() {
        isOnCard = false
        scheduleHide()
    }

    /// A press on the card: it stays up, as it does after a press on its badge, whatever the
    /// pointer does next, and whatever becomes of the room it is in: it is not taken down by a
    /// card that grew from under the pointer. A press on a card that is not up is nothing.
    func cardPressed() {
        changing {
            guard shown != nil else { return }
            cancelPending()
            isPinned = true
        }
    }

    /// A press on a badge: its card stays up, or, when it stayed already, goes.
    func badgePressed(_ index: Int) {
        changing {
            cancelPending()
            if shown == index, isPinned {
                hide()
            } else {
                show(index, pinned: true)
            }
        }
    }

    /// The card goes, now, whether it was kept or not.
    func dismiss() {
        changing {
            cancelPending()
            hovered = nil
            hide()
        }
    }

    /// The codes of the picture are now `count`: a card or a badge that belonged to one that is
    /// not there any more is gone.
    func codesChanged(count: Int) {
        changing {
            if let shown, shown >= count {
                cancelPending()
                hide()
            }
            if let hovered, hovered >= count { self.hovered = nil }
        }
    }

    // MARK: Showing and hiding

    private func show(_ index: Int, pinned: Bool) {
        shown = index
        isPinned = pinned
    }

    private func hide() {
        shown = nil
        isPinned = false
        isOnCard = false
    }

    private func scheduleHide() {
        guard !isPinned else { return }
        cancelPending()
        pending = scheduler.schedule(after: Self.hideDelay) { [weak self] in
            guard let self else { return }
            self.changing {
                self.pending = nil
                // The pointer came back to the card or to a badge while the time ran.
                if !self.isOnCard && self.hovered == nil { self.hide() }
            }
        }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    /// Runs `change`, and tells that something changed when it did.
    private func changing(_ change: () -> Void) {
        let before = Snapshot(shown: shown, hovered: hovered, isPinned: isPinned)
        change()
        if before != Snapshot(shown: shown, hovered: hovered, isPinned: isPinned) {
            changed.send()
        }
    }

    private struct Snapshot: Equatable {
        let shown: Int?
        let hovered: Int?
        let isPinned: Bool
    }
}
