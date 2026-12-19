import Foundation

/// Asks, every so often, whether the permission is there, for as long as the guide waits for it
/// (F-017), and says so once it is.
///
/// The process that asked for the permission is not told when it is given: for as long as it runs,
/// `CGPreflightScreenCaptureAccess` stays false (the probe waited 25 minutes and turned the switch
/// on and off). A process that has just started reads the truth. So the question is put to a fresh
/// child process of the app (`PermissionPreflight`, `--preflight`), which answers and ends. One
/// question at a time: a child that is slow is waited for, not added to.
@MainActor
final class PermissionPolling {
    /// How often the question is asked, in seconds.
    static let interval: TimeInterval = 1.5

    private let scheduler: any Scheduler
    private let ask: @MainActor () async -> Bool
    private let onAllowed: @MainActor () -> Void
    private var work: ScheduledWork?
    private var isAsking = false
    private var generation = 0

    /// - Parameters:
    ///   - ask: Puts the question and gives the answer. It may take its time, as long as it does
    ///     not hold the main thread while it does (the live one waits for a child process off
    ///     it). False is every answer that is not a yes, a child that did not start or did not
    ///     answer included.
    ///   - onAllowed: Called once, on the main actor, when the answer is yes. The polling has
    ///     stopped by then.
    init(
        scheduler: any Scheduler, ask: @escaping @MainActor () async -> Bool,
        onAllowed: @escaping @MainActor () -> Void
    ) {
        self.scheduler = scheduler
        self.ask = ask
        self.onAllowed = onAllowed
    }

    var isRunning: Bool { work != nil }

    /// Starts asking, the first time after one interval. Does nothing when it is asking already.
    func start() {
        guard work == nil else { return }
        work = scheduler.schedule(after: Self.interval, every: Self.interval) { [weak self] in
            self?.askOnce()
        }
    }

    /// Stops asking. An answer that is still on its way is let go.
    func stop() {
        work?.cancel()
        work = nil
        generation += 1
        isAsking = false
    }

    private func askOnce() {
        guard !isAsking else { return }
        isAsking = true
        let started = generation
        let ask = ask
        Task { @MainActor [weak self] in
            let allowed = await ask()
            guard let self, self.generation == started else { return }
            self.isAsking = false
            if allowed {
                self.stop()
                self.onAllowed()
            }
        }
    }
}

/// The question put to a fresh child process of the app.
enum PreflightChild {
    /// How long the child has to answer, in seconds. A child that takes longer is stopped, and
    /// counts as a no.
    static let timeout: TimeInterval = 3

    /// Whether a fresh process of `executable` says that the permission is there. False for
    /// anything else: no, no answer in time, an answer that cannot be read, a process that did
    /// not start.
    static func isAllowed(executable: URL?, timeout: TimeInterval = timeout) -> Bool {
        guard let executable,
            let output = try? ExternalTool.run(
                executable.path, [LaunchArguments.preflight], timeout: timeout),
            output.status == 0
        else { return false }
        return PermissionPreflight.granted(inOutput: output.text) == true
    }

    /// The question for the app that is running, answered off the main thread.
    static func askForThisApp() async -> Bool {
        let executable = Bundle.main.executableURL
        return await Task.detached(priority: .utility) {
            isAllowed(executable: executable)
        }.value
    }
}
