import AppKit

/// The drawer of the recent screenshots (F-013), put together for the app: the controller, the
/// window it lives in and the content of that window, the window of its preview, with the
/// system's own keys, watching, clock and screens. `AppDelegate` owns one, and the shortcut of
/// the drawer calls `toggle`.
///
/// This is where the parts that touch the system meet, so it has no test of its own: each part
/// has its own, and the meeting is looked at on the real screen (L4).
@MainActor
final class DrawerLauncher {
    private let controller: DrawerController
    private let panel: DrawerPanel
    private let content: DrawerContentView
    /// Keeps the drawer in the app's language (F-009, ADR-057).
    private var languageBinding: LanguageBinding?

    /// - Parameters:
    ///   - recents: The recent screenshots the drawer shows and acts on.
    ///   - thumbnails: Where the tiles get their pictures.
    ///   - captureShortcut: How the shortcut that starts a capture is written, which the empty
    ///     card names. Asked each time the card shows, because the user may have changed it.
    ///   - triggerModifiers: The modifier keys of the drawer's own shortcut, as Settings has them
    ///     now.
    ///   - isCapturing: Whether a capture is under way: the drawer does not open then.
    ///   - dismissOthers: Closes the popover and the thumbnail at the corner of the screen,
    ///     which the drawer takes the place of when it opens.
    init(
        recents: any DrawerRecents, thumbnails: RecentThumbnails,
        captureShortcut: @escaping @MainActor () -> String?,
        triggerModifiers: @escaping @MainActor () -> HotKeyBinding.Modifiers,
        isCapturing: @escaping @MainActor () -> Bool,
        dismissOthers: @escaping @MainActor () -> Void
    ) {
        let reduceMotion: @MainActor () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
        // The window comes first, empty: the controller needs it to be made, and the content
        // needs the controller.
        let panel = DrawerPanel()
        let controller = DrawerController(
            recents: recents,
            windowing: DrawerWindowController(panel: panel, reduceMotion: reduceMotion),
            peeking: PeekWindowController(panel: PeekPanel(), reduceMotion: reduceMotion),
            keys: CarbonSessionKeys(), scheduler: MainScheduler(), triggers: .live,
            environment: DrawerEnvironment(
                screen: Self.screenUnderPointer, triggerModifiers: triggerModifiers,
                isCapturing: isCapturing, reduceMotion: reduceMotion,
                now: { ProcessInfo.processInfo.systemUptime }, date: { Date() },
                dismissOthers: dismissOthers))
        let content = DrawerContentView(
            controller: controller, thumbnails: thumbnails, shortcut: captureShortcut,
            locale: LanguageStore.shared.snapshot.uiLocale)
        panel.contentView = content
        self.controller = controller
        self.panel = panel
        self.content = content
        languageBinding = LanguageBinding { [weak content] locale in
            content?.applyLocale(locale)
        }
    }

    /// The shortcut of the drawer: opens it, or closes it when it is open.
    func toggle() {
        controller.toggle()
    }

    /// Takes the drawer down, for a reason of the app's: a capture is starting, or something
    /// failed and an alert is about to say so. Does nothing when the drawer is not open.
    func collapse(_ reason: DrawerController.CollapseReason) {
        controller.collapse(reason)
    }

    /// The screen with the pointer on it, and what the menu bar and the Dock leave of it.
    private static func screenUnderPointer() -> DrawerScreen? {
        let screens = NSScreen.screens.map {
            DrawerScreen(frame: $0.frame, visible: $0.visibleFrame)
        }
        return DrawerScreen.containing(NSEvent.mouseLocation, in: screens)
    }
}

extension DrawerScreen {
    /// The screen that `point` is on: the one it is inside, or the nearest when it is inside
    /// none. That happens on the top edge of a screen, where the system can put the pointer and
    /// a rectangle does not reach. Nil when there are no screens.
    static func containing(_ point: CGPoint, in screens: [DrawerScreen]) -> DrawerScreen? {
        if let inside = screens.first(where: { $0.frame.contains(point) }) { return inside }
        return screens.min {
            distance(from: point, to: $0.frame) < distance(from: point, to: $1.frame)
        }
    }

    /// How far `point` is from `rect`; zero on its edges as well as inside.
    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}
