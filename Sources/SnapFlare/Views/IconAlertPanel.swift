import AppKit
import SwiftUI

/// The window of the alert with the icon in the middle (`IconAlertView`), which is shown modally,
/// as a system alert is: the user answers it before anything else.
///
/// A borderless panel does not take the keyboard unless it says it can, and the buttons and Return
/// and Escape need it. It is as a system alert is otherwise: transparent, so that what is seen is
/// the card and the shadow follows its shape; over the windows of other apps; on whatever space the
/// user is on, a full-screen one included, since the alert is for the user wherever they are when
/// they press a shortcut; and it comes in with the system's alert animation. It is not the main
/// window: the app has none.
final class IconAlertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// - Parameters:
    ///   - content: The words and the buttons.
    ///   - icon: The picture at the top: the icon of the app.
    ///   - onChoose: Told the index of the button that was pressed, by the click on it or by
    ///     Return or Escape.
    init(content: CaptureAlert.Content, icon: NSImage, onChoose: @escaping (Int) -> Void) {
        let host = NSHostingView(
            rootView: IconAlertView(content: content, icon: icon, onChoose: onChoose))
        // As large as the words need, on whole points. The window is then given this size, and
        // the hosting view must not ask for another: it asked for it once.
        let fitting = host.fittingSize
        let size = CGSize(width: fitting.width.rounded(.up), height: fitting.height.rounded(.up))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        super.init(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless],
            backing: .buffered, defer: true)
        contentView = host
        // Laid out now, and not when the window first shows: the keys that the card answers are
        // made known to the window by the layout.
        host.layoutSubtreeIfNeeded()
        // A borderless window shows no title; VoiceOver reads it as the name of the dialog.
        title = content.title
        setAccessibilitySubrole(.dialog)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .modalPanel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .alertPanel
    }

    /// Puts the panel in the middle of the display the mouse is on, a little above the middle of
    /// it (`IconAlertGeometry`); where it is when there is no display.
    func place(mouse: CGPoint, displays: [(frame: CGRect, visible: CGRect)]) {
        guard
            let placed = IconAlertGeometry.frame(of: frame.size, mouse: mouse, displays: displays)
        else { return }
        setFrame(placed, display: false)
    }

    /// Shows the alert and returns the index of the button the user pressed, like the system's
    /// alert does: it does not return before the user has answered. With no answer, because the
    /// window went some other way, it is the button that cancels, or the only one.
    @MainActor
    static func run(
        _ content: CaptureAlert.Content,
        icon: NSImage = NSApplication.shared.applicationIconImage
    ) -> Int {
        var chosen = content.cancelButton ?? content.defaultButton
        var isOver = false
        let panel = IconAlertPanel(content: content, icon: icon) { index in
            // A second press before the loop has ended is the same answer.
            guard !isOver else { return }
            isOver = true
            chosen = index
            NSApplication.shared.stopModal()
        }
        panel.place(
            mouse: NSEvent.mouseLocation,
            displays: NSScreen.screens.map { (frame: $0.frame, visible: $0.visibleFrame) })
        // A menu bar app is not active when a hot key fires, and nothing else brings the alert up.
        NSApplication.shared.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        NSApplication.shared.runModal(for: panel)
        panel.orderOut(nil)
        return chosen
    }
}
