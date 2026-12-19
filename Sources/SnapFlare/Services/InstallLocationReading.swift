import Foundation

extension InstallLocation {
    /// Where the app at `app` is. Whether its volume is read-only is read from the system, or
    /// from `volumeIsReadOnly`, which a test gives; when it cannot be read (nil), the volume is
    /// taken to be writable, so that the app never asks by mistake.
    static func of(
        _ app: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser,
        volumeIsReadOnly: (URL) -> Bool? = {
            try? $0.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly
        }
    ) -> InstallLocation {
        classify(
            path: app.path, home: home.path, volumeIsReadOnly: volumeIsReadOnly(app) ?? false)
    }
}
