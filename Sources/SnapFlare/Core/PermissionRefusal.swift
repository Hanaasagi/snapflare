import Foundation
import ScreenCaptureKit

/// Whether an error of a capture is macOS saying that the app may not capture the screen.
///
/// The app reads the permission before every capture, and a capture that goes on after a reading
/// of "there" can still be refused: ScreenCaptureKit throws an error whose words are the system's
/// own, "The user declined TCC for application, window, display capture" (error -3801). That is a
/// missing permission, not a failed capture, and it is told as one (F-017).
enum PermissionRefusal {
    static func isRefusal(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == SCStreamErrorDomain
            && error.code == SCStreamError.Code.userDeclined.rawValue
    }
}
