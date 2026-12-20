import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The card of a QR code (F-019, M11.3): what can be done with each kind of code, how large the
/// card is for a short content, a long one and one that is shown whole, and that the words and the
/// buttons are drawn. The look of the glass and of the two appearances is for the renders of the
/// review; the material does not draw in a view that is in no window.
@MainActor
@Suite("QRCodeCardView")
struct QRCodeCardViewTests {
    private let longAddress =
        "https://example.com/products/summer-collection/2026/women/dresses?utm_source=newsletter"
        + "&utm_medium=email&utm_campaign=summer-sale&ref=qr-code-on-the-poster-in-the-lobby"
        + "&session=0123456789abcdef0123456789abcdef&token=ZXhhbXBsZS10b2tlbi10aGF0LWdvZXMtb24"
    private var longText: String {
        (1...60).map { "Line \($0) of a long text that a QR code can hold." }.joined(
            separator: "\n")
    }

    /// The size the card asks for, which is what the overlay gives it.
    private func size(
        _ text: String?, expanded: Bool = false, position: QRCodeCardView.Position? = nil
    ) -> CGSize {
        let model = QRCardModel(scheduler: ManualScheduler())
        model.isExpanded = expanded
        let view = QRCodeCardView(
            payload: QRPayload(decoded: text), position: position, model: model)
        let host = NSHostingView(rootView: view.environment(\.locale, Locale(identifier: "en")))
        return host.fittingSize
    }

    // MARK: What can be done

