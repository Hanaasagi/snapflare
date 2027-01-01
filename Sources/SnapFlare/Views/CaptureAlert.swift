import Foundation

/// The alerts of the capture flow.
///
/// `content` is plain text so it can be tested. How it is put on screen is a separate choice,
/// made where it is raised: a system dialog (`SystemAlert`) when the app has no window of its
/// own on screen, the centered-icon card (`IconAlertPanel`) for the permission alert, a sheet
/// on the settings window (`SheetAlert`) for the questions asked there. They are one-off
/// interactions, and the capture path itself stays fast.
///
/// Every factory takes an optional `locale`: nil is the language the app speaks now, and a test
/// pins a locale of its own so the words do not depend on the system language of the machine.
enum CaptureAlert {
    struct Content: Equatable {
        let title: String
        let message: String
        /// Button titles. The first one is the default button.
        let buttons: [String]
        /// The index of the button that deletes something, if any: it is drawn red so a
        /// destructive choice never looks like a safe primary action. The settings questions
        /// delete with the first button; nil when nothing is deleted.
        var destructiveButton: Int?

        /// The index of the button that Return presses: the first one.
        var defaultButton: Int { 0 }

        /// The index of the button that Escape presses: with two buttons or more the last one,
        /// which cancels. Escape does not find it by its title, which is localized. With one
        /// button there is none.
        var cancelButton: Int? { buttons.count > 1 ? buttons.count - 1 : nil }
    }

    /// A capture was attempted without Screen Recording access.
    case permissionNeeded
    /// Capturing or copying failed.
    case captureFailed(Error)
    /// The screenshot file could not be saved. `clipboard` says whether the screenshot is on
    /// the clipboard anyway; a delivery with the copy turned off has not put it there.
    case saveFailed(SaveFailure, clipboard: Bool)
    /// The screenshot could not be written to the place it was dragged to from the thumbnail.
    case dragFailed(Error)
    /// The screenshot could not be added to the recent screenshots. `clipboard` says whether it
    /// is on the clipboard; a delivery with the copy turned off has not put it there.
    case recentFailed(Error, clipboard: Bool)
    /// The original image of a recent screenshot could not be read to copy it.
    case recentCopyFailed(Error)
    /// The screenshot file of a deleted recent screenshot could not be moved to the Trash.
    case trashFailed(file: URL, error: Error)
    /// The edited image could not be drawn (F-005).
    case renderFailed
    /// The edited image could not be saved to the file the user chose in the editor. Unlike
    /// `saveFailed`, nothing of it is on the clipboard.
    case editorSaveFailed(SaveFailure)
    /// A screenshot could not be opened in the editor: its original image could not be read.
    case editFailed(Error)
    /// A recent screenshot could not be pinned to the screen from the drawer: its original image
    /// could not be read.
    case recentPinFailed(Error)
    /// The days the recent screenshots are kept were made fewer, and `count` of the recent
    /// screenshots are older than `days` days: they would be deleted now. The first button deletes
    /// them, the last one leaves everything as it was.
    case shortenRetention(days: Int, count: Int)
    /// The user asked to clear all of the recent screenshots, `count` of them. They are deleted,
    /// and the screenshot file saved for each is moved to the Trash. The first button clears
    /// them, the last one leaves everything as it was.
    case clearRecents(count: Int)
    /// macOS refused to register the capture shortcut. `shortcut` is how the keyboard layout
    /// writes it; without it the combination is written for a US layout.
    case hotKeyUnavailable(HotKeyBinding, shortcut: String? = nil)
    /// The capture shortcut is also a macOS system shortcut, so the app never receives it.
    /// `shortcut` is as above.
    case hotKeyTakenBySystem(HotKeyBinding, shortcut: String? = nil)
    /// The stored settings are a newer format than this build reads (F-025). Quit only.
    case settingsTooNew
    /// A conversion is needed but another copy holds the lock (F-025). Retry or quit.
    case settingsLocked
    /// The settings version is corrupt or a migration failed (F-025). Retry or quit.
    case settingsFailed

    @MainActor
    var content: Content { content() }

