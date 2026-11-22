import AppKit

/// Owns what lives as long as the app: the permission state, the preferences and what Settings
/// changes in them, the recent screenshots, the capture flow and the hot key.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Shared with every scene, so the popover and Settings always agree.
    let permission = PermissionState()
    /// Read once, now: from then on the app's own values are the truth (F-009).
    private let preferences = AppPreferences()
    /// Where screenshot files go: the saver and the General page both ask it, so they agree.
    private lazy var location = ScreenshotLocation.live(customFolder: { [preferences] in
        preferences.screenshotFolder
    })
    /// The General page: the folder screenshots are saved in.
    lazy var general = GeneralSettings.live(location: location, preferences: preferences)
    /// The shortcut page: the shortcut of the full-screen capture. The popover names it too.
    lazy var shortcuts = ShortcutSettings(
        binding: preferences.captureShortcut,
        register: { [hotKey] in try hotKey.register($0) },
        unregister: { [hotKey] in hotKey.unregister() },
        save: { [preferences] in preferences.setCaptureShortcut($0) }
    )

    private let engine = CaptureEngine.live
    private let clipboard = ClipboardWriter()

    /// The recent screenshots: filled by the capture flow, shown and edited in the popover. Its
    /// failures are told to the user through the coordinator, which keeps alerts from piling up.
    lazy var recents: RecentShotsState = RecentShotsState(
        store: .live,
        trash: .live,
        copyToClipboard: { [clipboard] png, pixelCount, tiff in
            try clipboard.write(png: png, pixelCount: pixelCount, tiff: tiff)
        },
        reporter: RecentShotsState.Reporter(
            recordFailed: { [unowned self] in coordinator.reportRecentFailure($0) },
            originalUnreadable: { [unowned self] in coordinator.reportCopyFailure($0) },
            clipboardFailed: { [unowned self] in coordinator.reportClipboardFailure($0) },
            trashFailed: { [unowned self] in coordinator.reportTrashFailure($0, $1) },
            dragFailed: { [weak self] error in
                // Reported from the queue that writes the file, or from the main thread.
                Task { @MainActor in self?.coordinator.reportDragFailure(error) }
            }
        )
    )

    private lazy var coordinator: CaptureCoordinator = CaptureCoordinator(
        permission: permission,
        engine: engine,
        copyToClipboard: { [clipboard] in try clipboard.write($0, png: $1) },
        saver: .live(location: location),
        recents: .live(recents)
    )
    private lazy var hotKey = HotKey { [coordinator] in
        Task { await coordinator.captureFullScreen() }
    }
    private lazy var hotKeyController = HotKeyController(
        register: { [hotKey] in try hotKey.register($0) }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A shortcut the user removed stays removed: nothing is registered and nothing is said.
        if let binding = shortcuts.binding, !hotKeyController.apply(binding) {
            shortcuts.registrationFailedAtLaunch()
        }

        // Warm the capture path, but only when that cannot show a permission prompt.
        if permission.status == .granted {
            let engine = engine
            Task { await engine.prewarm() }
        }

        // What an earlier run left in the drag-out folder is of no use to anyone (ADR-013).
        DragOutFolder.live.removeAll()

        let recents = recents
        Task { await recents.load() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The system keeps the thumbnail's overlay Space until the user logs out, unless it is
        // destroyed (ADR-014).
        ThumbnailController.tearDown()
    }
}
