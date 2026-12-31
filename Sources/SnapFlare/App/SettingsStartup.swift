import Foundation

/// The gate the settings startup passes through before the app runs (F-025, ADR-063).
///
/// It decides, in order: may this copy run at all (a read-only check, before the install flow, so
/// an old copy does not replace the app and only then find it cannot run); does the install flow
/// hand over to another copy; is the config ready (the marker or the chain, under the lock). Only
/// when all three pass does it start the services. A protection alert retries the check that
/// failed, never the install flow; quitting leaves the data as it was.
///
/// Every effect is injected, so a test drives the whole order with recording doubles and no real
/// window, lock or alert. A nil manager is a bare executable with no bundle identifier: it skips
/// the migration and runs, never guessing a domain to write.
@MainActor
final class SettingsStartup {
    /// What the user answers a protection alert.
    enum Response {
        case retry
        case quit
    }

    private let manager: SettingsMigrationManager?
    private let install: (@escaping @MainActor (InstallFlow.Outcome) -> Void) -> Void
    private let holdsLock: () -> Bool
    private let retryLock: () -> Bool
    private let protect: (SettingsMigrationManager.Protection) -> Response
    private let start: () -> Void
    private let quit: () -> Void

    init(
        manager: SettingsMigrationManager?,
        install: @escaping (@escaping @MainActor (InstallFlow.Outcome) -> Void) -> Void,
        holdsLock: @escaping () -> Bool,
        retryLock: @escaping () -> Bool,
        protect: @escaping (SettingsMigrationManager.Protection) -> Response,
        start: @escaping () -> Void,
        quit: @escaping () -> Void
    ) {
        self.manager = manager
        self.install = install
        self.holdsLock = holdsLock
        self.retryLock = retryLock
        self.protect = protect
        self.start = start
        self.quit = quit
    }

    /// Runs the gate. Does not return until the copy has started, handed over, or quit.
    func run() {
        guard inspectAllowsInstall() else { return }
        install { [self] outcome in
            guard outcome == .keepRunning else { return }
            prepareUntilReady()
        }
    }

    /// The read-only check before the install flow. A higher version or corruption is protected
    /// here; retrying looks again, quitting stops before anything is replaced or written.
    private func inspectAllowsInstall() -> Bool {
        guard let manager else { return true }
        while true {
            switch manager.inspect() {
            case .ready, .initialize, .unversioned, .convertible:
                return true
            case .tooNew:
                if protect(.tooNew) == .retry { continue }
                quit()
                return false
            case .corrupt:
                if protect(.failed) == .retry { continue }
                quit()
                return false
            }
        }
    }

    /// Prepares the config after the install flow kept this copy running, then starts the services.
    /// A conversion needs the lock; retrying tries to take it again and prepares once more.
    private func prepareUntilReady() {
        guard let manager else {
            start()
            return
        }
        while true {
            switch manager.prepare(holdsLock: holdsLock()) {
            case .ready:
                start()
                return
            case .needsLock:
                if protect(.needsLock) == .retry {
                    _ = retryLock()
                    continue
                }
                quit()
                return
            case .tooNew:
                if protect(.tooNew) == .retry { continue }
                quit()
                return
            case .failed:
                if protect(.failed) == .retry { continue }
                quit()
                return
            }
        }
    }
}
