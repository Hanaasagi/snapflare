import AppKit

/// A system alert shown as a sheet on a window of ours: no app icon, the words centered, the
/// buttons in a row — the layout macOS gives an alert that is a sheet rather than a dialog.
///
/// For the questions raised while the user is in a window of ours (the settings confirmations):
/// the sheet hangs on that window and only it is blocked, not the whole app. The editor's close
/// question is its own (`EditorCloseAlert`). The words and the button roles are
/// `CaptureAlert.Content`; this is only how they are put on screen.
///
/// A sheet is asynchronous: it does not block, it calls back with the button the user pressed.
enum SheetAlert {
    /// Shows the alert as a sheet on `window` and returns the index of the button the user
    /// pressed, once they have answered.
    @MainActor
    static func present(_ content: CaptureAlert.Content, on window: NSWindow) async -> Int {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = content.title
        alert.informativeText = content.message
        for button in content.buttons {
            alert.addButton(withTitle: button)
        }
        if let destructive = content.destructiveButton {
            alert.buttons[destructive].hasDestructiveAction = true
        }
        return await withCheckedContinuation { continuation in
            alert.beginSheetModal(for: window) { response in
                continuation.resume(
                    returning: response.rawValue
                        - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue)
            }
        }
    }
}
