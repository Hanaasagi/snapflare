import AppKit

/// The alerts of the capture flow.
///
/// `content` is plain text so it can be tested; `run()` puts it on screen. Alerts are system
/// dialogs on purpose: they are one-off interactions, and the capture path itself stays fast.
enum CaptureAlert {
    struct Content: Equatable {
        let title: String
        let message: String
        /// Button titles. The first one is the default button.
        let buttons: [String]
    }

    /// A capture was attempted without Screen Recording access.
    case permissionNeeded
    /// Capturing or copying failed.
    case captureFailed(Error)
    /// The screenshot file could not be saved. The screenshot itself is on the clipboard.
    case saveFailed(SaveFailure)
    /// The screenshot could not be written to the place it was dragged to from the thumbnail.
    case dragFailed(Error)
    /// The screenshot is on the clipboard, but not among the recent screenshots.
    case recentFailed(Error)
    /// The original image of a recent screenshot could not be read to copy it.
    case recentCopyFailed(Error)
    /// The screenshot file of a deleted recent screenshot could not be moved to the Trash.
    case trashFailed(file: URL, error: Error)
    /// macOS refused to register the capture shortcut. `shortcut` is how the keyboard layout
    /// writes it; without it the combination is written for a US layout.
    case hotKeyUnavailable(HotKeyBinding, shortcut: String? = nil)
    /// The capture shortcut is also a macOS system shortcut, so the app never receives it.
    /// `shortcut` is as above.
    case hotKeyTakenBySystem(HotKeyBinding, shortcut: String? = nil)

    var content: Content {
        switch self {
        case .permissionNeeded:
            return Content(
                title: Self.text("alert.permission.title"),
                message: Self.text("permission.hint.denied") + "\n\n"
                    + Self.text("permission.hint.restart"),
                buttons: [
                    Self.text("permission.action.openSettings"), Self.text("alert.button.cancel"),
                ]
            )
        case .captureFailed(let error):
            return Self.failureContent(for: error)
        case .saveFailed(let failure):
            return Self.saveFailureContent(for: failure)
        case .dragFailed(let error):
            return Content(
                title: Self.text("alert.dragFailed.title"),
                message: String(
                    format: Self.text("alert.dragFailed.message"), error.localizedDescription),
                buttons: [Self.text("alert.button.ok")]
            )
        case .recentFailed(let error):
            return Content(
                title: Self.text("alert.recentFailed.title"),
                message: String(
                    format: Self.text("alert.recentFailed.message"), error.localizedDescription),
                buttons: [Self.text("alert.button.ok")]
            )
        case .recentCopyFailed(let error):
            return Content(
                title: Self.text("alert.clipboardFailed.title"),
                message: String(
                    format: Self.text("alert.recentCopyFailed.message"),
                    error.localizedDescription),
                buttons: [Self.text("alert.button.ok")]
            )
        case .trashFailed(let file, let error):
            return Content(
                title: Self.text("alert.trashFailed.title"),
                message: String(
                    format: Self.text("alert.trashFailed.message"), file.lastPathComponent,
                    error.localizedDescription),
                buttons: [Self.text("alert.button.ok")]
            )
        case .hotKeyUnavailable(let binding, let shortcut):
            return Content(
                title: String(
                    format: Self.text("alert.hotKeyUnavailable.title"),
                    shortcut ?? binding.displayString),
                message: Self.text("alert.hotKeyUnavailable.message"),
                buttons: [Self.text("alert.button.tryAgain"), Self.text("alert.button.notNow")]
            )
        case .hotKeyTakenBySystem(let binding, let shortcut):
            return Content(
                title: String(
                    format: Self.text("alert.hotKeyTaken.title"),
                    shortcut ?? binding.displayString),
                message: Self.text("alert.hotKeyTaken.message"),
                buttons: [Self.text("alert.button.ok")]
            )
        }
    }

    private static func failureContent(for error: Error) -> Content {
        let ok = [text("alert.button.ok")]
        if error as? CaptureEngine.Failure == .displayNotFound {
            return Content(
                title: text("alert.captureFailed.title"),
                message: text("alert.captureFailed.displayGone"), buttons: ok)
        }
        if error as? CaptureEngine.Failure == .windowNotFound {
            return Content(
                title: text("alert.captureFailed.title"),
                message: text("alert.captureFailed.windowGone"), buttons: ok)
        }
        if error as? ClipboardWriter.Failure == .writeFailed {
            return Content(
                title: text("alert.clipboardFailed.title"),
                message: text("alert.clipboardFailed.message"), buttons: ok)
        }
        return Content(
            title: text("alert.captureFailed.title"), message: error.localizedDescription,
            buttons: ok)
    }

    private static func saveFailureContent(for failure: SaveFailure) -> Content {
        var message = String(
            format: text("alert.saveFailed.message"), failure.folderName,
            failure.underlying.localizedDescription)
        if failure.isPermissionDenied {
            message += "\n\n" + text("alert.saveFailed.permissionHint")
        }
        return Content(
            title: text("alert.saveFailed.title"), message: message,
            buttons: [text("alert.button.ok")])
    }

    private static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .snapflare)
    }
}

extension CaptureAlert {
    /// Shows the alert and returns the index of the button the user pressed.
    @MainActor
    func run() -> Int {
        let content = content
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = content.title
        alert.informativeText = content.message
        for title in content.buttons {
            alert.addButton(withTitle: title)
        }
        // With two buttons the last one cancels. Escape does not find it by its title, which is
        // localized.
        if content.buttons.count > 1, let cancel = alert.buttons.last {
            cancel.keyEquivalent = "\u{1b}"
        }
        // A menu bar app is not active when a hot key fires, and nothing else brings the alert up.
        NSApplication.shared.activate()
        let response = alert.runModal()
        return response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}
