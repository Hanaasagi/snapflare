import Foundation
import Testing

/// Guards F-105 assumption 25 and ADR-022 decision 4: the app does not poll the window server.
///
/// In the probe, a query of the window server every 10 ms delayed the events of a dragged window
/// by up to 285 ms. The state of a pin (visible or not, where it is) comes from notifications and
/// from the state machines, never from asking the window server again and again. Two files are
/// allowed to ask it, each for something that is not a pin: `Core/WindowList.swift`, which lists
/// the candidates of window mode once, when a selection session starts (F-002), and
/// `Services/SettingsWindowList.swift`, with which the permission guide follows the window of
/// System Settings while its card is up (F-017, ADR-051): a window of another app, which sends
/// no notification of where it is. This reads the source files, so it proves how the code is
/// written, not how often something runs; the pins' own code never calls the window server at
/// all.
struct WindowServerQueryTests {
    /// The files allowed to ask the window server which windows there are.
    private static let readers = ["Core/WindowList.swift", "Services/SettingsWindowList.swift"]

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

    @Test("Only the two window lists ask the window server about windows")
    func onlyTheWindowListsRead() throws {
        let sources = packageRoot().appendingPathComponent("Sources")
        let files = swiftFiles(under: sources)
        #expect(
            !files.isEmpty, "No Swift files found: the scan would pass without checking anything")

        var callers: [String] = []
        var readerCalls: [String: Int] = [:]
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let calls = WindowServerQueryScan.calls(in: source)
            if let reader = Self.readers.first(where: { file.path.hasSuffix("/" + $0) }) {
                readerCalls[reader] = calls.count
            } else {
                callers += calls.map { "\(file.lastPathComponent):\($0)" }
            }
        }
        for reader in Self.readers {
            #expect(
                readerCalls[reader, default: 0] > 0,
                "\(reader) has no call any more: the scan no longer sees what it guards")
        }
        #expect(
            callers.isEmpty,
            "Do not poll the window server (ADR-022); use a notification or a state machine: \(callers)"
        )
    }

    // MARK: - The scanner itself

    @Test("A query of the window server is reported with its line number")
    func reportsAQuery() {
        let source = """
            func poll() {
                let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
            }
            """
        #expect(
            WindowServerQueryScan.calls(in: source) == [
                "2: let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)"
            ])
    }

    @Test("Every function that reads the window list is a query")
    func everyReaderIsAQuery() {
        for name in [
            "CGWindowListCopyWindowInfo", "CGWindowListCreate",
            "CGWindowListCreateDescriptionFromArray", "CGWindowListCreateImage",
            "CGWindowListCreateImageFromArray",
        ] {
            #expect(WindowServerQueryScan.calls(in: "\(name)(a, b)").count == 1, "\(name)")
        }
    }

    @Test("Comments are ignored")
    func commentsAreIgnored() {
        let source = """
            // never call CGWindowListCopyWindowInfo in a loop
            /// the entries of `CGWindowListCreateDescriptionFromArray`
            """
        #expect(WindowServerQueryScan.calls(in: source).isEmpty)
    }

    @Test("Other code is not a query, not even a window number, a level or the option type")
    func otherCodeIsFine() {
        let source = """
            let level = CGWindowLevelForKey(.floatingWindow)
            let id = kCGNullWindowID
            let number = info[kCGWindowNumber as String]
            let options: CGWindowListOption = [.optionOnScreenOnly]
            panel.windowNumber
            """
        #expect(WindowServerQueryScan.calls(in: source).isEmpty)
    }
}

/// Finds the code that asks the window server which windows there are.
private enum WindowServerQueryScan {
    /// The functions that read the window server. `CGWindowListCreate` is a prefix of three of the
    /// others, so a line is reported once however many of them it names.
    private static let queries = [
        "CGWindowListCopyWindowInfo", "CGWindowListCreate",
        "CGWindowListCreateDescriptionFromArray", "CGWindowListCreateImage",
        "CGWindowListCreateImageFromArray",
    ]

    /// Returns "line: text" for every line of code that names one of them.
    static func calls(in source: String) -> [String] {
        var found: [String] = []
        for (index, line) in source.components(separatedBy: .newlines).enumerated() {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("//") { continue }
            if queries.contains(where: text.contains) {
                found.append("\(index + 1): \(text)")
            }
        }
        return found
    }
}
