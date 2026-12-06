import Foundation

/// Closes the popover of the menu bar from outside of SwiftUI.
///
/// The popover is the window of a `MenuBarExtra`. The only way to close it that SwiftUI gives is
/// the `dismiss` action in the environment of its content, so the content registers that action
/// here when it shows, and whatever takes the popover's place (the drawer of the recent
/// screenshots, F-013) asks for it to be closed.
@MainActor
final class PopoverDismisser {
    private var action: (@MainActor () -> Void)?

    /// Remembers how to close the popover, in place of what was registered before.
    func register(_ action: @escaping @MainActor () -> Void) {
        self.action = action
    }

    /// Closes the popover. Does nothing when it has never shown itself: there is nothing to
    /// close, and the request is not kept for later.
    func dismiss() {
        action?()
    }
}