    @Test("a link is copied and opened, a text is copied, and a code that is not read is neither")
    func actions() {
        #expect(
            QRCodeCardView.actions(for: QRPayload(decoded: "https://example.com")) == [
                .copy, .open,
            ])
        #expect(
            QRCodeCardView.actions(for: QRPayload(decoded: "http://example.com/a?b=c")) == [
                .copy, .open,
            ])
        #expect(QRCodeCardView.actions(for: QRPayload(decoded: "Hello, SnapFlare!")) == [.copy])
        #expect(
            QRCodeCardView.actions(for: QRPayload(decoded: "mailto:someone@example.com")) == [.copy]
        )
        #expect(QRCodeCardView.actions(for: QRPayload(decoded: "www.example.com")) == [.copy])
        #expect(QRCodeCardView.actions(for: QRPayload(decoded: nil)).isEmpty)
        #expect(QRCodeCardView.actions(for: QRPayload(decoded: "  \n ")).isEmpty)
    }

    @Test("the numbers of a code are said as they are read: which one, then how many")
    func numbers() {
        #expect(QRCodeCardView.numbers(of: .init(index: 2, count: 3)) == "2 / 3")
        #expect(QRCodeCardView.numbers(of: .init(index: 1, count: 12)) == "1 / 12")
    }

    @Test("a card says which code it is of only when there are several")
    func position() {
        #expect(QRCodeCardView.position(ofCode: 0, in: 1) == nil)
        #expect(QRCodeCardView.position(ofCode: 0, in: 3) == .init(index: 1, count: 3))
        #expect(QRCodeCardView.position(ofCode: 2, in: 3) == .init(index: 3, count: 3))
    }

    // MARK: How large it is

    @Test("a short content makes a small card, no narrower than the least")
    func shortContent() {
        let card = size("Hello, SnapFlare!")

        // 200 points is the least that a card is, by the specification.
        #expect(card.width == 200)
        #expect(card.height > 40 && card.height < 90)
    }

    @Test("a card is as wide as its words, between the least and the most")
    func hugsItsWords() {
        let short = size("https://a.io")
        let middle = size("https://example.com/products/summer")
        let long = size(longAddress)

        // The least is 200 points and the most is 360, by the specification.
        #expect(short.width >= 200)
        #expect(middle.width > short.width)
        #expect(long.width == 360)
        #expect(middle.width <= 360)
    }

    @Test("a card is no wider than its words, however much room it is offered")
    func notWiderThanItsWordsInAWideRoom() throws {
        let model = QRCardModel(scheduler: ManualScheduler())
        let card = QRCodeCardView(payload: QRPayload(decoded: "Hello, SnapFlare!"), model: model)
        let room = card.frame(width: 800, height: 120, alignment: .topLeading)
            .background(Color.white)
        let image = try #require(RenderedImage(room))

        // The button at the right end of the card is the last thing drawn: near 200 points.
        let drawn = try #require(marked(image, from: 0))
        #expect(drawn.upperBound < 220)
    }

    @Test("a long address wraps in the card, in at most four lines")
    func longAddressWraps() {
        let one = size("https://example.com")
        let long = size(longAddress)

        #expect(long.height > one.height)
        // Four lines of the words, with the caption, the button that unfolds, and the room round.
        #expect(long.height < 170)
    }

    @Test("a long text is folded: the first lines, and a button that shows all of it")
    func longTextFolded() {
        let folded = size(longText)
        let two = size("one\ntwo")
        // Unfolded, so that the card does not cut it: four lines are as high as that.
        let four = size("one\ntwo\nthree\nfour", expanded: true)
        let tall = size("one\ntwo\nthree\nfour\nfive\nsix")

        #expect(folded.height > two.height)
        #expect(folded.height < 170)
        // Of many short lines four are shown, and under them the button that unfolds the rest.
        #expect(tall.height > four.height + 10)
        #expect(tall.height < four.height + 60)
    }

    @Test("all of a long content is shown in a part that is no higher than its limit")
    func expandedIsHeldToItsLimit() {
        let folded = size(longText)
        let expanded = size(longText, expanded: true)

        #expect(expanded.height > folded.height)
        // The limit of the words is 220 points, by the specification; the caption, the
        // button and the room round them are the 80 more.
        #expect(expanded.height <= 220 + 80)
        #expect(expanded.height >= 220)
    }

    @Test("a content that is not much is shown whole, as high as it is")
    func expandedShortContent() {
        let text = "one\ntwo\nthree\nfour\nfive\nsix\nseven"
        let folded = size(text)
        let expanded = size(text, expanded: true)

        // Seven lines are more than four, so it can be unfolded, and is not as high as the limit.
        #expect(expanded.height > folded.height)
        #expect(expanded.height < 220 + 80)
    }

    @Test("a content with no more than four lines has no button to unfold it")
    func noButtonWhenItFits() {
        let four = size("one\ntwo\nthree\nfour")
        let five = size("one\ntwo\nthree\nfour\nfive")

        // The fifth line is not shown, and a button is: more than a line more.
        #expect(five.height > four.height + 10)
    }

    @Test("a card says which of the codes it is, in a line of its own that adds no height")
    func positionAddsNoHeight() {
        let alone = size("Hello, SnapFlare!")
        let second = size("Hello, SnapFlare!", position: .init(index: 2, count: 3))

        #expect(second.height == alone.height)
        #expect(second.width >= alone.width)
    }

    @Test("a code that is not read has a card with a note, and no buttons")
    func unreadable() {
        let card = size(nil)

        #expect(card.width >= 200 && card.width <= 360)
        #expect(card.height > 30 && card.height < 110)
    }

    // MARK: What is drawn

    /// The card over white, since the glass and the material draw nothing in a view that is in no
    /// window.
    private func render(
        _ text: String?, position: QRCodeCardView.Position? = nil, scheme: ColorScheme = .light
    ) -> RenderedImage? {
        let model = QRCardModel(scheduler: ManualScheduler())
        let card = QRCodeCardView(
            payload: QRPayload(decoded: text), position: position, model: model)
        return RenderedImage(card.background(Color.white), colorScheme: scheme)
    }

    /// The columns, from `from` on, in which something is drawn that is not the white behind it.
    private func marked(_ image: RenderedImage, from start: Int) -> ClosedRange<Int>? {
        var first: Int?
        var last: Int?
        for column in start..<image.width {
            for row in 6..<(image.height - 6) where image.pixel(column: column, row: row).red < 215
            {
                first = first ?? column
                last = column
                break
            }
        }
        guard let first, let last else { return nil }
        return first...last
    }

    @Test("a link has two buttons at the right, and a text has one")
    func buttonsAreDrawn() throws {
        let link = try #require(render("https://example.com"))
        let text = try #require(render("Hello, SnapFlare!"))

        // The buttons are the last 28 or 58 points of the card, less the room at its right.
        let linkRange = try #require(marked(link, from: link.width - 66))
        let textRange = try #require(marked(text, from: text.width - 66))

        #expect(linkRange.count > 40)
        #expect(textRange.count < 26)
    }

    @Test("the words are drawn, the host of a link darker than the rest of it")
    func hostIsDarker() throws {
        let image = try #require(render("https://example.com/path/to/a/page?with=query"))

        var darkest: [Int: Int] = [:]
        // Down the text line: the first 130 points of the line, where the host is.
        for column in 14..<min(image.width - 70, 300) {
            var least = 255
            for row in 24..<(image.height - 10) {
                least = min(least, Int(image.pixel(column: column, row: row).red))
            }
            darkest[column] = least
        }
        let host = (14..<80).compactMap { darkest[$0] }.min() ?? 255
        let rest =
            ((image.width - 150)..<(image.width - 70)).compactMap { darkest[$0] }.min() ?? 255

        #expect(host < 90)
        #expect(rest > host + 20)
    }

    @Test("which of the codes it is, is drawn at the right of the caption")
    func positionIsDrawn() throws {
        let alone = try #require(render("Hello, SnapFlare!"))
        let second = try #require(render("Hello, SnapFlare!", position: .init(index: 2, count: 3)))

        // The caption is the top line, over the words, and the number is at its right end.
        let frame = CGRect(x: 100, y: alone.height - 24, width: 60, height: 14)
        #expect(second.differences(from: alone, in: frame, tolerance: 30) > 10)
    }

    @Test("the card is drawn in the dark appearance too")
    func darkAppearance() throws {
        let light = try #require(render("Hello, SnapFlare!"))
        let dark = try #require(render("Hello, SnapFlare!", scheme: .dark))

        // The same words, in the colors of the other appearance: not the same pixels.
        let frame = CGRect(x: 0, y: 0, width: light.width, height: light.height)
        #expect(dark.differences(from: light, in: frame, tolerance: 30) > 50)
    }
}
