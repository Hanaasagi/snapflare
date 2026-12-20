import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What a QR code says and how it is told: a link, a text, or nothing that could be read (F-019,
/// M11.3), and the order in which the codes of a picture are put.
@Suite("QRCode")
struct QRCodeTests {
    // MARK: What it says

    @Test(
        "an http or https address with a host is a link, in any case, with a port, a path, a query",
        arguments: [
            "https://example.com",
            "http://example.com",
            "HTTPS://EXAMPLE.COM/Path?Query=1#frag",
            "https://example.com:8443/a/b?c=d&e=f",
            "http://localhost:8080",
            "http://192.168.1.1/admin",
            "https://user@example.com/",
            "https://qr.alipay.com/fkx12345",
        ])
    func links(text: String) {
        guard case .link(let said, let url) = QRPayload(decoded: text) else {
            Issue.record("\(text) is not a link")
            return
        }
        #expect(said == text)
        #expect(url.absoluteString == text)
    }

    @Test("a link is told by what is in it, not by what surrounds it: blanks round it go")
    func linkWithBlanksAround() {
        let payload = QRPayload(decoded: "  \nhttps://example.com/a  \n")

        #expect(
            payload
                == .link(text: "https://example.com/a", url: URL(string: "https://example.com/a")!))
    }

    @Test(
        "everything else is text, and is not opened",
        arguments: [
            "Hello, SnapFlare!",
            "example.com",
            "www.example.com",
            "ftp://example.com/file",
            "mailto:me@example.com",
            "tel:+8613800000000",
            "sms:10086?body=hi",
            "WIFI:T:WPA;S:Home;P:secret;;",
            "BEGIN:VCARD\nVERSION:3.0\nFN:Someone\nEND:VCARD",
            "weixin://wxpay/bizpayurl?pr=abc",
            "javascript:alert(1)",
            "data:text/html,<b>x</b>",
            "https://",
            "https:///path",
            "http://",
            "https://exa mple.com",
            "see https://example.com",
            "https://example.com\nhttps://example.org",
            "12345",
        ])
    func texts(text: String) {
        #expect(QRPayload(decoded: text) == .text(text), "\(text)")
    }

    @Test(
        "an address with a blank of any kind in it is text: the system's URL takes some of them",
        arguments: [
            "https://example.com/a\u{3000}b",  // an ideographic space
            "https://example.com/a\u{00A0}b",  // a no-break space
            "https://example.com/a\u{2028}b",  // a line separator
            "https://example.com/a\u{2003}b",  // an em space
        ])
    func otherKindsOfSpace(text: String) {
        #expect(QRPayload(decoded: text) == .text(text), "\(text.debugDescription)")
    }

    @Test("a text is kept as it is said, with its blanks, since Copy copies what the code says")
    func textKeepsItsBlanks() {
        #expect(QRPayload(decoded: "  a b \n") == .text("  a b \n"))
    }

    @Test("a code that says nothing, or nothing that can be read, is unreadable")
    func unreadable() {
        #expect(QRPayload(decoded: nil) == .unreadable)
        #expect(QRPayload(decoded: "") == .unreadable)
        #expect(QRPayload(decoded: " \n\t ") == .unreadable)
    }

    @Test(
        "Copy gives all of what it says, Open the address, and a code that is not read gives none")
    func whatTheButtonsUse() {
        let link = QRPayload(decoded: "https://example.com/a?b=c")
        let text = QRPayload(decoded: "Hello")

        #expect(link.copyText == "https://example.com/a?b=c")
        #expect(link.url == URL(string: "https://example.com/a?b=c"))
        #expect(text.copyText == "Hello")
        #expect(text.url == nil)
        #expect(QRPayload.unreadable.copyText == nil)
        #expect(QRPayload.unreadable.url == nil)
    }

    // MARK: Order

    private func code(_ text: String, _ x: Double, _ y: Double, _ side: Double = 100) -> QRCode {
        QRCode(
            payload: QRPayload(decoded: text), rect: CGRect(x: x, y: y, width: side, height: side))
    }

    @Test("codes are read from the top row to the bottom one, and from left to right in a row")
    func readingOrder() {
        let codes = [
            code("d", 400, 300), code("b", 300, 10), code("a", 20, 12), code("c", 20, 290),
        ]

        let texts = QRCode.arranged(codes).map { $0.payload.copyText }

        #expect(texts == ["a", "b", "c", "d"])
    }

    @Test("a code a few points higher than its neighbour is in the same row, not above it")
    func rowsHaveSomeGive() {
        // The left one is 30 points lower, which is less than half of 100.
        let codes = [code("right", 300, 10), code("left", 20, 40)]

        #expect(QRCode.arranged(codes).map { $0.payload.copyText } == ["left", "right"])
    }

    @Test("a code that is more than half a code lower is in the next row; half is still the same")
    func rowsEnd() {
        // Half of 100 lower is the edge: it is in the row, one point more is not.
        let same = [code("right", 300, 10), code("left", 20, 60)]
        let next = [code("right", 300, 10), code("left", 20, 61)]

        #expect(QRCode.arranged(same).map { $0.payload.copyText } == ["left", "right"])
        #expect(QRCode.arranged(next).map { $0.payload.copyText } == ["right", "left"])
    }

    @Test("the same code seen twice is one; two codes that say the same in two places are two")
    func duplicates() {
        let codes = [
            code("a", 100, 100), code("a", 104, 103), code("a", 500, 100), code("b", 102, 101),
        ]

        let arranged = QRCode.arranged(codes)

        #expect(arranged.count == 3)
        #expect(arranged.filter { $0.payload.copyText == "a" }.count == 2)
        #expect(arranged.filter { $0.payload.copyText == "b" }.count == 1)
    }

    @Test("boxes that only touch, or overlap by a little, are different codes")
    func neighboursAreNotDuplicates() {
        let codes = [code("a", 0, 0), code("a", 90, 0)]

        #expect(QRCode.arranged(codes).count == 2)
    }

    @Test("a small box that is inside a large one and says the same is the code seen twice")
    func smallInsideLarge() {
        let codes = [code("a", 0, 0, 100), code("a", 40, 40, 20)]

        #expect(QRCode.arranged(codes).count == 1)
    }

    @Test(
        "the height that makes a row is the taller code's: a small code beside a tall one is in it")
    func rowsGoByTheTallerCode() {
        // The small code's middle is 30 lower than the tall one's: that is less than half of the
        // taller (50), and more than half of the smaller (10).
        let codes = [code("tall", 300, 0, 100), code("small", 20, 70, 20)]

        #expect(QRCode.arranged(codes).map { $0.payload.copyText } == ["small", "tall"])
    }

    @Test("no codes is no codes")
    func nothing() {
        #expect(QRCode.arranged([]).isEmpty)
    }
}
