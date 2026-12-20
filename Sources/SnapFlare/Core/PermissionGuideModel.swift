import Foundation

/// The three states of the card of the permission guide, and what moves it from one to the next
/// (F-017). The card starts at A and says to turn the switch on; the user who does not find the
/// app in the list is sent to the drag (B) or to the plus button (C), by the system.
///
/// There is no state for the permission being there. That ends the guide
/// (`PermissionGuideController`), and what is left to say, that the app has to be opened again
/// before it can capture, macOS says itself, in an alert of its own, as soon as the switch is on:
/// a card of ours beside that alert would be a second question about the same thing.
struct PermissionGuideModel: Equatable {
    enum Step: Equatable {
        /// A: turn on the switch of SnapFlare in the list. Where the card starts.
        case turnOn
        /// B: drag SnapFlare into the list. Only on a macOS that takes it.
        case drag
        /// C: click the plus button below the list, and choose SnapFlare.
        case clickPlus
    }

    private(set) var step: Step = .turnOn
    let version: PermissionGuideVersion

    init(version: PermissionGuideVersion) {
        self.version = version
    }

    /// The user says that SnapFlare is not in the list: the card goes from A to B or to C, as the
    /// version says. It is said on A, the link is on no other card, and said again it changes
    /// nothing: B stays B and C stays C, for the version is the same.
    mutating func userFoundNothing() {
        step = version.offersDrag ? .drag : .clickPlus
    }

    /// The guide is begun again while the card is up: the card goes back to A.
    mutating func startOver() {
        step = .turnOn
    }
}
