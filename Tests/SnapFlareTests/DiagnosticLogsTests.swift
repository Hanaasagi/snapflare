import Foundation
import Testing

/// Guards ADR-011: diagnostic logs exist only in dev (debug) builds.
///
/// A log call at `info` level or below has to sit inside `#if DEBUG`, so that a release build
/// compiles it away. Failures (`error`, `fault`) are logged in every build. This reads the source
/// files, so it proves how the code is written, not what the compiler produced; the compiled
/// result was checked once on the release binary (see ADR-011).
struct DiagnosticLogsTests {
    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    private func swiftFiles(under directory: URL) -> [URL] {
        guard
            let enumerator = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: nil)
        else { return [] }
        return enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .sorted { $0.path < $1.path }
    }

    @Test("Every info-or-lower log call in Sources sits inside #if DEBUG")
    func sourcesLogDiagnosticsInDevBuildsOnly() throws {
        let files = swiftFiles(under: packageRoot().appendingPathComponent("Sources"))
        #expect(
            !files.isEmpty, "No Swift files found: the scan would pass without checking anything")

        var unguarded: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for call in DiagnosticLogScan.unguardedCalls(in: source) {
                unguarded.append("\(file.lastPathComponent):\(call)")
            }
        }
        #expect(unguarded.isEmpty, "Wrap these in #if DEBUG (ADR-011): \(unguarded)")
    }

    // MARK: - The scanner itself

    @Test("A diagnostic log call outside #if DEBUG is reported with its line number")
    func reportsAnUnguardedCall() {
        let source = """
            func capture() {
                log.info("done")
            }
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source) == [#"2: log.info("done")"#])
    }

    @Test("Every level below error is restricted")
    func restrictedLevels() {
        for level in ["info", "notice", "debug", "trace"] {
            #expect(
                DiagnosticLogScan.unguardedCalls(in: "log.\(level)(\"x\")").count == 1, "\(level)")
        }
    }

    @Test("A call inside #if DEBUG is fine, also inside a nested condition")
    func acceptsGuardedCalls() {
        let source = """
            #if DEBUG
                log.info("a")
                #if os(macOS)
                    log.debug("b")
                #endif
                log.notice("c")
            #endif
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source).isEmpty)
    }

    @Test("The branch after #else is compiled in release, so it is not guarded")
    func elseBranchIsNotGuarded() {
        let source = """
            #if DEBUG
            #else
                log.info("release")
            #endif
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source).count == 1)
    }

    @Test("A call after the #endif is not guarded any more")
    func guardEndsAtEndif() {
        let source = """
            #if DEBUG
                log.info("dev")
            #endif
            log.info("everywhere")
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source) == [#"4: log.info("everywhere")"#])
    }

    @Test("Other conditions are not guards")
    func otherConditionsAreNotGuards() {
        let source = """
            #if canImport(AppKit)
                log.info("x")
            #endif
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source).count == 1)
    }

    @Test("error and fault are logged in every build")
    func failuresAreNotRestricted() {
        let source = """
            log.error("a")
            log.fault("b")
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source).isEmpty)
    }

    @Test("Comments are ignored")
    func commentsAreIgnored() {
        let source = """
            // log.info("not code")
            /// log.debug("not code either")
            """
        #expect(DiagnosticLogScan.unguardedCalls(in: source).isEmpty)
    }
}

/// Finds the log calls that a release build would still contain.
private enum DiagnosticLogScan {
    /// The levels below `error`: the ones that ADR-011 keeps out of release builds.
    private static let restrictedCalls = [".info(", ".notice(", ".debug(", ".trace("]

    /// Returns "line: text" for every restricted log call that is not inside `#if DEBUG`.
    static func unguardedCalls(in source: String) -> [String] {
        // One entry per open `#if`: true while its active branch is exactly `#if DEBUG`.
        var regions: [Bool] = []
        var found: [String] = []
        for (index, line) in source.components(separatedBy: .newlines).enumerated() {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("//") {
                continue
            } else if text.hasPrefix("#if ") {
                regions.append(text == "#if DEBUG")
            } else if text.hasPrefix("#elseif") || text == "#else" {
                // A release build compiles these branches.
                if !regions.isEmpty { regions[regions.count - 1] = false }
            } else if text == "#endif" {
                if !regions.isEmpty { regions.removeLast() }
            } else if restrictedCalls.contains(where: text.contains), !regions.contains(true) {
                found.append("\(index + 1): \(text)")
            }
        }
        return found
    }
}
