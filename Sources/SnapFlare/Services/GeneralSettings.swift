import AppKit
import Combine

/// The state of the General page of Settings: where screenshot files are saved, whether a
/// delivery also copies to the clipboard, how long the recent screenshots are kept, whether a
/// selection is edited in place, and the way to quit the app (F-009, F-014, F-015).
///
/// The page shows the folder that is in use and why; choosing a folder, going back to the
/// system's, and showing the folder in Finder are actions on it. What is shown is worked out again
/// on `refresh()`, so that a folder that went away, or came back, or a change in the system
/// screenshot settings, is seen when the page is shown again. The days the recent screenshots are
/// kept, and the switch of the editing in place, are sections of their own, each with a state of
/// its own (`recents`, `quickEdit`).
///
/// With no icon in the menu bar there is no menu with Quit in it, so the page is where the user
/// quits the app.
@MainActor
final class GeneralSettings: ObservableObject {
    /// What the page says about the save location.
    struct Location: Equatable {
        enum Source: Equatable {
            /// Nothing is chosen in Settings: the system's folder, or the Desktop.
            case system
            /// The user chose a folder.
            case custom
        }

        let source: Source
        /// The folder the page names, with the home folder written as `~`. For a chosen folder
        /// that cannot be used it is the chosen one, so the user sees what the choice was.
        let path: String
        /// For a chosen folder that cannot be used: where screenshots go instead.
        let fallbackPath: String?
        /// The folder "Show in Finder" opens; nil when there is no folder to open.
        let revealURL: URL?
    }

    @Published private(set) var location: Location
    /// Whether a screenshot delivery also copies the image to the clipboard.
    @Published private(set) var copyToClipboard: Bool
    /// The section of the page about how long the recent screenshots are kept.
    let recents: RecentsSettings
    /// The section of the page about editing a selection in place before it is delivered.
    let quickEdit: QuickEditSettings
    /// The section of the page about keeping an icon of the app in the menu bar (F-022).
    let menuBar: MenuBarSettings
    /// The language the whole app speaks, shared with every window (F-009, ADR-057).
    let language: LanguageStore

    private let resolver: ScreenshotLocation
    private let setFolder: @MainActor (String?) -> Void
    private let pickFolder: @MainActor () -> URL?
    private let revealFolder: @MainActor (URL) -> Void
    private let quitApp: @MainActor () -> Void
    private let storeCopyToClipboard: @MainActor (Bool) -> Void

    /// - Parameters:
    ///   - location: Where screenshots go; the same one the saver uses.
    ///   - setFolder: Stores the folder the user chose, or nil to follow the system.
    ///   - pickFolder: Lets the user pick a folder; nil when they cancel.
    ///   - reveal: Shows a folder in Finder.
    ///   - recents: The section about how long the recent screenshots are kept.
    ///   - quickEdit: The section about editing a selection in place.
    ///   - menuBar: The section about keeping an icon in the menu bar.
    ///   - quit: Quits the app.
    init(
        location resolver: ScreenshotLocation,
        setFolder: @escaping @MainActor (String?) -> Void,
        pickFolder: @escaping @MainActor () -> URL?,
        reveal: @escaping @MainActor (URL) -> Void,
        recents: RecentsSettings,
        quickEdit: QuickEditSettings,
        menuBar: MenuBarSettings,
        language: LanguageStore,
        copyToClipboard: Bool = true,
        setCopyToClipboard: @escaping @MainActor (Bool) -> Void = { _ in },
        quit: @escaping @MainActor () -> Void = {}
    ) {
        self.resolver = resolver
        self.setFolder = setFolder
        self.pickFolder = pickFolder
        revealFolder = reveal
        self.recents = recents
        self.quickEdit = quickEdit
        self.menuBar = menuBar
        self.language = language
        quitApp = quit
        storeCopyToClipboard = setCopyToClipboard
        self.copyToClipboard = copyToClipboard
        location = Self.describe(resolver.resolution())
    }

    /// The "Choose…" button: the user picks a folder, which becomes the folder in use.
    func choose() {
        guard let folder = pickFolder() else { return }
        setFolder(folder.path)
        refresh()
    }

    /// The "Use the System Location" button: the chosen folder is forgotten.
    func useSystem() {
        setFolder(nil)
        refresh()
    }

    /// The "Show in Finder" button.
    func reveal() {
        guard let url = location.revealURL else { return }
        revealFolder(url)
    }

    /// The clipboard switch: a delivery copies the image only while this is on. The screenshot
    /// file and the recent screenshot are made either way.
    func setCopyToClipboard(_ isOn: Bool) {
        guard isOn != copyToClipboard else { return }
        copyToClipboard = isOn
        storeCopyToClipboard(isOn)
    }

    /// The "Quit SnapFlare" button. There is no question about editors with unsaved changes: the
    /// app quits, and its windows go with it (F-015).
    func quit() {
        quitApp()
    }

    func refresh() {
        let current = Self.describe(resolver.resolution())
        if current != location { location = current }
        recents.refresh()
    }

    private static func describe(_ resolution: ScreenshotLocation.Resolution) -> Location {
        switch resolution {
        case .system(let folder):
            Location(
                source: .system, path: shown(folder.path), fallbackPath: nil, revealURL: folder)
        case .custom(let folder):
            Location(
                source: .custom, path: shown(folder.path), fallbackPath: nil, revealURL: folder)
        case .customUnavailable(let chosen, let using):
            Location(
                source: .custom, path: shown(chosen), fallbackPath: shown(using.path),
                revealURL: nil)
        }
    }

    private static func shown(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}

extension GeneralSettings {
    /// The real preferences, folder panel and Finder.
    ///
    /// - Parameters:
    ///   - location: Where screenshots go; the one the saver uses, so the page and the saved
    ///     files agree.
    ///   - preferences: Where the chosen folder is kept.
    ///   - recents: The section about how long the recent screenshots are kept, which the app
    ///     makes, as it is the one that knows the recent screenshots.
    ///   - quickEdit: The section about editing a selection in place, which the app makes, as the
    ///     capture flow reads the same one.
    ///   - menuBar: The section about the icon in the menu bar, which the app makes, as the status
    ///     item follows the same one.
    static func live(
        location: ScreenshotLocation, preferences: AppPreferences, recents: RecentsSettings,
        quickEdit: QuickEditSettings, menuBar: MenuBarSettings, language: LanguageStore
    ) -> GeneralSettings {
        GeneralSettings(
            location: location,
            setFolder: { preferences.setScreenshotFolder($0) },
            pickFolder: runFolderPanel,
            reveal: { NSWorkspace.shared.open($0) },
            recents: recents, quickEdit: quickEdit, menuBar: menuBar, language: language,
            copyToClipboard: preferences.copyScreenshotToClipboard,
            setCopyToClipboard: { preferences.setCopyScreenshotToClipboard($0) },
            quit: { NSApp.terminate(nil) })
    }

    /// The system's panel for choosing a folder; nil when the user cancels it. It only checks
    /// that the choice is a folder: it does not write anything, so choosing a protected folder
    /// does not ask for permission yet.
    private static func runFolderPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        let locale = LanguageStore.shared.snapshot.uiLocale
        panel.message = String(
            localized: "settings.general.location.panel.message",
            bundle: .snapflare(matching: locale))
        panel.prompt = String(
            localized: "settings.general.location.panel.prompt",
            bundle: .snapflare(matching: locale))
        return panel.runModal() == .OK ? panel.url : nil
    }
}
