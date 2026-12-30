import AppKit

/// A system alert shown app-modally: the icon of the app at the top left, the words at the right,
/// the buttons at the bottom right, the layout macOS gives a dialog that is not a sheet.
///
/// For the alerts raised where the app has no window of its own on screen — a capture shortcut,
/// the install flow — so the user is anywhere and the dialog floats over whatever they are doing.
/// The questions raised inside a window of ours use a sheet on it instead (`SheetAlert`); the
/// permission alert uses the centered-icon card (`IconAlertPanel`). The words and the button roles
/// are `CaptureAlert.Content`; this is only how they are put on screen.
struct SystemAlert {
    let content: CaptureAlert.Content
    /// A warning shows the app icon with a sign on it; a question or an explanation does not.
    var style: NSAlert.Style

    init(_ content: CaptureAlert.Content, style: NSAlert.Style = .warning) {
        self.content = content
        self.style = style
    }

    /// Shows the alert and returns the index of the button the user pressed. It does not return
    /// before the user has answered.
    @MainActor
    func run() -> Int {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = content.title
        alert.informativeText = content.message
        for button in content.buttons {
            alert.addButton(withTitle: button)
        }
        if let destructive = content.destructiveButton {
            // The default button is filled red; a destructive button that is not the default gets
            // the system's lighter destructive look. Either way a delete never looks safe.
            if destructive == content.defaultButton {
                alert.buttons[destructive].bezelColor = .systemRed
            } else {
                alert.buttons[destructive].hasDestructiveAction = true
            }
        }
        if let cancel = content.cancelButton {
            alert.buttons[cancel].keyEquivalent = "\u{1b}"
        }
        // A menu bar app is not active when a hot key fires, and nothing else brings the alert up.
        NSApplication.shared.activate()
        let response = alert.runModal()
        return response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}
