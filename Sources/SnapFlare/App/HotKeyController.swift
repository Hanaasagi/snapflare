import Foundation

/// Puts the hot keys in place and tells the user when one cannot work.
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

    private let register: @MainActor (ScreenshotCaptureKind, HotKeyBinding) throws -> Void
    private let systemShortcuts: @MainActor () -> [HotKeyBinding]
    private let presenter: Presenter

    init(
        register: @escaping @MainActor (ScreenshotCaptureKind, HotKeyBinding) throws -> Void,
        systemShortcuts: @escaping @MainActor () -> [HotKeyBinding] = { SystemShortcuts.enabled() },
        presenter: Presenter = .live
    ) {
        self.register = register
        self.systemShortcuts = systemShortcuts
        self.presenter = presenter
    }

    /// Registers the shortcuts the user kept, one capture after the other in the order of
    /// `ScreenshotCaptureKind.allCases`. A capture without a shortcut is skipped without a word,
    /// and one that cannot be registered does not keep the others from it. Two captures saved
    /// with the same combination are not told apart here: the system refuses the second one, and
    /// it goes the way of any refusal.
    ///
    /// - Returns: The captures whose shortcut is not registered, in that order.
    func applyAtLaunch(_ bindings: [ScreenshotCaptureKind: HotKeyBinding])
        -> [ScreenshotCaptureKind]
    {
        var notInPlace: [ScreenshotCaptureKind] = []
        for kind in ScreenshotCaptureKind.allCases {
            guard let binding = bindings[kind] else { continue }
            if !apply(binding, for: kind) { notInPlace.append(kind) }
        }
        return notInPlace
    }

    /// Registers `binding` for `kind`. Reports a system shortcut conflict first, then offers to
    /// try again for as long as registration fails. Declining leaves the app without this
    /// shortcut for now.
    ///
    /// - Returns: Whether the shortcut is registered. Settings shows a shortcut that is not as
    ///   "not in effect", with a way to try again.
    @discardableResult
    func apply(_ binding: HotKeyBinding, for kind: ScreenshotCaptureKind) -> Bool {
        // Still registered after the warning: it starts to work as soon as the user frees the
        // combination in System Settings.
        if systemShortcuts().contains(binding) {
            presenter.takenBySystem(binding)
        }
        while true {
            do {
                try register(kind, binding)
                return true
            } catch {
                guard presenter.unavailable(binding) else { return false }
            }
        }
    }
}

extension HotKeyController.Presenter {
    /// The alerts of the system, naming the shortcut as the keyboard layout does: the user may
    /// have chosen a key a US layout has no name for.
    static let live = HotKeyController.Presenter(
        takenBySystem: {
            let shortcut = KeyNames.live.string(for: $0)
            _ = CaptureAlert.hotKeyTakenBySystem($0, shortcut: shortcut).run()
        },
        unavailable: {
            let shortcut = KeyNames.live.string(for: $0)
            return CaptureAlert.hotKeyUnavailable($0, shortcut: shortcut).run() == 0
        }
    )
}
