import Foundation
import Testing

@testable import SnapFlare

/// The helper that runs `ditto` and `codesign` for the move to Applications, and the child of the
/// permission guide. Real tools of macOS, nothing of SnapFlare's.
@Suite("ExternalTool")
struct ExternalToolTests {
    @Test("a tool that succeeds says what it printed")
    func succeeds() throws {
        let output = try ExternalTool.run("/bin/echo", ["hello", "there"], timeout: 10)

        #expect(output.status == 0)
        #expect(output.text == "hello there")
    }

    @Test("a tool that fails gives its status, and what it printed on both of its outputs")
    func fails() throws {
        let output = try ExternalTool.run(
            "/bin/sh", ["-c", "echo on-out; echo on-err 1>&2; exit 3"], timeout: 10)

        #expect(output.status == 3)
        #expect(output.text.contains("on-out"))
        #expect(output.text.contains("on-err"))
    }

    @Test("a tool that does not end is stopped after the time it was given")
    func timesOut() {
        let started = Date()

        #expect(throws: ExternalTool.Failure.timedOut) {
            try ExternalTool.run("/bin/sleep", ["30"], timeout: 0.3)
        }

        #expect(Date().timeIntervalSince(started) < 5)
    }

    @Test("a tool that takes too long is asked to stop first, so that it can tidy up")
    func isAskedFirst() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let marker = folder.url.appendingPathComponent("asked")

        #expect(throws: ExternalTool.Failure.timedOut) {
            try ExternalTool.run(
                "/bin/sh",
                [
                    "-c", "trap 'touch \"$0\"; exit 0' TERM; while :; do sleep 0.05; done",
                    marker.path,
                ],
                timeout: 1.5)
        }

        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    @Test("a tool that ignores the first signal is stopped all the same, and is gone")
    func ignoresTheFirstSignal() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let pidFile = folder.url.appendingPathComponent("pid")

        #expect(throws: ExternalTool.Failure.timedOut) {
            try ExternalTool.run(
                "/bin/sh",
                [
                    "-c", "echo $$ > \"$0\"; trap '' TERM; while :; do sleep 0.05; done",
                    pidFile.path,
                ],
                timeout: 1.5)
        }

        let text = try String(contentsOf: pidFile, encoding: .utf8)
        let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        // A tool that was not stopped must not go on burning the processor after a failed test.
        defer { if pid > 0 { kill(pid, SIGKILL) } }
        #expect(pid > 0)
        #expect(goneWithinThreeSeconds(pid))
    }

    /// Whether the process is gone, polled for up to three seconds. A process that has ended and
    /// was waited for is not found by `kill(pid, 0)`.
    private func goneWithinThreeSeconds(_ pid: pid_t) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if kill(pid, 0) != 0 && errno == ESRCH { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    @Test("a tool that is not there is not started")
    func notThere() {
        do {
            _ = try ExternalTool.run("/nonexistent/snapflare-tool", [], timeout: 10)
            Issue.record("a tool that is not there was run")
        } catch ExternalTool.Failure.notStarted {
            // What a tool that is not there comes to.
        } catch {
            Issue.record("expected the tool not to be started, got \(error)")
        }
    }

    @Test("a tool that prints a lot is not held up by a pipe nobody reads")
    func printsALot() throws {
        let output = try ExternalTool.run(
            "/bin/sh", ["-c", "head -c 400000 /dev/zero | tr '\\0' a"], timeout: 20)

        #expect(output.status == 0)
        #expect(output.text.count == 400_000)
    }

    @Test("a child that outlives the tool does not keep this waiting")
    func childOutlivesTheTool() throws {
        let started = Date()

        let output = try ExternalTool.run("/bin/sh", ["-c", "sleep 4 & echo done"], timeout: 20)

        #expect(output.text == "done")
        #expect(Date().timeIntervalSince(started) < 3)
    }

    @Test("the file of the output is removed, whether the tool ended or was stopped")
    func leavesNothing() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        _ = try ExternalTool.run("/bin/echo", ["x"], timeout: 10, outputFolder: folder.url)
        _ = try? ExternalTool.run("/bin/sleep", ["30"], timeout: 0.2, outputFolder: folder.url)
        _ = try? ExternalTool.run("/nonexistent/tool", [], timeout: 10, outputFolder: folder.url)

        #expect(try folder.fileNames().isEmpty)
    }
}
