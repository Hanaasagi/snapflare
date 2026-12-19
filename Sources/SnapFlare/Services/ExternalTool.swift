import Foundation

/// Runs a command-line tool of macOS and waits for it, for no longer than a time it is given.
///
/// What the tool prints goes to a file, not to a pipe, so that a tool that prints a lot, or a
/// child of it that outlives it, can neither fill a pipe nobody reads nor keep this waiting.
enum ExternalTool {
    struct Output: Equatable {
        let status: Int32
        /// What the tool printed, on its standard output and its standard error together.
        let text: String
    }

    enum Failure: Error, Equatable, LocalizedError {
        case notStarted(String)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .notStarted(let reason): return reason
            case .timedOut: return "it took too long"
            }
        }
    }

    /// Runs `executable` with `arguments`. When it has not ended after `timeout` seconds it is
    /// stopped (with a signal it can handle first, then one it cannot) and `timedOut` is thrown.
    /// What it prints is kept in `outputFolder` while it runs, and removed after.
    static func run(
        _ executable: String, _ arguments: [String], timeout: TimeInterval,
        outputFolder: URL = FileManager.default.temporaryDirectory
    ) throws -> Output {
        let log = outputFolder.appendingPathComponent("snapflare-tool-\(UUID().uuidString).log")
        guard FileManager.default.createFile(atPath: log.path, contents: nil) else {
            throw Failure.notStarted("a file for the output could not be made")
        }
        defer { try? FileManager.default.removeItem(at: log) }
        let sink = try FileHandle(forWritingTo: log)
        defer { try? sink.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = sink
        process.standardError = sink
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        do {
            try process.run()
        } catch {
            throw Failure.notStarted(error.localizedDescription)
        }

        if ended.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if ended.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = ended.wait(timeout: .now() + 2)
            }
            throw Failure.timedOut
        }
        let data = (try? Data(contentsOf: log)) ?? Data()
        return Output(
            status: process.terminationStatus,
            text: String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
