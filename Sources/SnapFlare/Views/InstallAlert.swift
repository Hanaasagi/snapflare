import AppKit

/// The alerts of the move to Applications (F-016): the question, and what it says when the move
/// did not work. Like `CaptureAlert`, `content` is plain text so that it can be tested, and
/// `run()` puts it on screen as a system dialog.
enum InstallAlert: Equatable {
    /// The app runs from `location`, which is a disk image or the temporary place macOS made up
    /// for it, and offers to move itself. The first button moves it, the last one does not.
    case askToMove(InstallLocation)
    /// The move did not work. The app goes on running from where it is.
    case failed(AppInstaller.Failure)
    /// The copy is in Applications, but macOS could not open it. `reason` is what it said.
    case openFailed(reason: String)

    /// The index of the button of `askToMove` that moves the app.
    static let moveButton = 0

    @MainActor
    var content: CaptureAlert.Content {
        switch self {
        case .askToMove(let location):
            let message =
                location == .translocated
                ? "install.move.message.translocated" : "install.move.message.volume"
            return CaptureAlert.Content(
                title: Self.text("install.move.title"),
                message: Self.text(String.LocalizationValue(message)),
                buttons: [
                    Self.text("install.move.button.move"), Self.text("install.move.button.keep"),
                ])
        case .failed(let failure):
            return CaptureAlert.Content(
                title: Self.text("install.move.fail.title"),
                message: Self.message(for: failure),
                buttons: [Self.text("alert.button.ok")])
        case .openFailed(let reason):
            return CaptureAlert.Content(
                title: Self.text("install.move.fail.open.title"),
                message: String(format: Self.text("install.move.fail.open"), reason),
                buttons: [Self.text("alert.button.ok")])
        }
    }

    @MainActor
    private static func message(for failure: AppInstaller.Failure) -> String {
        switch failure {
        case .notWritable:
            return text("install.move.fail.notWritable")
        case .newerInstalled(let version):
            return String(format: text("install.move.fail.newer"), version)
        case .copyFailed(let reason):
            return String(format: text("install.move.fail.copy"), reason)
        case .signatureInvalid:
            return text("install.move.fail.verify")
        }
    }

    @MainActor
    private static func text(_ key: String.LocalizationValue) -> String {
        // Read the stored choice directly: the install question is shown before the settings are
        // ready, and must not build the shared store or the preference cache (F-025).
        let locale = LanguageStore.readOnlyLocale()
        return String(localized: key, bundle: .snapflare(matching: locale), locale: locale)
    }

    /// The move is a question, not a warning: the system shows no sign on the icon.
    var style: NSAlert.Style {
        if case .askToMove = self { return .informational }
        return .warning
    }

    /// Shows the alert as a system dialog and returns the index of the button the user pressed.
    /// The install flow runs before the app has a window of its own, so it is a dialog, not a sheet.
    @MainActor
    func run() -> Int {
        SystemAlert(content, style: style).run()
    }
}
