import Foundation
import Testing

@testable import SnapFlare

/// What a card shows of what a code says (F-019, M11.3): all of it, in pieces that are set each in
/// its own weight and color, with the host of an address set apart when something follows it. How
/// much of it is shown is for the layout of the card: it folds an address to a line and a text to
/// two, where the line ends, and not by a count of letters made here.
@Suite("QRCardText")
struct QRCardTextTests {
    private func text(_ decoded: String) throws -> QRCardText {
        try #require(QRCardText(QRPayload(decoded: decoded)))
    }

    private func roles(_ pieces: [QRCardText.Piece]) -> [QRCardText.Role] {
        pieces.map(\.role)
    }

    // MARK: Addresses

    @Test("an address with a path is in three pieces: where it goes is set apart")
    func linkWithAPath() throws {
        let card = try text("https://example.com/path?x=1")

        #expect(card.full.map(\.text) == ["https://", "example.com", "/path?x=1"])
        #expect(roles(card.full) == [.scheme, .host, .rest])
        #expect(card.string == "https://example.com/path?x=1")
    }

    @Test("a query or a fragment after the host is something after it too: the host is set apart")
    func linkWithAQueryOrAFragment() throws {
        #expect(
            try text("https://example.com?q=1").full.map(\.text) == [
                "https://", "example.com", "?q=1",
            ])
        #expect(
            try text("https://example.com#top").full.map(\.text) == [
                "https://", "example.com", "#top",
            ])
        #expect(roles(try text("https://example.com?q=1").full) == [.scheme, .host, .rest])
    }

    @Test("the port is part of the host")
    func portIsPartOfTheHost() throws {
        let card = try text("http://localhost:8080/admin")

        #expect(card.full.map(\.text) == ["http://", "localhost:8080", "/admin"])
        #expect(roles(card.full) == [.scheme, .host, .rest])
    }

    @Test("an address that is no more than its host is one piece: there is nothing to tell it from")
    func linkWithoutAPath() throws {
        for address in ["https://example.com", "http://localhost:8080", "https://example.com:8443"]
        {
            let card = try text(address)

            #expect(card.full == [QRCardText.Piece(text: address, role: .plain)], "\(address)")
            #expect(card.string == address)
        }
    }

    @Test("what comes before an @ is not the host: the part that decides is set apart")
    func userInformation() throws {
        let card = try text("https://example.com@elsewhere.net/login")

        #expect(card.full.map(\.text) == ["https://", "example.com@", "elsewhere.net", "/login"])
        #expect(roles(card.full) == [.scheme, .rest, .host, .rest])
    }

    @Test("what comes before an @ is set apart from the host also when nothing follows the host")
    func userInformationWithoutAPath() throws {
        let card = try text("https://example.com@elsewhere.net")

        #expect(card.full.map(\.text) == ["https://", "example.com@", "elsewhere.net"])
        #expect(roles(card.full) == [.scheme, .rest, .host])
    }

    @Test("a link that is not cut at :// is one piece, as it is said")
    func linkThatIsNotAnAddress() throws {
        let url = try #require(URL(string: "https://example.com/x"))
        let card = try #require(QRCardText(.link(text: "example.com/x", url: url)))

        #expect(card.full == [QRCardText.Piece(text: "example.com/x", role: .plain)])
    }

    @Test("a long address is all there, and Copy copies all of it")
    func longLinkIsWhole() throws {
        let address =
            "https://example.com/" + (1...80).map { "segment\($0)" }.joined(separator: "/")
            + "?token=abcdefghijklmnopqrstuvwxyz"
        let card = try text(address)

        #expect(card.string == address)
        #expect(roles(card.full) == [.scheme, .host, .rest])
    }

    // MARK: Texts

    @Test("a text is one piece, as it is said, without the line breaks at its end")
    func shortText() throws {
        let card = try text("Hello, SnapFlare!\n\n")

        #expect(card.full == [QRCardText.Piece(text: "Hello, SnapFlare!", role: .plain)])
        #expect(card.string == "Hello, SnapFlare!")
    }

    @Test("a text keeps its line breaks and its blanks inside")
    func textKeepsItsInside() throws {
        let said = "WIFI:T:WPA;S:Home;\n  P:secret;  \n\nH:false;;"

        #expect(try text(said).string == said)
        #expect(try text(said).full.count == 1)
    }

    @Test("a text that is long is all there too")
    func longTextIsWhole() throws {
        let said = String(repeating: "SnapFlare reads QR codes. ", count: 400)

        #expect(try text(said).string == said.trimmingCharacters(in: .whitespaces))
    }

    @Test("Chinese, Japanese and emoji are text like any other")
    func wideCharacters() throws {
        let said = "二维码里的内容 🙂 ｆｕｌｌ"

        #expect(try text(said).string == said)
    }

    // MARK: Folding

    @Test("a code that could not be read has no text")
    func unreadable() {
        #expect(QRCardText(.unreadable) == nil)
    }

    @Test("a card folds an address to a line and a text to two")
    func foldedLines() throws {
        #expect(try text("https://example.com/a?b=c").foldedLines == 1)
        #expect(try text("https://example.com").foldedLines == 1)
        #expect(try text("Hello, SnapFlare!").foldedLines == 2)
        #expect(try text("line 1\nline 2\nline 3").foldedLines == 2)
        #expect(QRCardText.foldedLinesOfALink == 1)
        #expect(QRCardText.foldedLinesOfAText == 2)
    }
}
