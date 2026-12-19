import Foundation

/// The four states of the card of the permission guide, and what moves it from one to the next
/// (F-017). The card starts at A and says to turn the switch on; the user who does not find
/// the app in the list is sent to the drag (B) or to the plus button (C), by the system; and
/// whoever gets the permission, in whatever way, ends at D, which says to reopen the app.
struct PermissionGuideModel: Equatable {
    enum Step: Equatable {
        /// A: turn on the switch of SnapFlare in the list. Where the card starts.
        case turnOn
        /// B: drag SnapFlare into the list. Only on a macOS that takes it.
        case drag
        /// C: click the plus button below the list, and choose SnapFlare.
        case clickPlus
        /// D: the permission is there; reopen SnapFlare to use it.
        case allowed
    }

    private(set) var step: Step = .turnOn
    let version: PermissionGuideVersion

    init(version: PermissionGuideVersion) {
        self.version = version
    }

    /// The user says that SnapFlare is not in the list. From A only: it is where that is said.
    mutating func userFoundNothing() {
        guard step == .turnOn else { return }
        step = version.offersDrag ? .drag : .clickPlus
    }

    /// The permission is there: a fresh process of the app read it (`granted`), or the user said
    /// so. The card does not go back from D, and a reading that says there is none changes
    /// nothing: a drop into the list that did not turn the switch on is not an allowance.
    mutating func permissionReading(granted: Bool) {
        guard granted else { return }
        step = .allowed
    }

    /// The user says that the switch is on, before anything read it.
    mutating func userTurnedItOn() {
        step = .allowed
    }

    /// The guide is begun again while the card is up: the card goes back to A.
    mutating func startOver() {
        step = .turnOn
    }

    /// Whether the guide still waits for the permission, which is when it asks for it.
    var isWaiting: Bool { step != .allowed }
}
