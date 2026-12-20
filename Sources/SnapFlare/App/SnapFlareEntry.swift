import AppKit
import CoreGraphics
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "instance")

/// How the app starts: the first thing `SnapFlareLauncher` runs, before the app itself (F-018,
/// ADR-052). It answers `--preflight`, takes the lock that lets one copy run at a time, and then
/// either starts the app or gives way to the copy that runs.
///
/// Nothing the app does at launch (the shortcuts, the drag-out folder, the notice that it runs)
/// happens before this has decided, so a copy that gives way leaves nothing behind.
public enum SnapFlareEntry {
    /// The lock of the copy that runs. It is kept for as long as the process lives: closing it
    /// would let another copy start.
    @MainActor private static var heldLock: InstanceLock?

    /// Runs the start. It does not return: it ends in the run loop of the app or of the notice,
    /// or in `exit`.
    @MainActor
    public static func start() {
        switch StartupPlan(LaunchArguments(commandLine: CommandLine.arguments)) {
        case .answerPreflight:
            print(PermissionPreflight.line(granted: CGPreflightScreenCaptureAccess()))
            exit(0)
        case .guarded(let waitsForLock):
            let decision = InstanceGuard.decide(
                waitsForLock: waitsForLock, attempt: takeLock,
                sleep: { Thread.sleep(forTimeInterval: $0) })
            switch decision {
            case .runTheApp:
                SnapFlareApp.main()
            case .giveWay:
                // Dev builds only; a failure of the guard is logged in every build (below).
                #if DEBUG
                    log.info("another copy of the app runs; giving way")
                #endif
                InstanceNoticeApp.run(holder: InstanceLock.holder(at: InstanceLock.liveFile))
            }
        }
    }

    /// One try to take the lock. A lock that cannot be tried is logged, and the app starts
    /// anyway: a failure of the guard must not keep the user from the app.
    @MainActor
    private static func takeLock() -> InstanceGuard.Attempt {
        switch InstanceLock.attempt(at: InstanceLock.liveFile) {
        case .acquired(let lock):
            heldLock = lock
            return .acquired
        case .busy:
            return .busy
        case .failed(let code):
            log.error("the lock of the single instance failed (errno \(code)); starting anyway")
            return .failed
        }
    }
}
