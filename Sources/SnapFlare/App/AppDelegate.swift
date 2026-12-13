import AppKit

/// Owns what lives as long as the app: the permission state, the preferences and what Settings
/// changes in them, the recent screenshots, the capture flow, the drawer of the recent
/// screenshots and the hot keys.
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
    /// How long the recent screenshots are kept, as the General page has it (F-009, F-010). A
    /// shorter time asks first, when it would delete some; the store reads the days itself, so
    /// after a change it is told to catch up.
    private lazy var retention = RecentsSettings(
        days: preferences.recentRetentionDays,
        save: { [preferences] in preferences.setRecentRetentionDays($0) },
        affected: { [unowned self] days, current in
            RecentRetention.keeping(days: days).newlyExpired(
                among: recents.records.map(\.capturedAt), now: Date(),
                comparedTo: .keeping(days: current))
        },
        confirm: { days, count in
            CaptureAlert.shortenRetention(days: days, count: count).run() == 0
        },
        applied: { [unowned self] in Task { await recents.prune() } }
    )
    /// Whether a selection is edited in place before it is delivered (F-014): the General page
    /// has the switch, and the capture flow reads the same preference when a capture begins.
    private lazy var quickEdit = QuickEditSettings.live(preferences: preferences)
    /// The General page: the folder screenshots are saved in, how long the recent screenshots
    /// are kept, and whether a selection is edited in place.
    lazy var general = GeneralSettings.live(
        location: location, preferences: preferences, recents: retention,
        quickEdit: quickEdit)
    /// The shortcut page: the shortcuts of the four captures and of the drawer. The popover names
    /// the full-screen one too.
    lazy var shortcuts = ShortcutSettings(
        bindings: preferences.shortcuts,
        register: { [unowned self] in try registerHotKey($1, for: $0) },
        unregister: { [unowned self] in hotKeys[$0]?.unregister() },
        save: { [preferences] in preferences.setShortcut($1, for: $0) }
    )

    private let engine = CaptureEngine.live
    private let clipboard = ClipboardWriter()

    /// The recent screenshots: filled by the capture flow, shown and edited in the popover and in
    /// the drawer. Its failures are told to the user through the coordinator, which keeps alerts
    /// from piling up. The ones that follow a click in the drawer take the drawer down first, as
    /// the alert is modal and the drawer would stay over it.
    lazy var recents: RecentShotsState = RecentShotsState(
        store: .live,
        trash: .live,
        copyToClipboard: { [clipboard] png, pixelCount, tiff in
            try clipboard.write(png: png, pixelCount: pixelCount, tiff: tiff)
        },
        beginOpeningEditor: { [unowned self] in editor.beginOpening() },
        openEditor: { [unowned self] in editor.open($0) },
        abandonOpeningEditor: { [unowned self] in editor.abandonOpening() },
        pinShot: { [unowned self] shot, png, capturedAt, tile in
            PinController.shared.pin(
                PinController.Request(
                    shot: shot, png: png, capturedAt: capturedAt, thumbnailFrame: tile,
                    displayID: Self.displayID(containing: tile),
                    onDragFailure: { [weak self] error in
                        // Reported from the queue that writes the file, or from the main thread.
                        Task { @MainActor in self?.coordinator.reportDragFailure(error) }
                    }))
        },
        reporter: RecentShotsState.Reporter(
            recordFailed: { [unowned self] in coordinator.reportRecentFailure($0) },
            originalUnreadable: { [unowned self] in
                drawer.collapse(.failure)
                coordinator.reportCopyFailure($0)
            },
            clipboardFailed: { [unowned self] in
                drawer.collapse(.failure)
                coordinator.reportClipboardFailure($0)
            },
            editFailed: { [unowned self] in
                drawer.collapse(.failure)
                coordinator.reportEditFailure($0)
            },
            pinFailed: { [unowned self] in
                drawer.collapse(.failure)
                coordinator.reportPinFailure($0)
            },
            trashFailed: { [unowned self] in
                drawer.collapse(.failure)
                coordinator.reportTrashFailure($0, $1)
            },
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
        triggerModifiers: { [unowned self] in
            shortcuts.bindings[HotKeyAction($0)]?.modifiers ?? []
        },
        // Whether a selection is edited in place before it is taken (F-014), as Settings has it
        // now.
        quickEdit: { [unowned self] in quickEdit.isOn ? .live() : nil }
    )

    /// Closes the popover, for the drawer that takes its place. The popover's own content
    /// registers how (`PopoverContent`).
    let popover = PopoverDismisser()
    /// The pictures of the drawer's tiles, made as the tiles come on screen.
    private lazy var thumbnails = RecentThumbnails.live(store: .live)
    /// The drawer of the recent screenshots (F-013), which its shortcut opens and closes. Made at
    /// launch, so that neither its first opening nor the first capture waits for it.
    private lazy var drawer = DrawerLauncher(
        recents: recents, thumbnails: thumbnails,
        // The empty card names the shortcut of the capture, which is the one to press first.
        captureShortcut: { [unowned self] in
            shortcuts.binding(for: .region).map { KeyNames.live.string(for: $0) }
        },
        triggerModifiers: { [unowned self] in shortcuts.bindings[.recents]?.modifiers ?? [] },
        isCapturing: { [unowned self] in coordinator.isCapturing },
        // The drawer takes the place of the popover and of the thumbnail at the corner.
        dismissOthers: { [unowned self] in
            popover.dismiss()
            ThumbnailController.shared.dismiss()
        }
    )

    /// One hot key for each action: a capture starts the same flow, the drawer opens and closes.
    private lazy var hotKeys: [HotKeyAction: HotKey] = Dictionary(
        uniqueKeysWithValues: HotKeyAction.allCases.map { action in
            (action, HotKey { [unowned self] in perform(action) })
        })
    private lazy var hotKeyController = HotKeyController(
        register: { [unowned self] in try registerHotKey($1, for: $0) }
    )

    private func registerHotKey(_ binding: HotKeyBinding, for action: HotKeyAction) throws {
        try hotKeys[action]?.register(binding)
    }

    /// The display a frame on the screen is on, by its middle: where a pin from a tile of the
    /// drawer appears. The main display when the middle is on none.
    private static func displayID(containing frame: CGRect) -> CGDirectDisplayID {
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(middle) }?.displayID ?? CGMainDisplayID()
    }

    private func perform(_ action: HotKeyAction) {
        guard let kind = action.capture else {
            drawer.toggle()
            return
        }
        // A capture has the screen to itself: the drawer goes down before it starts.
        drawer.collapse(.captureStarted)
        Task { [coordinator] in await coordinator.capture(kind) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A shortcut the user removed stays removed: nothing is registered and nothing is said.
        for kind in hotKeyController.applyAtLaunch(shortcuts.bindings) {
            shortcuts.registrationFailedAtLaunch(kind)
        }
        _ = drawer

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
