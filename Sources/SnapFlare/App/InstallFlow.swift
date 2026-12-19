import AppKit

/// What the app does at its start when it is not where it should be (F-016): it asks whether to
/// move itself to Applications, moves, opens the copy there and quits.
///
/// It runs before the notice that says the app is running, and before anything else of the start:
/// a user who is shown the notice takes the app for installed, and the next day it is not there.
/// What it does not do is ask a user who has put the app somewhere on purpose; see
/// `InstallLocation`.
@MainActor
final class InstallFlow {
    enum Outcome: Equatable {
        /// This copy goes on running, and the start goes on: it is where it should be, the user
        /// chose not to move it, or the move did not work (and the user was told why).
        case keepRunning
        /// The copy in Applications is opening, and this one is quitting: the start stops here.
        case movedAway
    }

    private let location: InstallLocation
    private let app: URL
    private let installer: AppInstaller
    private let relauncher: Relauncher
    private let show: @MainActor (InstallAlert) -> Int
    private let quit: @MainActor () -> Void

    init(
        location: InstallLocation, app: URL, installer: AppInstaller = AppInstaller(),
        relauncher: Relauncher = .live,
        show: @escaping @MainActor (InstallAlert) -> Int = { $0.run() },
        quit: @escaping @MainActor () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.location = location
        self.app = app
        self.installer = installer
        self.relauncher = relauncher
        self.show = show
        self.quit = quit
    }

    /// The flow of the running app, from where it is.
    static func current() -> InstallFlow {
        let app = Bundle.main.bundleURL
        return InstallFlow(location: .of(app), app: app)
    }

    /// Asks, moves and hands over when the app is not where it should be, and then tells `finish`
    /// what became of it. `finish` is called once, and when nothing needs to be asked, at once.
    func run(then finish: @escaping @MainActor (Outcome) -> Void) {
        guard location.asksToMove else { return finish(.keepRunning) }
        guard show(.askToMove(location)) == InstallAlert.moveButton else {
            return finish(.keepRunning)
        }

        let installed: URL
        do {
            installed = try installer.install(app)
        } catch let failure as AppInstaller.Failure {
            _ = show(.failed(failure))
            return finish(.keepRunning)
        } catch {
            _ = show(.failed(.copyFailed(reason: error.localizedDescription)))
            return finish(.keepRunning)
        }

        // The new copy is told to wait for the lock this one holds (F-018), so that the two do not
        // both register the shortcut, and this one quits as soon as macOS has opened it.
        relauncher.launch(installed, [LaunchArguments.waitForLock]) { [show, quit] error in
            if let error {
                _ = show(.openFailed(reason: error.localizedDescription))
                finish(.keepRunning)
            } else {
                finish(.movedAway)
                quit()
            }
        }
    }
}
