import Foundation

/// A screenshot file that could not be saved, and the folder it was meant for.
struct SaveFailure: Error {
    let folder: URL
    let underlying: any Error

    /// The folder as Finder names it, for example "Desktop" or "桌面".
    var folderName: String {
        FileManager.default.displayName(atPath: folder.path)
    }

    /// Whether the app is not allowed to write to the folder. For a protected folder such as the
    /// Desktop that is what happens until the user allows access in System Settings.
    var isPermissionDenied: Bool {
        Self.isPermissionError(underlying)
    }

    /// Foundation reports a refused write as a Cocoa error that wraps the POSIX error, or as the
    /// POSIX error itself, so both are looked at, down the chain of underlying errors.
    private static func isPermissionError(_ error: any Error) -> Bool {
        let error = error as NSError
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileWriteNoPermissionError),
            (NSPOSIXErrorDomain, Int(EACCES)),
            (NSPOSIXErrorDomain, Int(EPERM)):
            return true
        default:
            guard let inner = error.userInfo[NSUnderlyingErrorKey] as? any Error else {
                return false
            }
            return isPermissionError(inner)
        }
    }
}