    /// The words of this alert in the user's language, or those of `locale` for a test.
    @MainActor
    func content(in locale: Locale? = nil) -> Content {
        let language = locale ?? Self.locale
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: language), locale: language)
        }
        switch self {
        case .permissionNeeded:
            return Self.permissionContent(locale: language)
        case .captureFailed(let error):
            return Self.failureContent(for: error, locale: language)
        case .saveFailed(let failure, let clipboard):
            return Self.saveFailureContent(
                for: failure,
                message: clipboard
                    ? "alert.saveFailed.message" : "alert.saveFailed.message.noClipboard",
                locale: language)
        case .dragFailed(let error):
            return Content(
                title: text("alert.dragFailed.title"),
                message: String(
                    format: text("alert.dragFailed.message"), error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .recentFailed(let error, let clipboard):
            return Content(
                title: text("alert.recentFailed.title"),
                message: String(
                    format: text(
                        clipboard
                            ? "alert.recentFailed.message"
                            : "alert.recentFailed.message.noClipboard"),
                    error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .recentCopyFailed(let error):
            return Content(
                title: text("alert.clipboardFailed.title"),
                message: String(
                    format: text("alert.recentCopyFailed.message"),
                    error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .trashFailed(let file, let error):
            return Content(
                title: text("alert.trashFailed.title"),
                message: String(
                    format: text("alert.trashFailed.message"), file.lastPathComponent,
                    error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .renderFailed:
            return Content(
                title: text("alert.renderFailed.title"),
                message: text("alert.renderFailed.message"),
                buttons: [text("alert.button.ok")]
            )
        case .editorSaveFailed(let failure):
            return Self.saveFailureContent(
                for: failure, message: "editor.saveFailed.message", locale: language)
        case .editFailed(let error):
            return Content(
                title: text("alert.editFailed.title"),
                message: String(
                    format: text("alert.recentCopyFailed.message"),
                    error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .recentPinFailed(let error):
            return Content(
                title: text("alert.recentPinFailed.title"),
                message: String(
                    format: text("alert.recentCopyFailed.message"),
                    error.localizedDescription),
                buttons: [text("alert.button.ok")]
            )
        case .shortenRetention(let days, let count):
            return Content(
                title: SettingsText.shortenTitle(days: days, locale: language),
                message: SettingsText.shortenMessage(count: count, locale: language),
                buttons: [
                    text("alert.shortenRetention.delete"), text("alert.button.cancel"),
                ],
                destructiveButton: 0
            )
        case .clearRecents(let count):
            return Content(
                title: text("alert.clearRecents.title"),
                message: SettingsText.clearMessage(count: count, locale: language),
                buttons: [
                    text("alert.clearRecents.clear"), text("alert.button.cancel"),
                ],
                destructiveButton: 0
            )
        case .hotKeyUnavailable(let binding, let shortcut):
            return Content(
                title: String(
                    format: text("alert.hotKeyUnavailable.title"),
                    shortcut ?? binding.displayString),
                message: text("alert.hotKeyUnavailable.message"),
                buttons: [text("alert.button.tryAgain"), text("alert.button.notNow")]
            )
        case .hotKeyTakenBySystem(let binding, let shortcut):
            return Content(
                title: String(
                    format: text("alert.hotKeyTaken.title"),
                    shortcut ?? binding.displayString),
                message: text("alert.hotKeyTaken.message"),
                buttons: [text("alert.button.ok")]
            )
        case .settingsTooNew:
            return Self.settingsContent(.tooNew, locale: language)
        case .settingsLocked:
            return Self.settingsContent(.needsLock, locale: language)
        case .settingsFailed:
            return Self.settingsContent(.failed, locale: language)
        }
    }

    /// What the three protections of the settings startup say (F-025), in the user's language or
    /// `locale` for a test. The version-too-high alert only quits; the other two retry first.
    @MainActor
    static func settingsContent(
        _ protection: SettingsMigrationManager.Protection, locale: Locale? = nil
    ) -> Content {
        let language = locale ?? Self.locale
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: language), locale: language)
        }
        let quit = text("alert.button.quit")
        switch protection {
        case .tooNew:
            return Content(
                title: text("settings.tooNew.title"), message: text("settings.tooNew.message"),
                buttons: [quit])
        case .needsLock:
            return Content(
                title: text("settings.locked.title"), message: text("settings.locked.message"),
                buttons: [text("alert.button.tryAgain"), quit])
        case .failed:
            return Content(
                title: text("settings.failed.title"), message: text("settings.failed.message"),
                buttons: [text("alert.button.tryAgain"), quit])
        }
    }

    /// What the alert that says Screen Recording is needed says. The words are the user's
    /// language, or those of `locale` for a preview. It is shown as the centered-icon card
    /// (`IconAlertPanel`), chosen where it is raised.
    @MainActor
    static func permissionContent(locale: Locale? = nil) -> Content {
        let language = locale ?? Self.locale
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: language), locale: language)
        }
        return Content(
            title: text("alert.permission.title"),
            message: text("permission.hint.denied") + "\n\n" + text("permission.hint.restart"),
            buttons: [text("permission.action.openSettings"), text("alert.button.cancel")])
    }

    @MainActor
    private static func failureContent(for error: Error, locale: Locale) -> Content {
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: locale), locale: locale)
        }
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
        if let failure = error as? ScrollFailure {
            let message: String.LocalizationValue =
                switch failure {
                case .displayChanged: "alert.scrollFailed.displayChanged"
                case .areaUnusable: "alert.scrollFailed.areaUnusable"
                case .captureKeepsFailing: "alert.scrollFailed.captureFailing"
                }
            return Content(
                title: text("alert.scrollFailed.title"), message: text(message), buttons: ok)
        }
        return Content(
            title: text("alert.captureFailed.title"), message: error.localizedDescription,
            buttons: ok)
    }

    /// What a failed save says: the folder, the reason from the system and, when the system
    /// refused to write there, how to allow it. `message` is the key of the text, which differs
    /// in whether the screenshot is on the clipboard.
    @MainActor
    private static func saveFailureContent(
        for failure: SaveFailure,
        message key: String.LocalizationValue = "alert.saveFailed.message",
        locale: Locale
    ) -> Content {
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: locale), locale: locale)
        }
        var message = String(
            format: text(key), failure.folderName, failure.underlying.localizedDescription)
        if failure.isPermissionDenied {
            message += "\n\n" + text("alert.saveFailed.permissionHint")
        }
        return Content(
            title: text("alert.saveFailed.title"), message: message,
            buttons: [text("alert.button.ok")])
    }

    /// The language the app speaks now, so an alert raised after a change speaks it too
    /// (F-009, ADR-057).
    @MainActor
    private static var locale: Locale { LanguageStore.shared.snapshot.uiLocale }
}

extension CaptureAlert {
    /// Shows the alert as a system dialog and returns the index of the button the user pressed.
    /// This is the context-less default: the app has no window of its own on screen (a capture
    /// shortcut, the install flow). The permission alert is shown as the centered-icon card
    /// (`IconAlertPanel`) and the settings questions as a sheet on the settings window
    /// (`SheetAlert`), each chosen where it is raised.
    @MainActor
    func run() -> Int {
        SystemAlert(content).run()
    }
}
