import Foundation

/// Where screenshot files are saved: the folder from the macOS screenshot settings, or the Desktop.
///
/// Both lookups are closures so tests never read the real settings or touch the real file system.
/// `resolve()` looks again on every call, so a change made in System Settings applies to the next
/// screenshot.
struct ScreenshotLocation: Sendable {
    /// The `location` value of the system screenshot settings, if the user has set one.
    var preference: @Sendable () -> String?
    /// The user's Desktop folder, as the system reports it.
    var desktop: @Sendable () -> URL
    /// Whether the URL is an existing folder.
    var isFolder: @Sendable (URL) -> Bool

    /// The folder to save into. A setting that is not an absolute path (after expanding `~`), or
    /// that does not name an existing folder, is ignored in favor of the Desktop.
    func resolve() -> URL {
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
    /// The real settings and file system.
    static let live = ScreenshotLocation(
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
        }
    )
}
