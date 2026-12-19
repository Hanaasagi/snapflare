import AppKit

/// Opens the copy of the app that was just put in Applications, as a new instance of the app next
/// to the one that is running, which then quits (F-016).
@MainActor
struct Relauncher {
    /// Opens the app at `app` with `arguments`, and tells `done` how it went: nil when macOS has
    /// opened it, the error when it has not.
    var launch:
        @MainActor (
            _ app: URL, _ arguments: [String], _ done: @escaping @MainActor (Error?) -> Void
        ) -> Void

    /// How the new copy is opened. It has to be a new instance: another one of the same app is
    /// running, and without this macOS would only bring that one forward. `arguments` is what
    /// the new copy is told, which is to wait for the running one to quit (F-018).
    static func configuration(arguments: [String]) -> NSWorkspace.OpenConfiguration {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = arguments
        return configuration
    }

    static let live = Relauncher { app, arguments, done in
        NSWorkspace.shared.openApplication(
            at: app, configuration: configuration(arguments: arguments)
        ) { _, error in
            Task { @MainActor in done(error) }
        }
    }
}
