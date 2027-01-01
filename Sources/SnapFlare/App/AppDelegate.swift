import AppKit
import Combine
import SwiftUI

/// Owns what lives as long as the app: the permission state, the preferences and what Settings
/// changes in them, the recent screenshots, the capture flow, the drawer of the recent
/// screenshots and the hot keys.
///
/// It also decides how the app lives with no icon in the menu bar and none in the Dock (F-015): a
/// start shows a notice that says the app is running, opening the app again opens Settings, and
/// closing the last window does not quit it.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The permission guide (F-017): the card that follows the window of System Settings. It is
    /// asked for by the three ways in: the alert of a capture that has no permission, the
    /// Permission page of Settings, and the first start that finds the permission missing. What
    /// writes down that it has appeared is the guide itself, so that a user who met it by one of
    /// the first two is not met by it again at the next start.
    private lazy var permissionGuide: PermissionGuideController = {
        let guide = PermissionGuideController.live()
        guide.onAppeared = { [preferences] in preferences.markPermissionGuideShown() }
        return guide
    }()
    /// Shared with every scene, so the popover and Settings always agree. Opening System Settings
    /// from it starts the permission guide, where the app is installed.
    lazy var permission = PermissionState(guide: .live(permissionGuide))
    /// The formal preference cache, created only once the settings are ready (F-025): from then on
    /// the app's own values are the truth (F-009). Nil until `startServices`; every reader is lazy
    /// and first touched after readiness.
    private var preferences: AppPreferences!
    /// Where screenshot files go: the saver and the General page both ask it, so they agree.
    private lazy var location = ScreenshotLocation.live(customFolder: { [preferences] in
        preferences.screenshotFolder
    })
    /// How long the recent screenshots are kept, as the General page has it (F-009, F-010), and
    /// the button that clears all of them. A shorter time asks first, when it would delete some;
    /// the store reads the days itself, so after a change it is told to catch up. Clearing asks
    /// first, always, and deletes each recent screenshot as a delete from the drawer does: its
    /// private copies, and the screenshot file saved for it moves to the Trash.
    private lazy var retention = RecentsSettings(
        days: preferences.recentRetentionDays,
        save: { [preferences] in preferences.setRecentRetentionDays($0) },
        affected: { [unowned self] days, current in
            RecentRetention.keeping(days: days).newlyExpired(
                among: recents.records.map(\.capturedAt), now: Date(),
                comparedTo: .keeping(days: current))
        },
        confirm: { [unowned self] days, count in
            guard let window = settingsSheetWindow() else { return false }
            let content = CaptureAlert.shortenRetention(days: days, count: count).content
            return await SheetAlert.present(content, on: window) == 0
        },
        applied: { [unowned self] in Task { await recents.prune() } },
        count: { [unowned self] in recents.records.count },
        clearAll: { [unowned self] in recents.clear() },
        confirmClear: { [unowned self] count in
            guard let window = settingsSheetWindow() else { return false }
            let content = CaptureAlert.clearRecents(count: count).content
            return await SheetAlert.present(content, on: window) == 0
        }
    )
    /// Whether a selection is edited in place before it is delivered (F-014): the General page
    /// has the switch, and the capture flow reads the same preference when a capture begins.
    private lazy var quickEdit = QuickEditSettings.live(preferences: preferences)
    /// Whether the menu bar keeps an icon of SnapFlare (F-022): the General page has the switch,
    /// and the status item follows it at once.
    private lazy var menuBar = MenuBarSettings.live(preferences: preferences)
    /// The language the whole app speaks, shared by every window (F-009, ADR-057). Bound to the
    /// formal cache at readiness (F-025); nil until `startServices`.
    private var language: LanguageStore!
    /// Whether the settings are ready and the services have started (F-025). A reopen that arrives
    /// before then is merged into one and delivered after readiness.
    private var isReady = false
    private var pendingReopen = false
    /// The General page: the folder screenshots are saved in, how long the recent screenshots
    /// are kept, whether a selection is edited in place, and whether the menu bar keeps an icon.
    lazy var general = GeneralSettings.live(
        location: location, preferences: preferences, recents: retention,
        quickEdit: quickEdit, menuBar: menuBar, language: language)
    /// The shortcut page: the shortcuts of the four captures and of the drawer. The popover names
    /// the full-screen one too.
    lazy var shortcuts = ShortcutSettings(
        bindings: preferences.shortcuts,
        register: { [unowned self] in try registerHotKey($1, for: $0) },
        unregister: { [unowned self] in hotKeys[$0]?.unregister() },
        save: { [preferences] in preferences.setShortcut($1, for: $0) }
    )

    /// The icon in the menu bar and the menu behind it (F-022). Every item does what its shortcut
    /// does: the menu is another way in, not another path. The switch of the General page puts the
    /// icon up and takes it down.
    private lazy var menuBarController = MenuBarController(
        status: MenuBarStatusItem(),
        model: { [unowned self] in
            MenuBarMenu.make(
                shortcuts: shortcuts.bindings, name: { KeyNames.live.string(for: $0) })
        },
        equivalent: {
            MenuBarKeyEquivalent.string(for: $0, typed: { KeyNames.live.character($0) })
        },
        perform: { [unowned self] in performMenu($0) })
    /// The switch, watched: a change is in effect at once, without restarting the app.
    private var menuBarSubscription: AnyCancellable?
    /// "Follow the system" looks again when the app comes forward (F-009, ADR-057).
    private var languageSubscription: AnyCancellable?
    /// The crosshair and the front for a capture started from the menu: asked for as soon as the
    /// menu is done, before the pictures are frozen, so the pointer does not wait for the overlay.
    private let menuCaptureCursor = MenuCaptureCursor()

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
                    shot: shot, png: png, capturedAt: capturedAt, arrival: .handOff(from: tile),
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
        // The user can keep the clipboard untouched; the screenshot file is saved either way.
        copiesToClipboard: { [preferences] in preferences.copyScreenshotToClipboard },
        saver: .live(location: location),
        recents: .live(recents),
        openEditor: { [unowned self] in editor.open($0) },
        // Passes preferences so the magnifier color format is persisted (F-021).
        selection: .live(preferences: preferences),
        // Of the shortcut as Settings has it now, which is not always the default.
        triggerModifiers: { [unowned self] in
            shortcuts.bindings[HotKeyAction($0)]?.modifiers ?? []
        },
        // Whether a selection is edited in place before it is taken (F-014), as Settings has it
        // now.
        quickEdit: { [unowned self] in quickEdit.isOn ? .live() : nil }
    )

    /// Closes the popover, for the drawer that takes its place. The popover's own content
    /// registers how (`PopoverContent`, parked with the popover itself in M11.1).
    let popover = PopoverDismisser()
    /// The notice that says the app is running (F-015): a start shows it, since there is no icon
    /// and no window to show that it did.
    private lazy var launchNotice = LaunchNoticeController.live()
    /// The first start that finds the permission missing opens the permission guide of itself,
    /// as soon as the start is done: the notice is a line that passes, and the guide does not wait
    /// for it to go (F-017).
    private lazy var firstLaunchGuide = FirstLaunchGuide(
        location: { .of(Bundle.main.bundleURL) }, permission: permission,
        preferences: preferences)
    /// The window the settings confirmations hang their sheet on (`SheetAlert`). A method, not a
    /// direct read of the lazy `settingsWindow` in the retention closures: those closures feed
    /// `general`, which feeds the settings window's content, so reading the window straight from
    /// them would be a lazy-initialization cycle (retention → general → settingsWindow → retention).
    private func settingsSheetWindow() -> NSWindow? { settingsWindow.window }

    /// The Settings window we own and configure once (F-009, M11.10 v2; ADR-059 revision 2). The
    /// app has no view on screen to start from, so the launcher shows this window (F-015).
    private lazy var settingsWindow = SettingsWindowController(
        content: { [unowned self] pageChanged in
            NSHostingView(
                rootView: LanguageRoot {
                    SettingsView(
                        permission: permission, shortcuts: shortcuts, general: general,
                        about: .live,
                        onPageChange: pageChanged)
                })
        },
        onClose: { SettingsLauncher.live.settingsClosed() })
    /// What the app does when the user opens it again from Spotlight, Finder or the Dock: Settings,
    /// and after the capture when one is going on (F-015).
    private lazy var reopen = ReopenRouter(
        isCapturing: { [unowned self] in coordinator.isCapturing },
        openSettings: { [unowned self] in
            SettingsLauncher.live.open(openSettings: { settingsWindow.show() })
        })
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

    /// What an item of the menu bar's menu does (F-022). The five that have a shortcut go through
    /// the same call the shortcut goes through, so the drawer goes down before a capture and a
    /// second request during one is ignored, exactly as with the keys.
    private func performMenu(_ action: MenuBarAction) {
        if let kind = action.hotKey {
            if let capture = kind.capture,
                MenuCaptureCursor.showsCrosshair(for: capture, quickEdit: quickEdit.isOn)
            {
                menuCaptureCursor.begin()
            }
            perform(kind)
            return
        }
        switch action {
        case .settings:
            // The same way in as opening the app again: Settings, and after the capture when one
            // is going on, so the menu never takes the keyboard from a selection.
            // Ask for the front here, before the window is built, the way a capture does
            // (MenuCaptureCursor.begin). The first show() lazily builds the whole window and its
            // SwiftUI content (~60 ms, measured), and the menu action runs before the menu ends
            // tracking; activating only after that build (SettingsLauncher.open) asked too late
            // relative to the click, so the first click was ignored and the window stayed behind
            // the active app (F-015). This early ask rides the fresh click; the launcher's
            // activateSelf asks again afterwards. Skipped during a capture: Settings waits then,
            // and the front must not be taken from the selection.
            if !coordinator.isCapturing { AppFront.ask() }
            reopen.reopened()
        case .quit:
            NSApp.terminate(nil)
        case .capture, .fullScreen, .window, .scroll, .recents:
            break
        }
    }

    private func perform(_ action: HotKeyAction) {
        guard let kind = action.capture else {
            drawer.toggle()
            return
        }
        // A capture has the screen to itself: the drawer goes down before it starts.
        drawer.collapse(.captureStarted)
        Task { [coordinator, reopen, menuCaptureCursor] in
            await coordinator.capture(kind)
            menuCaptureCursor.end()
            // Settings, if the user asked for it while the capture was on, comes now.
            reopen.captureEnded()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // First of all: SwiftUI opens the window of the only scene, Settings, when the app starts,
        // and a start is for the notice, not for Settings. It is ordered out, not closed, so that
        // the first request for Settings brings up this same window (F-015).
        LaunchWindows.hideOpenedByTheFramework(NSApp.windows)
        // The settings gate (F-025): a read-only check before the install flow, the install flow
        // itself (an app in a disk image or a made-up place asks to move to Applications, F-016),
        // then the config prepared under the lock. Only when all three pass do the services start;
        // a protection alert retries the check or quits, leaving the data as it was.
        SettingsStartup(
            manager: SettingsMigrationManager.live(),
            install: { finish in InstallFlow.current().run(then: finish) },
            holdsLock: { SnapFlareEntry.holdsInstanceLock },
            retryLock: { SnapFlareEntry.retryInstanceLock() },
            protect: { [unowned self] in self.showProtection($0) },
            start: { [unowned self] in self.startServices() },
            quit: { NSApp.terminate(nil) }
        ).run()
    }

    /// Shows a protection alert (F-025) and maps the answer. The version-too-high alert only quits;
    /// the other two retry first and quit last. A closed window quits.
    private func showProtection(
        _ protection: SettingsMigrationManager.Protection
    ) -> SettingsStartup.Response {
        let alert: CaptureAlert =
            switch protection {
            case .tooNew: .settingsTooNew
            case .needsLock: .settingsLocked
            case .failed: .settingsFailed
            }
        let answer = SystemAlert(alert.content).run()
        if protection == .tooNew { return .quit }
        return answer == 1 ? .quit : .retry
    }

    /// Creates the formal caches once the settings are ready, then starts the services (F-025).
    private func startServices() {
        preferences = AppPreferences()
        LanguageStore.shared = .live(preferences: preferences)
        language = LanguageStore.shared
        isReady = true
        finishLaunching()
        if pendingReopen {
            pendingReopen = false
            reopen.reopened()
        }
    }

    /// The rest of the start, for the copy that goes on running.
    private func finishLaunching() {
        // Opening the app again makes it the front app before it is told so; this remembers the
        // app the user came from, for Settings to give the keyboard back to.
        FrontApplicationTracker.live.start()

        // A shortcut the user removed stays removed: nothing is registered and nothing is said.
        for kind in hotKeyController.applyAtLaunch(shortcuts.bindings) {
            shortcuts.registrationFailedAtLaunch(kind)
        }
        _ = drawer

        // The icon in the menu bar, if the user keeps one (F-022). The switch is watched from here
        // on, so turning it off takes the icon down at once and turning it on puts it back.
        menuBarSubscription = menuBar.$isOn.sink { [unowned self] in
            menuBarController.setVisible($0)
        }

        // "Follow the system" looks again when the app comes forward, in case the system
        // language changed while it was away. A fixed choice resolves to the same language, so
        // nothing is published then.
        languageSubscription = NotificationCenter.default
            .publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [language] _ in language.refresh() }

        // Warm the capture path, but only when that cannot show a permission prompt.
        if permission.status == .granted {
            let engine = engine
            Task { await engine.prewarm() }
        }

        // What an earlier run left in the drag-out folder is of no use to anyone (ADR-013).
        DragOutFolder.live.removeAll()

        let recents = recents
        Task { await recents.load() }

        // The app has no icon and no window: this is how the user knows that it started. The first
        // start that finds the permission missing opens the guide at once, with the notice still
        // up: waiting for the notice to go, only to open System Settings, made that feel late
        // (F-017).
        launchNotice.show()
        firstLaunchGuide.startIfNeeded()
    }

    /// The user opened the app again, from Spotlight, Finder or the Dock: that is the way to
    /// Settings now (F-015). `false`: the system has nothing of its own to do.
    func applicationShouldHandleReopen(
        _ sender: NSApplication, hasVisibleWindows flag: Bool
    ) -> Bool {
        // `flag` is not asked: for an app like this one it does not say whether the user is
        // looking at a window of it. Before the settings are ready, merge the request into one and
        // deliver it after readiness (F-025).
        if isReady {
            reopen.reopened()
        } else {
            pendingReopen = true
        }
        return false
    }

    /// Having no window is how the app normally is, so closing the last one, Settings or an
    /// editor, must not quit it. It is said outright and not left to the framework, whose answer
    /// follows from the scenes the app has.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The system keeps the overlay Spaces, the thumbnail's and the pins', until the user logs
        // out, unless they are destroyed (ADR-014, ADR-022).
        ThumbnailController.tearDown()
        PinController.tearDown()
    }
}
