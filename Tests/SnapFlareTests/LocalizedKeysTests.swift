import Foundation
import Testing

/// Guards the keys of the catalog that are made at run time.
///
/// `LocalizedStringKey("editor.color.\(name)")` does not make the key `editor.color.red`: an
/// interpolation in the literal makes it a format string, `editor.color.%@`, which no catalog has,
/// and the text that is shown is the key itself. The key has to be made from a `String` first. A
/// tooltip or a VoiceOver label with such a key shows nothing wrong in a Preview, so this reads
/// the source files: it proves how the code is written.
struct LocalizedKeysTests {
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

    /// The lines of `source` that make a `LocalizedStringKey` from a literal with an interpolation.
    /// A comment may show how not to do it.
    private func interpolatedKeys(in source: String) throws -> [String] {
        let pattern = try Regex(#"LocalizedStringKey\("[^"\n]*\\\("#)
        return source.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            .map { ($0.offset + 1, $0.element.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.1.hasPrefix("//") && $0.1.contains(pattern) }
            .map { "\($0.0): \($0.1)" }
    }

    @Test("No key in Sources is a LocalizedStringKey made from a literal with an interpolation")
    func sourcesMakeKeysFromStrings() throws {
        let files = swiftFiles(under: packageRoot().appendingPathComponent("Sources"))
        #expect(
            !files.isEmpty, "No Swift files found: the scan would pass without checking anything")

        var found: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in try interpolatedKeys(in: source) {
                found.append("\(file.lastPathComponent):\(line)")
            }
        }
        #expect(found.isEmpty, "Make the key a String first, then a LocalizedStringKey: \(found)")
    }

    @Test("a literal with an interpolation is reported with its line number")
    func reportsAnInterpolatedKey() throws {
        let source = """
            let plain = LocalizedStringKey("editor.color.red")
            let made = LocalizedStringKey("editor.color.\\(name)")
            """
        #expect(
            try interpolatedKeys(in: source)
                == [#"2: let made = LocalizedStringKey("editor.color.\(name)")"#])
    }

    @Test("a key made from a String, or from a plain literal, is fine")
    func acceptsKeysMadeFromStrings() throws {
        let source = """
            let plain = LocalizedStringKey("editor.color.red")
            let made = LocalizedStringKey(key)
            let named = key("editor.color.\\(name)")
            /// Not `LocalizedStringKey("editor.color.\\(name)")`, which is a format string.
            """
        #expect(try interpolatedKeys(in: source).isEmpty)
    }
}
