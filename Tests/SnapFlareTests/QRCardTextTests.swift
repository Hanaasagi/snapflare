import Foundation
import Testing

@testable import SnapFlare

/// What a card shows of what a code says (F-019, M11.3): all of it when it is short, and when it
/// is long its start and end for an address and its start for a text, with the host of an address
/// kept whole and set apart.
@Suite("QRCardText")
struct QRCardTextTests {
    private func text(_ decoded: String) throws -> QRCardText {
        try #require(QRCardText(QRPayload(decoded: decoded)))
    }

    private func roles(_ pieces: [QRCardText.Piece]) -> [QRCardText.Role] {
        pieces.map(\.role)
    }

    // MARK: Short

    @Test("a short address is shown whole, in three pieces: where it goes is set apart")
    func shortLink() throws {
        let card = try text("https://example.com/path?x=1")

        #expect(card.full == card.collapsed)
        #expect(!card.isShortened)
        #expect(card.full.map(\.text) == ["https://", "example.com", "/path?x=1"])
        #expect(roles(card.full) == [.scheme, .host, .rest])
        #expect(card.string == "https://example.com/path?x=1")
    }

    @Test("an address with no path has no piece for it, and the port is part of the host")
    func linkWithoutPath() throws {
        #expect(try text("https://example.com").full.map(\.text) == ["https://", "example.com"])
        #expect(
            try text("http://localhost:8080").full.map(\.text) == ["http://", "localhost:8080"])
        #expect(
            try text("https://example.com?q=1").full.map(\.text) == [
                "https://", "example.com", "?q=1",
            ])
        #expect(
            try text("https://example.com#top").full.map(\.text) == [
                "https://", "example.com", "#top",
            ])
    }

    @Test("what comes before an @ is not the host: the part that decides is set apart")
    func userInformation() throws {
        let card = try text("https://example.com@elsewhere.net/login")

        #expect(card.full.map(\.text) == ["https://", "example.com@", "elsewhere.net", "/login"])
        #expect(roles(card.full) == [.scheme, .rest, .host, .rest])
    }

    @Test("what comes before an @ takes room too: a folded address is still within the room")
    func userInformationTakesRoom() throws {
        let user = String(repeating: "u", count: 40)
        let card = try text("https://\(user)@example.com/" + String(repeating: "p", count: 300))

        #expect(card.isShortened)
        #expect(
            QRCardText.columns(of: card.collapsed.map(\.text).joined())
                <= QRCardText.collapsedColumns)
        #expect(card.collapsed.contains(QRCardText.Piece(text: "example.com", role: .host)))
    }

    @Test("a short text is one piece, as it is said, without the line breaks at its end")
    func shortText() throws {
        let card = try text("Hello, SnapFlare!\n\n")

        #expect(card.full == [QRCardText.Piece(text: "Hello, SnapFlare!", role: .plain)])
        #expect(card.collapsed == card.full)
        #expect(!card.isShortened)
    }

    @Test("a code that could not be read has no text")
    func unreadable() {
        #expect(QRCardText(.unreadable) == nil)
    }

    // MARK: Long

    private static let longPath = "/" + (1...40).map { "segment\($0)" }.joined(separator: "/")

    @Test("a long address keeps its scheme and host whole, and shortens the middle of the rest")
    func longLink() throws {
        let address = "https://example.com" + Self.longPath + "?token=abcdefghijklmnopqrstuvwxyz"
        let card = try text(address)

        #expect(card.isShortened)
        #expect(card.string == address, "all of it is in `full`, and Copy copies all of it")
        #expect(card.collapsed.first == QRCardText.Piece(text: "https://", role: .scheme))
        #expect(card.collapsed[1] == QRCardText.Piece(text: "example.com", role: .host))
        let rest = try #require(card.collapsed.last)
        #expect(rest.role == .rest)
        #expect(rest.text.hasPrefix("/segment1/segment2"))
        #expect(rest.text.hasSuffix("uvwxyz"), "the end of the query is what it asks for")
        #expect(rest.text.contains("…"))
        let shown = card.collapsed.map(\.text).joined()
        #expect(QRCardText.columns(of: shown) <= QRCardText.collapsedColumns)
        // Two parts of the room for the start, one for the end.
        let parts = rest.text.components(separatedBy: "…")
        #expect(parts[0].count > parts[1].count)
    }

    @Test("an address that is just under the room is not shortened, one column more is")
    func linkEdge() throws {
        let head = "https://example.com/"
        let room = QRCardText.collapsedColumns - head.count
        let fits = head + String(repeating: "a", count: room)
        let over = fits + "a"

        #expect(!(try text(fits).isShortened))
        #expect(try text(over).isShortened)
    }

    @Test("a host that leaves next to nothing for the path is set as plain text, shortened")
    func hugeHost() throws {
        let host = String(repeating: "a", count: 120) + ".example.com"
        let card = try text(
            "https://\(host)/a/very/long/path/" + String(repeating: "z", count: 200))

        #expect(card.isShortened)
        #expect(roles(card.collapsed) == [.plain])
        #expect(card.collapsed[0].text.contains("…"))
        #expect(QRCardText.columns(of: card.collapsed[0].text) <= QRCardText.collapsedColumns)
        #expect(card.string.hasPrefix("https://aaaa"))
    }

    @Test("a long text shows its start up to the room of a folded card, then an ellipsis")
    func longText() throws {
        let said = String(repeating: "SnapFlare reads QR codes. ", count: 40)
        let card = try text(said)

        #expect(card.isShortened)
        #expect(card.string == said.trimmingCharacters(in: .whitespaces))
        let shown = card.collapsed[0].text
        #expect(shown.hasSuffix("…"))
        #expect(said.hasPrefix(shown.dropLast().trimmingCharacters(in: .whitespaces)))
        #expect(QRCardText.columns(of: String(shown.dropLast())) <= QRCardText.collapsedColumns)
        #expect(QRCardText.columns(of: String(shown.dropLast())) >= QRCardText.collapsedColumns - 2)
    }

    @Test("Chinese characters take two columns each, so half as many of them are shown")
    func wideCharacters() throws {
        let said = String(repeating: "二维码", count: 100)
        let card = try text(said)
        let shown = String(card.collapsed[0].text.dropLast())

        #expect(card.isShortened)
        #expect(shown.count == QRCardText.collapsedColumns / 2)
        #expect(QRCardText.columns(of: "二维码abc") == 9)
        #expect(QRCardText.columns(of: "ｆｕｌｌ") == 8)
    }

    /// A block of characters that are two columns wide, by its first and its last character.
    struct WideBlock: Sendable, CustomTestStringConvertible {
        let name: String
        let first: UInt32
        let last: UInt32

        var testDescription: String { name }
    }

    @Test(
        "the first and the last character of a block of wide characters are two columns, the next is one",
        arguments: [
            WideBlock(name: "Hangul Jamo", first: 0x1100, last: 0x115F),
            WideBlock(name: "CJK radicals to CJK punctuation", first: 0x2E80, last: 0x303E),
            WideBlock(name: "Kana to Yi", first: 0x3041, last: 0xA4CF),
            WideBlock(name: "Hangul syllables", first: 0xAC00, last: 0xD7A3),
            WideBlock(name: "CJK compatibility ideographs", first: 0xF900, last: 0xFAFF),
            WideBlock(name: "CJK compatibility forms", first: 0xFE30, last: 0xFE6F),
            WideBlock(name: "Full-width forms", first: 0xFF00, last: 0xFF60),
            WideBlock(name: "Full-width signs", first: 0xFFE0, last: 0xFFE6),
            WideBlock(name: "Emoticons and pictographs", first: 0x1F300, last: 0x1F64F),
            WideBlock(name: "Supplemental symbols", first: 0x1F900, last: 0x1F9FF),
            WideBlock(name: "CJK extensions", first: 0x20000, last: 0x3FFFD),
        ])
    func wideBlocks(block: WideBlock) throws {
        let first = String(try #require(Unicode.Scalar(block.first)))
        let last = String(try #require(Unicode.Scalar(block.last)))
        let next = String(try #require(Unicode.Scalar(block.last + 1)))

        #expect(
            QRCardText.columns(of: first) == 2, "the first, U+\(String(block.first, radix: 16))")
        #expect(QRCardText.columns(of: last) == 2, "the last, U+\(String(block.last, radix: 16))")
        #expect(
            QRCardText.columns(of: next) == 1, "the next, U+\(String(block.last + 1, radix: 16))")
    }

    @Test("letters, digits, and accented ones are a column each")
    func narrowCharacters() {
        #expect(QRCardText.columns(of: "aZ9\u{E9}-\u{3A9}") == 6)
    }

    @Test("a text of many short lines shows four of them")
    func manyLines() throws {
        let said = (1...10).map { "line \($0)" }.joined(separator: "\n")
        let card = try text(said)

        #expect(card.isShortened)
        #expect(card.collapsed[0].text == "line 1\nline 2\nline 3\nline 4…")
        #expect(card.full[0].text == said)
    }

    @Test("a text of exactly four lines is not shortened")
    func fourLines() throws {
        let card = try text("a\nb\nc\nd")

        #expect(!card.isShortened)
        #expect(card.collapsed[0].text == "a\nb\nc\nd")
    }

    @Test("a line that is longer than a line of the card takes as many lines as it needs")
    func wrappedLines() throws {
        let line = QRCardText.lineColumns
        // 26 columns are a line: 104 are four lines, and one more is a fifth.
        let four = String(repeating: "a", count: line * QRCardText.collapsedLines)

        #expect(!(try text(four).isShortened))
        #expect(try text(four + "a").isShortened)
        // Two paragraphs of two and a half lines: the first takes three lines, and the second
        // has the fourth, up to the width of a line.
        let first = String(repeating: "a", count: line * 2 + line / 2)
        let second = String(repeating: "b", count: line * 2 + line / 2)
        let card = try text(first + "\n" + second)

        #expect(card.isShortened)
        #expect(
            card.collapsed[0].text == first + "\n" + String(repeating: "b", count: line) + "…")
    }

    @Test("a folded text does not end in blanks before its ellipsis")
    func noBlankBeforeTheEllipsis() throws {
        // Three full lines, 25 columns of the fourth and a blank in its last column, and more.
        let head = String(repeating: "x", count: 78) + String(repeating: "y", count: 25)
        let card = try text(head + " zzz")

        #expect(card.isShortened)
        #expect(card.collapsed[0].text == head + "…")
    }

    @Test("a break in the text starts a line even when the one before is nearly empty")
    func breaksCount() throws {
        let card = try text("a\n" + String(repeating: "b", count: 80))

        // One line, then three lines of 26 columns: the fourth is full, and the rest is left out.
        #expect(card.isShortened)
        #expect(card.collapsed[0].text == "a\n" + String(repeating: "b", count: 78) + "…")
    }

    @Test(
        "the middle of a text is shortened to the room, two parts for the start and one for the end"
    )
    func middle() {
        let shortened = QRCardText.middleShortened(String(repeating: "x", count: 100), columns: 31)

        #expect(
            shortened == String(repeating: "x", count: 20) + "…" + String(repeating: "x", count: 10)
        )
        #expect(QRCardText.middleShortened("short", columns: 31) == "short")
        #expect(QRCardText.middleShortened("12345", columns: 5) == "12345")
        #expect(QRCardText.middleShortened("123456", columns: 5) == "12…56")
    }

    @Test("a wide character is not cut in two at the edge of the room")
    func wideAtTheEdge() {
        // Room 6: five columns are kept, three for the start and two for the end. A character that is two
        // columns wide goes in whole or not at all: "二" fits in the three, "维" does not.
        let shortened = QRCardText.middleShortened("二维码二维码二维码", columns: 6)

        #expect(QRCardText.columns(of: shortened) <= 6)
        #expect(shortened.contains("…"))
        #expect(shortened == "二…码")
    }
}
