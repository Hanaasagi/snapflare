import Foundation

/// What the command line asks of a start (F-017, F-018). Only the app itself starts a copy of
/// itself with these: the permission guide, to read the permission in a fresh process, and the
/// two places that reopen the app, to take over from the copy that is quitting.
struct LaunchArguments: Equatable {
    /// `--preflight`: read whether Screen Recording is allowed, say so, and quit. It comes before
    /// everything else a start does, so it takes no lock and shows nothing.
    static let preflight = "--preflight"
    /// `--wait-for-lock`: the copy that started this one is quitting; wait for it to let go of
    /// the lock instead of giving way at once.
    static let waitForLock = "--wait-for-lock"

    var isPreflight = false
    var waitsForLock = false

    init(isPreflight: Bool = false, waitsForLock: Bool = false) {
        self.isPreflight = isPreflight
        self.waitsForLock = waitsForLock
    }

    /// `arguments` as `CommandLine.arguments` has them: the first one is the program itself, and
    /// is not read. What is not known is left alone, for the system adds arguments of its own.
    init(commandLine arguments: [String]) {
        let rest = arguments.dropFirst()
        isPreflight = rest.contains(Self.preflight)
        waitsForLock = rest.contains(Self.waitForLock)
    }
}

/// What a start does first, decided by its command line alone (F-018, ADR-052).
enum StartupPlan: Equatable {
    /// Answer the question about the permission and quit, before the guard: a copy that is only
    /// asked a question must not take the lock, must not show a notice, and must not start the
    /// interface.
    case answerPreflight
    /// Go through the guard, and then run the app, or give way to the copy that runs.
    case guarded(waitsForLock: Bool)

    init(_ arguments: LaunchArguments) {
        if arguments.isPreflight {
            self = .answerPreflight
        } else {
            self = .guarded(waitsForLock: arguments.waitsForLock)
        }
    }
}
