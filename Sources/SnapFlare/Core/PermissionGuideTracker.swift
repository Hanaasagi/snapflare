import CoreGraphics
import Foundation

/// One window of System Settings, as the window server lists it (F-017).
struct SettingsWindow: Equatable {
    var number: Int
    /// In the coordinates of the window server: the origin is the top left of the primary
    /// display and y grows downwards.
    var frame: CGRect
    var layer: Int
    var alpha: Double
    var isOnScreen: Bool

    /// The least a window of System Settings is wide and high, in points, to be the one that is
    /// followed: its small helper windows are not.
    static let minimumSize = CGSize(width: 320, height: 240)

    /// The window to follow among the windows of System Settings: the largest one that is an
    /// ordinary window (layer 0), can be seen, is on screen and is not small.
    static func main(in windows: [SettingsWindow]) -> SettingsWindow? {
        windows
            .filter {
                $0.layer == 0 && $0.alpha > 0 && $0.isOnScreen
                    && $0.frame.width > minimumSize.width && $0.frame.height > minimumSize.height
            }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
}

/// Where the tracker looks for the window: the window server in the app, a script in a test.
protocol SettingsWindowSource {
    /// Whether System Settings is running at all.
    func isRunning() -> Bool
    /// The window with this number, when it still is one that can be followed: on screen and
    /// not see-through. Cheap: it asks the window server about this one window.
    func window(number: Int) -> SettingsWindow?
    /// The window to follow among all those of System Settings, nil when there is none. It lists
    /// the windows, which is more work than `window(number:)`.
    func mainWindow() -> SettingsWindow?
}

/// Follows the window of System Settings for the card of the permission guide, a step at a time
/// (F-017). It is given the time, and the window source, and says what the card does; it does
/// not read a clock or touch a window itself, so that its rules are tested with a script.
///
/// The rules: the window that was found once is looked up by its number, which is cheap, and the
/// windows are listed only when that one is gone, and at most ten times a second. A window that
/// is missing for a moment, as it was for 0.7 to 1.7 seconds in the first probe for a reason that
/// is not known, does not take the card away: the card is hidden only when the window has been
/// missing for half a second, and is back the moment the window is. The guide ends when System
/// Settings quits, when no window was found in the first five seconds (the link did not work, or
/// System Settings did not start), and after fifteen minutes.
struct PermissionGuideTracker {
    /// How long to look for the first window, in seconds.
    static let findWithin: TimeInterval = 5
    /// How long a window that was followed has to be missing before the card is hidden.
    static let hideAfter: TimeInterval = 0.5
    /// How long the guide lasts at most, whatever happens.
    static let giveUpAfter: TimeInterval = 15 * 60
    /// The windows are listed at most this often, in seconds.
    static let listEvery: TimeInterval = 0.1
    /// Whether System Settings is still running is asked at most this often, in seconds.
    static let askRunningEvery: TimeInterval = 0.5

    enum CloseReason: Equatable {
        /// No window of System Settings was found in the first five seconds.
        case noWindowFound
        /// System Settings quit.
        case systemSettingsQuit
        /// The guide has been up for fifteen minutes.
        case timedOut
    }

    enum Output: Equatable {
        /// There is no window yet, and there is time: nothing is shown.
        case searching
        /// The window is here: the card goes beside it.
        case follow(SettingsWindow)
        /// The window is missing at this moment, for less than half a second: the card stays as
        /// it is.
        case holding
        /// The window has been missing for half a second: the card is hidden, and the search goes
        /// on.
        case hide
        /// The guide is over.
        case close(CloseReason)
    }

    private let startedAt: TimeInterval
    private var trackedNumber: Int?
    private var hasFoundWindow = false
    private var missingSince: TimeInterval?
    private var lastListing: TimeInterval = -.infinity
    private var lastRunningCheck: TimeInterval = -.infinity
    private var isRunning = true

    /// - Parameter startedAt: The time the guide began, on the clock that `tick` is given.
    init(startedAt: TimeInterval) {
        self.startedAt = startedAt
    }

    /// One step, at time `now`.
    mutating func tick(now: TimeInterval, source: some SettingsWindowSource) -> Output {
        if now - startedAt >= Self.giveUpAfter { return .close(.timedOut) }

        var found: SettingsWindow?
        if let number = trackedNumber {
            found = source.window(number: number)
            if found == nil { trackedNumber = nil }
        }
        if found == nil, now - lastListing >= Self.listEvery {
            lastListing = now
            found = source.mainWindow()
            trackedNumber = found?.number
        }

        if let found {
            hasFoundWindow = true
            missingSince = nil
            return .follow(found)
        }

        guard hasFoundWindow else {
            return now - startedAt >= Self.findWithin ? .close(.noWindowFound) : .searching
        }
        if now - lastRunningCheck >= Self.askRunningEvery {
            lastRunningCheck = now
            isRunning = source.isRunning()
        }
        guard isRunning else { return .close(.systemSettingsQuit) }

        let since = missingSince ?? now
        missingSince = since
        return now - since >= Self.hideAfter ? .hide : .holding
    }
}
