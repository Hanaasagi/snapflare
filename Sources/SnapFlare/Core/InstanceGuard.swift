import Foundation

/// What a start does about another copy of the app that is running (F-018, ADR-052): the decision
/// only. The lock itself is `InstanceLock`; this takes a way to try it and a way to wait, so that
/// a test moves time by hand.
///
/// The first copy to take the lock runs; one that finds it taken gives way. A copy that has just
/// been quit may not have let go yet, so a start does not give way at the first try.
enum InstanceGuard {
    /// What one try to take the lock came to.
    enum Attempt: Equatable {
        /// This process holds the lock now.
        case acquired
        /// Another process holds it.
        case busy
        /// The lock could not be tried at all: the file could not be opened, for instance. That
        /// is not a reason to keep the user from the app, so it counts as taken.
        case failed
    }

    /// What the start does next.
    enum Decision: Equatable {
        case runTheApp
        case giveWay
    }

    /// How long an ordinary start waits for the copy it finds: a copy the user has just quit
    /// lets go in a moment, and one that is running does not.
    static let grace: TimeInterval = 0.5
    /// How long a start that the app made itself waits: it was started by the copy that is
    /// quitting, so it waits for it to be gone, and a quit may take a while to finish.
    static let relaunchWait: TimeInterval = 10
    static let retryInterval: TimeInterval = 0.05

    static func decide(
        waitsForLock: Bool, attempt: () -> Attempt, sleep: (TimeInterval) -> Void
    ) -> Decision {
        let patience = waitsForLock ? relaunchWait : grace
        let retries = Int((patience / retryInterval).rounded())
        for number in 0...retries {
            switch attempt() {
            case .acquired, .failed:
                return .runTheApp
            case .busy:
                if number < retries { sleep(retryInterval) }
            }
        }
        return .giveWay
    }
}
