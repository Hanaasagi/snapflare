import Foundation

/// Where screenshot files are saved: the folder the user chose in Settings, else the folder from
/// the macOS screenshot settings, else the Desktop.
///
/// The lookups are closures so tests never read the real settings or touch the real file system.
/// `resolve()` looks again on every call, so a change made in Settings or in System Settings
/// applies to the next screenshot.
struct ScreenshotLocation: Sendable {
    /// The `location` value of the system screenshot settings, if the user has set one.
    var preference: @Sendable () -> String?
    /// The user's Desktop folder, as the system reports it.
    var desktop: @Sendable () -> URL
    /// Whether the URL is an existing folder.
    var isFolder: @Sendable (URL) -> Bool
    /// The folder the user chose in Settings, if any. It is asked again on every call as well.
    var custom: @Sendable () -> String? = { nil }

    /// Where the next screenshot goes, and why.
    enum Resolution: Equatable {
        /// Nothing is chosen in Settings: the folder of the system screenshot settings, or the
        /// Desktop.
        case system(URL)
        /// The folder the user chose in Settings.
        case custom(URL)
        /// The user chose a folder that cannot be used: it is gone, is not a folder, or is not an
        /// absolute path. The screenshot goes to the system's folder `using` instead.
        case customUnavailable(chosen: String, using: URL)

        var folder: URL {
            switch self {
            case .system(let folder), .custom(let folder), .customUnavailable(_, let folder):
                folder
            }
        }
    }

    /// The folder to save into. The folder chosen in Settings wins; a setting, from Settings or
    /// from the system, that is not an absolute path (after expanding `~`) or does not name an
    /// existing folder is ignored, and the next choice is used, down to the Desktop.
    func resolve() -> URL {
        resolution().folder
    }

    /// The same lookup as `resolve()`, with the reason: Settings shows it.
    func resolution() -> Resolution {
        if let chosen = custom() {
            if let folder = folder(from: chosen) { return .custom(folder) }
            return .customUnavailable(chosen: chosen, using: systemFolder())
        }
        return .system(systemFolder())
    }

    private func systemFolder() -> URL {
        if let setting = preference(), let folder = folder(from: setting) {
            return folder
        }
        return desktop()
    }

    private func folder(from setting: String) -> URL? {
        let path = (setting as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        return isFolder(url) ? url : nil
    }
}

extension ScreenshotLocation {
    /// The real settings and file system, with no folder chosen in Settings.
    static let live = ScreenshotLocation.live(customFolder: { nil })

    /// The real settings and file system, and the folder the user chose in Settings.
    static func live(customFolder: @escaping @Sendable () -> String?) -> ScreenshotLocation {
        ScreenshotLocation(
            preference: {
                CFPreferencesCopyAppValue(
                    "location" as CFString, "com.apple.screencapture" as CFString) as? String
            },
            desktop: {
                FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
                    ?? FileManager.default.homeDirectoryForCurrentUser
            },
            isFolder: { url in
                var isDirectory: ObjCBool = false
                return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
                    && isDirectory.boolValue
            },
            custom: customFolder
        )
    }
}
