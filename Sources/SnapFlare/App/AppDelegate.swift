import AppKit

/// Owns what lives as long as the app: the permission state, the preferences and what Settings
/// changes in them, the recent screenshots, the capture flow and the hot keys.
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
    /// The shortcut page: the shortcuts of the four captures. The popover names the full-screen
    /// one too.
    lazy var shortcuts = ShortcutSettings(
        bindings: preferences.shortcuts,
        register: { [unowned self] in try registerHotKey($1, for: $0) },
        unregister: { [unowned self] in hotKeys[$0]?.unregister() },
        save: { [preferences] in preferences.setShortcut($1, for: $0) }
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
        beginOpeningEditor: { [unowned self] in editor.beginOpening() },
        openEditor: { [unowned self] in editor.open($0) },
        abandonOpeningEditor: { [unowned self] in editor.abandonOpening() },
        reporter: RecentShotsState.Reporter(
            recordFailed: { [unowned self] in coordinator.reportRecentFailure($0) },
            originalUnreadable: { [unowned self] in coordinator.reportCopyFailure($0) },
            clipboardFailed: { [unowned self] in coordinator.reportClipboardFailure($0) },
            editFailed: { [unowned self] in coordinator.reportEditFailure($0) },
            trashFailed: { [unowned self] in coordinator.reportTrashFailure($0, $1) },
            dragFailed: { [weak self] error in
                // Reported from the queue that writes the file, or from the main thread.
                Task { @MainActor in self?.coordinator.reportDragFailure(error) }
            }
        )
    )

    /// The editor windows. A click on a thumbnail or on a recent screenshot opens one (F-005).
    private lazy var editor = EditorLauncher.live {
        [clipboard, location] shot, openCount, onClose in
        EditorWindowController(
            shot: shot, openCount: openCount,
            exporter: EditorExporter(clipboard: clipboard, location: location), onClose: onClose)
    }

    private lazy var coordinator: CaptureCoordinator = CaptureCoordinator(
        permission: permission,
        engine: engine,
        copyToClipboard: { [clipboard] in try clipboard.write($0, png: $1) },
        saver: .live(location: location),
        recents: .live(recents),
        openEditor: { [unowned self] in editor.open($0) },
        // Of the shortcut as Settings has it now, which is not always the default.
        triggerModifiers: { [unowned self] in shortcuts.bindings[$0]?.modifiers ?? [] }
    )
    /// One hot key for each capture, all of them started by the same flow.
    private lazy var hotKeys: [ScreenshotCaptureKind: HotKey] = Dictionary(
        uniqueKeysWithValues: ScreenshotCaptureKind.allCases.map { kind in
            (kind, HotKey { [coordinator] in Task { await coordinator.capture(kind) } })
        })
    private lazy var hotKeyController = HotKeyController(
        register: { [unowned self] in try registerHotKey($1, for: $0) }
    )

    private func registerHotKey(_ binding: HotKeyBinding, for kind: ScreenshotCaptureKind) throws {
        try hotKeys[kind]?.register(binding)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A shortcut the user removed stays removed: nothing is registered and nothing is said.
        for kind in hotKeyController.applyAtLaunch(shortcuts.bindings) {
            shortcuts.registrationFailedAtLaunch(kind)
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
        // The system keeps the overlay Spaces, the thumbnail's and the pins', until the user logs
        // out, unless they are destroyed (ADR-014, ADR-022).
        ThumbnailController.tearDown()
        PinController.tearDown()
    }
}
