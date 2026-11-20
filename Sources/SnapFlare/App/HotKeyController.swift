import Foundation

/// Puts a hot key in place and tells the user when it cannot work.
///
/// Two failures can be detected: macOS refusing the registration, and the combination also being
/// an enabled macOS system shortcut. A combination another app uses cannot be detected, so this
/// type never claims more than "registered".
@MainActor
final class HotKeyController {
    /// What the user is told. Closures, so tests can record instead of showing alerts.
    struct Presenter {
        /// The combination is a macOS system shortcut, so presses may never reach the app.
        var takenBySystem: @MainActor (HotKeyBinding) -> Void
        /// macOS refused the registration. Returns true when the user wants to try again.
        var unavailable: @MainActor (HotKeyBinding) -> Bool
    }

    private let register: @MainActor (HotKeyBinding) throws -> Void
    private let systemShortcuts: @MainActor () -> [HotKeyBinding]
    private let presenter: Presenter

    init(
        register: @escaping @MainActor (HotKeyBinding) throws -> Void,
        systemShortcuts: @escaping @MainActor () -> [HotKeyBinding] = { SystemShortcuts.enabled() },
        presenter: Presenter = .live
    ) {
        self.register = register
        self.systemShortcuts = systemShortcuts
        self.presenter = presenter
    }

    /// Registers `binding`. Reports a system shortcut conflict first, then offers to try again for
    /// as long as registration fails. Declining leaves the app without this shortcut for now.
    func apply(_ binding: HotKeyBinding) {
        // Still registered after the warning: it starts to work as soon as the user frees the
        // combination in System Settings.
        if systemShortcuts().contains(binding) {
            presenter.takenBySystem(binding)
        }
        while true {
            do {
                try register(binding)
                return
            } catch {
                guard presenter.unavailable(binding) else { return }
            }
        }
    }
}

extension HotKeyController.Presenter {
    static let live = HotKeyController.Presenter(
        takenBySystem: { _ = CaptureAlert.hotKeyTakenBySystem($0).run() },
        unavailable: { CaptureAlert.hotKeyUnavailable($0).run() == 0 }
    )
}
