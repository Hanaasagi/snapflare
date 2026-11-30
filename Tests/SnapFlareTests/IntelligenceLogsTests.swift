import Foundation
import Testing

/// Guards F-103: what a picture says is never written to a log.
///
/// The detector reads text out of screenshots, and screenshots hold what people keep private. So
/// a log call in `Intelligence/` may only put counts, times, the names of kinds of text and the
/// type of an error in its message. This reads the source files: a new interpolation in such a
/// call fails here until someone has looked at what it holds and put it in `allowed`.
struct IntelligenceLogsTests {
    /// What a log call in `Intelligence/` may interpolate. None of these can hold a text that a
    /// picture holds: they are numbers, a sentence of names that the code made, and the type of
    /// an error.
    private static let allowed: Set<String> = [
        "regions.count", "kinds", "slices.count", "image.width", "image.height",
        "(ContinuousClock.now - started).milliseconds",
        "String(describing: type(of: error))",
    ]

    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    /// The Swift files of `Intelligence/`, in the order of their paths.
    private func sources() throws -> [URL] {
        let directory = packageRoot().appendingPathComponent("Sources/SnapFlare/Intelligence")
        let files =
            (FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "swift" }
        #expect(
            !files.isEmpty, "No Swift files found: the scan would pass without checking anything")
        return files.sorted(by: { $0.path < $1.path })
    }

    @Test("Log calls in Intelligence/ interpolate nothing that can hold what a picture says")
    func logsHoldNoText() throws {
        let files = try sources()
        var all: [String] = []
        var refused: [String] = []
        for file in files {
            let found = LogInterpolations.of(try String(contentsOf: file, encoding: .utf8))
            all += found
            refused += found.filter { !Self.allowed.contains($0) }.map {
                "\(file.lastPathComponent): \($0)"
            }
        }
        #expect(
            !all.isEmpty,
            "The scan found no interpolation in any log call: is it still reading them?")
        #expect(
            refused.isEmpty, "Never log what a picture says (F-103); check, then allow: \(refused)")
    }

    @Test("The scan sees every way of writing in Intelligence/: the one logger is called log")
    func theOnlyLoggerIsCalledLog() throws {
        // The scan reads calls on `log`; a logger with another name, or `print`, would be written
        // to without it looking.
        let elsewhere = #"(?<![A-Za-z0-9_.])(print|debugPrint|dump|NSLog|os_log)\("#
        var strays: [String] = []
        for file in try sources() {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") { continue }
                let otherLogger = code.contains("Logger(") && !code.contains("let log = Logger(")
                if otherLogger || code.range(of: elsewhere, options: .regularExpression) != nil {
                    strays.append("\(file.lastPathComponent): \(code)")
                }
            }
        }
        #expect(
            strays.isEmpty,
            "Write only through `log` (which the scan reads), or teach the scan the new way: \(strays)"
        )
    }

    // MARK: - The scanner itself

    @Test("An interpolation in a log call is reported")
    func reportsAnInterpolation() {
        #expect(LogInterpolations.of(#"log.info("read \(line.text)")"#) == ["line.text"])
    }

    @Test("Every level is looked at, errors too")
    func everyLevel() {
        for level in ["debug", "info", "notice", "trace", "warning", "error", "fault"] {
            #expect(LogInterpolations.of(#"log.\#(level)("x \(a)")"#) == ["a"], "\(level)")
        }
    }

    @Test("What follows the expression, such as the privacy, is not part of it")
    func options() {
        #expect(
            LogInterpolations.of(#"log.info("n \(count, privacy: .public) of \(total)")"#)
                == ["count", "total"])
        #expect(
            LogInterpolations.of(
                #"log.info("t \((a - b).milliseconds, format: .fixed(precision: 0))")"#)
                == ["(a - b).milliseconds"])
    }

    @Test("Brackets and strings inside an interpolation stay in it")
    func nesting() {
        #expect(
            LogInterpolations.of(#"log.error("a \(String(describing: type(of: error)))")"#)
                == ["String(describing: type(of: error))"])
        #expect(
            LogInterpolations.of(#"log.info("a \(names["x"] ?? "y")")"#) == [#"names["x"] ?? "y""#])
    }

    @Test("A string of several lines is read to its end, with every interpolation")
    func multiline() {
        let source = #"""
            log.info(
                """
                a \(first) (\(second)) \
                b \(third)
                """)
            let other = "not \(logged)"
            """#
        #expect(LogInterpolations.of(source) == ["first", "second", "third"])
    }

    @Test("Strings that are not in a log call are not looked at")
    func otherStrings() {
        #expect(LogInterpolations.of(#"let message = "hello \(name)""#).isEmpty)
        #expect(LogInterpolations.of(#"catalog.info("x \(y)")"#).isEmpty)
    }

    @Test("A call that is only mentioned in a comment is not looked at")
    func comments() {
        #expect(LogInterpolations.of(#"// log.info("x \(text)")"#).isEmpty)
    }

    @Test("A call on an object, such as self.log, is looked at")
    func memberCall() {
        #expect(LogInterpolations.of(#"self.log.info("x \(text)")"#) == ["text"])
    }
}

/// Reads the log calls of a source file and says what they interpolate.
private enum LogInterpolations {
    private static let levels = ["debug", "info", "notice", "trace", "warning", "error", "fault"]

    /// The expression of every interpolation in every log call of `source`, in order, without the
    /// options that come after it (`privacy:`, `format:`).
    static func of(_ source: String) -> [String] {
        let code = source.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        let text = Array(code)
        var found: [String] = []
        var index = 0
        while index < text.count {
            if let open = callOpening(in: text, at: index) {
                index = scanCall(text, from: open, into: &found)
            } else {
                index += 1
            }
        }
        return found
    }

    /// The index after the "(" of a log call that starts at `index`, if one does.
    private static func callOpening(in text: [Character], at index: Int) -> Int? {
        if index > 0, text[index - 1].isLetter || text[index - 1].isNumber || text[index - 1] == "_"
        {
            return nil
        }
        for level in levels {
            let call = Array("log.\(level)(")
            if text[index...].starts(with: call) { return index + call.count }
        }
        return nil
    }

    private static func scanCall(
        _ text: [Character], from start: Int, into found: inout [String]
    ) -> Int {
        var depth = 1
        var index = start
        while index < text.count, depth > 0 {
            switch text[index] {
            case "\"":
                index = scanString(text, from: index, into: &found)
                continue
            case "(": depth += 1
            case ")": depth -= 1
            default: break
            }
            index += 1
        }
        return index
    }

    /// Reads the string that starts at `start`, and gives the index after its end.
    private static func scanString(
        _ text: [Character], from start: Int, into found: inout [String]
    ) -> Int {
        let quotes = Array("\"\"\"")
        let multiline = text[start...].starts(with: quotes)
        var index = start + (multiline ? 3 : 1)
        while index < text.count {
            if text[index] == "\\", index + 1 < text.count, text[index + 1] == "(" {
                index = scanInterpolation(text, from: index + 2, into: &found)
            } else if text[index] == "\\" {
                index += 2
            } else if multiline ? text[index...].starts(with: quotes) : text[index] == "\"" {
                return index + (multiline ? 3 : 1)
            } else {
                index += 1
            }
        }
        return index
    }

    /// Reads an interpolation from after its "\(", records its expression, and gives the index
    /// after its ")".
    private static func scanInterpolation(
        _ text: [Character], from start: Int, into found: inout [String]
    ) -> Int {
        var depth = 1
        var index = start
        var expression = ""
        var optionsBegan = false
        while index < text.count {
            let character = text[index]
            if character == "\"" {
                let end = scanString(text, from: index, into: &found)
                if !optionsBegan { expression += String(text[index..<end]) }
                index = end
                continue
            }
            if character == "(" || character == "[" {
                depth += 1
            } else if character == ")" || character == "]" {
                depth -= 1
                if depth == 0 { break }
            } else if character == ",", depth == 1 {
                optionsBegan = true
            }
            if !optionsBegan { expression.append(character) }
            index += 1
        }
        found.append(expression.trimmingCharacters(in: .whitespaces))
        return index + 1
    }
}
