import AppKit

/// The question asked when an editor window with annotations is closed (F-005): they have not
/// been copied or saved, and closing throws them away.
///
/// It is a sheet on the window, not a dialog of the whole application, so the other windows and
/// the other applications go on working while it is open.
enum EditorCloseAlert {
    struct Button: Equatable {
        let title: String
        let isDestructive: Bool
    }

    struct Content: Equatable {
        let title: String
        let message: String
        /// The first button is the default one, which Return presses, and it keeps the window.
        let buttons: [Button]
    }

    @MainActor
    static var content: Content { content() }

    /// The words in the user's language, or those of `locale` for a test.
    @MainActor
    static func content(in locale: Locale? = nil) -> Content {
        let language = locale ?? LanguageStore.shared.snapshot.uiLocale
        func text(_ key: String.LocalizationValue) -> String {
            String(localized: key, bundle: .snapflare(matching: language), locale: language)
        }
        return Content(
            title: text("editor.close.title"), message: text("editor.close.message"),
            buttons: [
                Button(title: text("editor.close.keep"), isDestructive: false),
                Button(title: text("editor.close.discard"), isDestructive: true),
            ])
    }

    /// Whether the button that was pressed throws the annotations away: the second one.
    static func discards(buttonIndex: Int) -> Bool {
        buttonIndex == 1
    }

    /// Shows the question as a sheet on `window`, and tells `completion` the answer.
    @MainActor
    static func present(on window: NSWindow, completion: @escaping (_ discard: Bool) -> Void) {
        let content = content
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = content.title
        alert.informativeText = content.message
        for button in content.buttons {
            alert.addButton(withTitle: button.title).hasDestructiveAction = button.isDestructive
        }
        alert.beginSheetModal(for: window) { response in
            let first = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            completion(discards(buttonIndex: response.rawValue - first))
        }
    }

}
