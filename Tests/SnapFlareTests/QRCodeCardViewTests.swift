import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The card of a QR code (F-019, M11.3): what can be done with each kind of code, how large the
/// card is for a short content, a folded one and one that is shown whole, that its buttons are one
/// size, and that the words, the buttons and the opaque sheet are drawn in both appearances, and
/// that the buttons are pressed by the mouse. How it looks on a picture is for the renders of the
/// review (L3).
@MainActor
@Suite("QRCodeCardView", MainActorWorkload())
struct QRCodeCardViewTests {
    private let longAddress =
        "https://example.com/products/summer-collection/2026/women/dresses?utm_source=newsletter"
        + "&utm_medium=email&utm_campaign=summer-sale&ref=qr-code-on-the-poster-in-the-lobby"
        + "&session=0123456789abcdef0123456789abcdef&token=ZXhhbXBsZS10b2tlbi10aGF0LWdvZXMtb24"
    private var longText: String {
        (1...60).map { "Line \($0) of a long text that a QR code can hold." }.joined(
            separator: "\n")
    }
    private let threeLines = "one\ntwo\nthree"
    /// Twelve lines of 16 points: tall, and not as tall as the part that scrolls can be.
    private var twelveLines: String {
        (1...12).map { "Line \($0) of the text" }.joined(separator: "\n")
    }

    /// The size the card asks for, which is what the overlay gives it.
    private func size(
        _ text: String?, expanded: Bool = false, room: CGFloat = .infinity,
        position: QRCodeCardView.Position? = nil, locale: String = "en"
    ) -> CGSize {
        let model = QRCardModel()
        model.isExpanded = expanded
        model.availableHeight = room
        let view = QRCodeCardView(
            payload: QRPayload(decoded: text), position: position, model: model)
        let host = NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: locale)))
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

    @Test("the chevron says what it does: Show All on a folded card, Show Less on one shown all")
    func chevronTitle() {
        let english = Locale(identifier: "en")
        let chinese = Locale(identifier: "zh-Hans")

        #expect(QRCodeCardView.chevronTitle(unfolded: false, locale: english) == "Show All")
        #expect(QRCodeCardView.chevronTitle(unfolded: true, locale: english) == "Show Less")
        #expect(QRCodeCardView.chevronTitle(unfolded: false, locale: chinese) == "展开")
        #expect(QRCodeCardView.chevronTitle(unfolded: true, locale: chinese) == "收起")
    }

    @Test("a card says which code it is of only when there are several")
    func position() {
        #expect(QRCodeCardView.position(ofCode: 0, in: 1) == nil)
        #expect(QRCodeCardView.position(ofCode: 0, in: 3) == .init(index: 1, count: 3))
        #expect(QRCodeCardView.position(ofCode: 2, in: 3) == .init(index: 3, count: 3))
    }

    @Test("VoiceOver is told what the card is: the kind of the code, and which one of several")
    func label() {
        let english = Locale(identifier: "en")
        let link = QRPayload(decoded: "https://example.com")
        let text = QRPayload(decoded: "Hello")

        #expect(QRCodeCardView.label(for: link, position: nil, locale: english) == "Link")
        #expect(QRCodeCardView.label(for: text, position: nil, locale: english) == "Text")
        #expect(
            QRCodeCardView.label(for: link, position: .init(index: 2, count: 3), locale: english)
                == "QR code 2 of 3, Link")
        #expect(
            QRCodeCardView.label(for: .unreadable, position: nil, locale: english)
                == QRCodeText.unreadable(locale: english))
        #expect(
            QRCodeCardView.label(for: link, position: nil, locale: Locale(identifier: "zh-Hans"))
                == QRCodeText.kind(of: link, locale: Locale(identifier: "zh-Hans")))
    }

    // MARK: How large it is

    @Test("every card is as wide as the others, whatever it says and however it is shown")
    func oneWidth() {
        let cards = [
            size("https://a.io"), size("Hello"), size(longAddress), size(longText), size(nil),
            size(longAddress, expanded: true), size(longText, expanded: true),
            size(longText, room: 100), size("Hello", locale: "zh-Hans"),
        ]

        #expect(QRCodeCardView.width == 300)
        #expect(cards.map(\.width).allSatisfy { $0 == QRCodeCardView.width })
    }

    @Test("a short content is a row: as high as a button, with the room above and below it")
    func aRow() {
        #expect(QRCodeCardView.foldedHeight(lines: 1) == 38)
        #expect(size("https://example.com").height == 38)
        #expect(size("https://example.com/a/page?with=query").height == 38)
        #expect(size("Hello, SnapFlare!").height == 38)
        #expect(size("Hello, SnapFlare!", position: .init(index: 2, count: 3)).height == 38)
    }

    @Test("an address that is longer than a line is folded to one: it is as high as a short one")
    func addressFoldsToALine() {
        #expect(size(longAddress).height == 38)
    }

    @Test("an address that is shown all wraps, and the card is as high as its lines and no more")
    func addressShownAll() {
        let height = size(longAddress, expanded: true).height

        #expect(height > 38 + 2 * QRCodeCardView.lineHeight)
        // The lines and the room round them, and not a point more.
        let lines = (height - QRCodeCardView.chrome) / QRCodeCardView.lineHeight
        #expect(lines == lines.rounded(), "\(lines) lines")
    }

    @Test("a text of two lines is shown as it is, and one of three is folded to two")
    func textFoldsToTwoLines() {
        #expect(size("one\ntwo").height == 54)
        // Two lines, and nothing under them: folded is as high as it is when it is not.
        #expect(size(threeLines).height == 54)
        #expect(QRCodeCardView.foldedHeight(lines: 2) == 54)
    }

    @Test("a text of one line wraps to two before it is folded, and is folded at the third")
    func wrappedLinesAreCounted() {
        #expect(size(String(repeating: "word ", count: 10)).height == 54)
        #expect(size(String(repeating: "word ", count: 18)).height == 54)
    }

    @Test("a text that is shown all is as high as its lines, up to the limit, and scrolls past it")
    func shownAllIsHeldToItsLimit() {
        #expect(size(threeLines, expanded: true).height == QRCodeCardView.chrome + 3 * 16)
        #expect(size(longText, expanded: true).height == QRCodeCardView.chrome + 220)
        #expect(QRCodeCardView.maxContentHeight == 220)
    }

    @Test("a card that has little room holds less of the content, but never less than two lines")
    func roomHoldsTheContent() {
        #expect(size(longText, expanded: true, room: 150).height == 150)
        #expect(size(longText, expanded: true, room: 100).height == 100)
        #expect(size(longText, expanded: true, room: 1_000).height == 242)
        #expect(size(longText, expanded: true, room: 20).height == 54)
        #expect(QRCodeCardView.contentLimit(room: 150) == 128)
        #expect(QRCodeCardView.contentLimit(room: .infinity) == 220)
        #expect(QRCodeCardView.contentLimit(room: 0) == 32)
    }

    @Test("a content that is shown whole is not changed by the room: it is folded or it is not")
    func roomLeavesTheOthers() {
        #expect(size(longText, room: 70).height == 54)
        #expect(size("Hello", room: 10).height == 38)
        #expect(size(longAddress, room: 10).height == 38)
    }

    @Test("a card in a room that is taller than it is stays as high as it is, and does not fill it")
    func roomDoesNotStretchTheCard() {
        for expanded in [false, true] {
            let model = QRCardModel()
            model.isExpanded = expanded
            let controller = NSHostingController(
                rootView: QRCodeCardView(payload: QRPayload(decoded: threeLines), model: model))

            // 900 points are offered, and the part that scrolls would take 220 of them.
            let asked = controller.sizeThatFits(in: CGSize(width: 300, height: 900))

            #expect(asked.height == size(threeLines, expanded: expanded).height, "\(expanded)")
        }
    }

    @Test("the note of a code that is not read has a sign before it, and room between them")
    func unreadableHasASign() throws {
        let image = try #require(render(nil))

        func inked(_ columns: Range<Int>) -> Bool {
            columns.contains { column in
                (0..<image.height).contains { row in
                    let pixel = image.pixel(column: column, row: row)
                    return Int(pixel.red) + Int(pixel.green) + Int(pixel.blue) < 600
                }
            }
        }
        // The sign is a triangle at the left edge, then there is room, and then the words.
        #expect(inked(14..<24), "the sign")
        #expect(!inked(29..<34), "the room between the sign and the words")
        #expect(inked(40..<60), "the words")
    }

    @Test("a code that is not read has a card with a note, of about a row, and no buttons")
    func unreadableSize() {
        let card = size(nil)

        #expect(card.width == QRCodeCardView.width)
        #expect(card.height >= 38 && card.height <= 70)
    }

    // MARK: What is drawn

    /// The card over `behind`, since the sheet is what is drawn and what is behind it must be
    /// something that can be told from it.
    private func render(
        _ text: String?, expanded: Bool = false, scheme: ColorScheme = .light,
        behind: Color = .white
    ) -> RenderedImage? {
        let model = QRCardModel()
        model.isExpanded = expanded
        let card = QRCodeCardView(payload: QRPayload(decoded: text), model: model)
        return RenderedImage(card.background(behind), colorScheme: scheme)
    }

    /// The smallest box that holds the dark pixels inside `frame`, which is counted from the top
    /// left of the image.
    private func ink(of image: RenderedImage, in frame: CGRect) -> CGRect? {
        var low = (x: Int.max, y: Int.max)
        var high = (x: -1, y: -1)
        for row in Int(frame.minY)..<Int(frame.maxY) {
            for column in Int(frame.minX)..<Int(frame.maxX) {
                let pixel = image.pixel(column: column, row: row)
                guard pixel.alpha > 0, Int(pixel.red) + Int(pixel.green) + Int(pixel.blue) < 420
                else { continue }
                low = (min(low.x, column), min(low.y, row))
                high = (max(high.x, column), max(high.y, row))
            }
        }
        guard high.x >= 0 else { return nil }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x + 1, height: high.y - low.y + 1)
    }

    /// The darkest of the pixels of the columns `columns` and the rows `rows`: the color of the
    /// words there, as far as one pixel to a point shows it.
    private func darkest(_ image: RenderedImage, columns: Range<Int>, rows: Range<Int>) -> Int {
        var least = 255
        for row in rows {
            for column in columns {
                least = min(least, Int(image.pixel(column: column, row: row).red))
            }
        }
        return least
    }

    /// The lightest of the pixels of the columns `columns` and the rows `rows`.
    private func lightest(_ image: RenderedImage, columns: Range<Int>, rows: Range<Int>) -> Int {
        var most = 0
        for row in rows {
            for column in columns {
                most = max(most, Int(image.pixel(column: column, row: row).red))
            }
        }
        return most
    }

    /// The box of the button `place` places in from the end of a row, which is counted from the
    /// top left: 0 is the last, which is Open on the card of a link and Copy on the card of a text.
    /// A card that scrolls has its buttons `gutter` points before the end of the row, for its
    /// scroller.
    private func buttonBox(
        _ place: Int, width: CGFloat = QRCodeCardView.width, gutter: CGFloat = 0
    ) -> CGRect {
        let side = QRCodeCardView.buttonSide
        return CGRect(
            x: width - QRCodeCardView.trailing - gutter - side * CGFloat(place + 1),
            y: QRCodeCardView.rowInset, width: side, height: side)
    }

    /// The box of the chevron of a card that has `buttons` buttons: before the line, which is
    /// before them.
    private func chevronBox(buttons: Int, gutter: CGFloat = 0) -> CGRect {
        buttonBox(buttons - 1, gutter: gutter).offsetBy(
            dx: -(QRCodeCardView.buttonSide + QRCodeCardView.dividerSpace), dy: 0)
    }

    @Test("Copy and Open are one size: the same box, and a picture that is as large in both")
    func buttonsAreOneSize() throws {
        let image = try #require(render("https://example.com"))
        let boxes = (copy: buttonBox(1), open: buttonBox(0))

        let copy = try #require(ink(of: image, in: boxes.copy))
        let open = try #require(ink(of: image, in: boxes.open))

        #expect(boxes.copy.size == boxes.open.size)
        #expect(boxes.copy.width == QRCodeCardView.buttonSide)
        // The pictures are as large as each other, give or take a pixel of the edge...
        #expect(abs(copy.width - open.width) <= 1 && abs(copy.height - open.height) <= 1)
        // ... as large as the drawing is: 20 of the 24 units of 16 points (the size that the
        // bars give a picture is written out here, not read from the card)...
        #expect(abs(copy.width - 20.0 / 24 * 16) <= 1.5, "\(copy)")
        #expect(abs(open.width - 20.0 / 24 * 16) <= 1.5, "\(open)")
        // ... and each is in the middle of its button.
        for (box, picture) in [(boxes.copy, copy), (boxes.open, open)] {
            #expect(abs(picture.midX - box.midX) <= 1 && abs(picture.midY - box.midY) <= 1)
        }
    }

    /// How many pixels of `box` in `image`, which is counted from the top left, are not those of
    /// `icon` drawn alone at `size` in a button of the same box, as the card draws it.
    private func unlike(
        _ icon: EditorIcon, size: CGFloat, in image: RenderedImage, at box: CGRect
    ) -> Int? {
        guard
            let alone = RenderedImage(
                EditorIconView(icon: icon, size: size).foregroundStyle(Color.primary)
                    .frame(width: box.width, height: box.height).background(Color.white))
        else { return nil }
        var count = 0
        for row in 0..<Int(box.height) {
            for column in 0..<Int(box.width) {
                let mine = image.pixel(column: Int(box.minX) + column, row: Int(box.minY) + row)
                let theirs = alone.pixel(column: column, row: row)
                let off = [
                    Int(mine.red) - Int(theirs.red), Int(mine.green) - Int(theirs.green),
                    Int(mine.blue) - Int(theirs.blue),
                ]
                if off.contains(where: { abs($0) > 24 }) { count += 1 }
            }
        }
        return count
    }

    @Test("each button has the picture of its own, drawn as it is drawn alone")
    func buttonsHaveTheirOwnPictures() throws {
        let link = try #require(render("https://example.com"))
        let copy = buttonBox(1)
        let open = buttonBox(0)

        #expect(unlike(.copy, size: 16, in: link, at: copy) == 0, "Copy")
        #expect(unlike(.openLink, size: 16, in: link, at: open) == 0, "Open")
        // The two pictures can be told apart here: the one of the other button is not it.
        #expect((unlike(.copy, size: 16, in: link, at: open) ?? 0) > 20, "Open is not Copy")
        #expect((unlike(.openLink, size: 16, in: link, at: copy) ?? 0) > 20, "Copy is not Open")
    }

    @Test("a chevron has the picture of a chevron, and points down on a card that is folded")
    func chevronHasItsPicture() throws {
        let folded = try #require(render(longAddress))

        #expect(unlike(.chevronDown, size: 14, in: folded, at: chevronBox(buttons: 2)) == 0)
    }

    @Test("the chevron is in the middle of a button as the others are, and as the picture says")
    func chevronIsInItsButton() throws {
        let image = try #require(render(longAddress))
        let chevron = chevronBox(buttons: 2)

        let ink = try #require(ink(of: image, in: chevron))

        #expect(abs(ink.midX - chevron.midX) <= 1 && abs(ink.midY - chevron.midY) <= 1)
        // A chevron is wider than it is high: 14 by 8 units of 24, at 14 points.
        #expect(ink.width > ink.height)
        #expect(abs(ink.width - 14.0 / 24 * 14) <= 1.5, "\(ink)")
    }

    /// Whether `column` has a dark pixel in `rows`.
    private func hasInk(_ image: RenderedImage, column: Int, rows: Range<Int>) -> Bool {
        rows.contains { row in
            let pixel = image.pixel(column: column, row: row)
            return Int(pixel.red) + Int(pixel.green) + Int(pixel.blue) < 420
        }
    }

    @Test("a card that is not folded has no chevron: there is nothing more to show")
    func noChevronOnACardThatIsWhole() throws {
        let link = try #require(render("https://example.com"))
        let text = try #require(render("Hello, SnapFlare!"))

        #expect(ink(of: link, in: chevronBox(buttons: 2)) == nil, "a link")
        #expect(ink(of: text, in: chevronBox(buttons: 1)) == nil, "a text")
    }

    @Test("the chevron points down on a card that is folded, and up on one that is shown all")
    func chevronPoints() throws {
        for text in [longAddress, longText] {
            let folded = try #require(render(text))
            let shown = try #require(render(text, expanded: true))
            for (image, pointsDown) in [(folded, true), (shown, false)] {
                // A link has two buttons, and a text has one, which is Copy. The text that is
                // shown all scrolls, and its buttons are before its scroller.
                let scrolls = text == longText && !pointsDown
                let chevron = chevronBox(
                    buttons: text == longAddress ? 2 : 1,
                    gutter: scrolls ? QRCodeCardView.scrollerGutter : 0)
                let box = try #require(ink(of: image, in: chevron), "\(pointsDown)")
                let middle = Int(box.midX)
                let top = Int(box.minY)..<Int(box.minY) + 2
                let bottom = Int(box.maxY) - 2..<Int(box.maxY)

                // A point is where the two arms meet, in the middle, and the arms are apart at
                // the other end.
                #expect(
                    hasInk(image, column: middle, rows: pointsDown ? bottom : top),
                    "the point: \(pointsDown)")
                #expect(
                    !hasInk(image, column: Int(box.minX) + 1, rows: pointsDown ? bottom : top),
                    "the arm: \(pointsDown)")
            }
        }
    }

    @Test("the host of a link with a path is heavier than the rest of it")
    func hostIsHeavier() throws {
        let image = try #require(render("https://example.com/path/to/a/page?with=query"))

        // "https://" ends before 60 points, the host before 140, and the rest is after it.
        let scheme = darkest(image, columns: 14..<50, rows: 8..<30)
        let host = darkest(image, columns: 62..<130, rows: 8..<30)
        let rest = darkest(image, columns: 145..<185, rows: 8..<30)

        #expect(host < 70, "the host is dark: \(host)")
        #expect(rest > host + 30, "the rest is lighter: \(rest) over \(host)")
        #expect(scheme > host + 30, "so is the scheme: \(scheme) over \(host)")
    }

    /// The first and the last of the columns of `columns`, in which `image` has a pixel darker
    /// than `level` in `rows`: how far the words that are that dark go.
    private func darkExtent(
        _ image: RenderedImage, columns: Range<Int>, rows: Range<Int>, below level: Int = 100
    ) -> ClosedRange<Int>? {
        let dark = columns.filter { column in
            rows.contains { Int(image.pixel(column: column, row: $0).red) < level }
        }
        guard let first = dark.first, let last = dark.last else { return nil }
        return first...last
    }

    @Test("the host of an address is set in a heavier weight than the words round it")
    func hostIsSemibold() throws {
        let image = try #require(render("https://mmmmmmmmmm/p"))
        // The host is the only part of the words that is as dark as that: the rest is lighter.
        let shown = try #require(darkExtent(image, columns: 0..<200, rows: 8..<30))

        func alone(_ weight: Font.Weight) throws -> Int {
            let image = try #require(
                RenderedImage(
                    Text(verbatim: "mmmmmmmmmm")
                        .font(.system(size: QRCodeCardView.fontSize, weight: weight))
                        .foregroundStyle(Color.primary).padding(6).background(Color.white)))
            return try #require(
                darkExtent(image, columns: 0..<image.width, rows: 0..<image.height)
            ).count
        }
        let semibold = try alone(.semibold)
        let regular = try alone(.regular)

        #expect(semibold >= regular + 4, "the weights can be told apart: \(semibold), \(regular)")
        #expect(abs(shown.count - semibold) <= 1, "the host is \(shown.count) wide")
    }

    @Test("an address that is no more than its host is all in one color, as a text is")
    func hostAloneIsNotHeavier() throws {
        let image = try #require(render("https://example.com"))

        let scheme = darkest(image, columns: 14..<50, rows: 8..<30)
        let host = darkest(image, columns: 62..<120, rows: 8..<30)

        #expect(abs(scheme - host) <= 25, "\(scheme) and \(host)")
    }

    @Test("the sheet is opaque in both appearances: what is under it does not show through")
    func sheetIsOpaque() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try #require(render("Hello, SnapFlare!", scheme: scheme, behind: .red))

            // The room at the left of the words, and above them: nothing of the red.
            for (column, row) in [(4, 19), (6, 8), (150, 3), (290, 4)] {
                let pixel = image.pixel(column: column, row: row)
                #expect(pixel.alpha == 255)
                #expect(
                    abs(Int(pixel.red) - Int(pixel.green)) < 6
                        && abs(Int(pixel.green) - Int(pixel.blue)) < 6,
                    "\(scheme) at (\(column), \(row)): \(pixel.red), \(pixel.green), \(pixel.blue)")
            }
            // The corners are round: there the red is seen.
            let corner = image.pixel(column: 0, row: 0)
            #expect(corner.red > 200 && corner.green < 100, "the corner, \(scheme)")
        }
    }

    @Test("the sheet is white in the light appearance and dark in the dark one, with the words")
    func bothAppearances() throws {
        let light = try #require(render("Hello, SnapFlare!"))
        let dark = try #require(render("Hello, SnapFlare!", scheme: .dark))

        #expect(light.pixel(column: 4, row: 19).red > 245)
        #expect(dark.pixel(column: 4, row: 19).red < 70)
        // The words are dark on the white, and light on the dark.
        #expect(darkest(light, columns: 14..<120, rows: 8..<30) < 100)
        #expect(lightest(dark, columns: 14..<120, rows: 8..<30) > 190)
        let frame = CGRect(x: 0, y: 0, width: light.width, height: light.height)
        #expect(dark.differences(from: light, in: frame, tolerance: 30) > 3_000)
    }

    @Test("a card has a hairline round it, that is drawn on the edge of the sheet")
    func hairline() throws {
        let image = try #require(render("Hello, SnapFlare!"))

        // The middle of the top edge, and of the bottom one: a gray line, not white.
        for row in [0, image.height - 1] {
            let pixel = image.pixel(column: 150, row: row)
            #expect(pixel.red < 235 && pixel.red > 150, "row \(row): \(pixel.red)")
        }
    }

    @Test("a folded text is one card with one border: nothing of other sheets is under it")
    func foldedTextIsOneCard() throws {
        let folded = try #require(render(longText, behind: .red))
        let shown = try #require(render("one\ntwo", behind: .red))

        // As high as a text of the same lines that is not folded, and no higher: the last row is
        // the border of the card, and there is no room under it for another one.
        #expect(folded.height == shown.height)
        #expect(folded.height == 54)
        for image in [folded, shown] {
            let border = image.pixel(column: 150, row: image.height - 1)
            #expect(border.red < 235 && border.red > 150, "the border is the last row")
            // The middle of the bottom edge is the card's own, and the rows above it are the
            // sheet: no color of the ground comes between a border and the one under it.
            for row in (image.height - 6)..<(image.height - 1) {
                let pixel = image.pixel(column: 150, row: row)
                #expect(pixel.red > 240 && pixel.green > 240, "row \(row) is the sheet")
            }
        }
    }

    @Test("a code that is not read has a note, with a sign before it")
    func unreadableIsDrawn() throws {
        let image = try #require(render(nil))

        let note = try #require(ink(of: image, in: CGRect(x: 0, y: 4, width: 300, height: 40)))
        #expect(note.width > 100, "the note: \(note)")
        // The sign is at the start of the card, as far in as the words of the others are.
        #expect(note.minX >= QRCodeCardView.leading - 1 && note.minX <= QRCodeCardView.leading + 4)
    }

    @Test("the card is drawn in Simplified Chinese too: the same size, other words")
    func chinese() throws {
        let english = size("Hello, SnapFlare!")
        let chinese = size("Hello, SnapFlare!", locale: "zh-Hans")

        #expect(english == chinese)
        #expect(size(nil, locale: "zh-Hans").width == QRCodeCardView.width)
    }

    // MARK: The mouse

    /// What the buttons of a card were pressed to do.
    @MainActor
    private final class Pressed {
        var copied = 0
        var opened = 0
    }

    private final class Flipped: NSView {
        override var isFlipped: Bool { true }
    }

    /// The card in a window that is not on any screen, put at the top left as the overlay puts it.
    @MainActor
    private struct Stage {
        let window: NSWindow
        let content: NSView
        let host: QRCardHostingView<AnyView>
        let model: QRCardModel
        let pressed: Pressed

        /// Lets the views that are SwiftUI have their sizes, and puts the card at its size.
        func settle() {
            for _ in 0..<6 {
                content.layoutSubtreeIfNeeded()
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.03))
            }
            host.frame = CGRect(origin: .zero, size: host.fittingSize)
            content.layoutSubtreeIfNeeded()
        }

        /// What the card draws, with the views of AppKit that SwiftUI puts in it: the part that
        /// scrolls is one, and the words in it are not in what `ImageRenderer` renders. And how
        /// many pixels there are to a point of the card, which the window of the screen gives.
        func drawn() -> (image: RenderedImage, scale: CGFloat)? {
            host.layoutSubtreeIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                return nil
            }
            host.cacheDisplay(in: host.bounds, to: rep)
            guard let picture = rep.cgImage else { return nil }
            let image = RenderedImage(picture)
            return (image, CGFloat(image.width) / host.bounds.width)
        }

        /// The scroll view that is in the card, if there is one: the part that shows all of a
        /// content that is more than the card has room for.
        var scrollView: NSScrollView? {
            func find(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                for sub in view.subviews {
                    if let found = find(sub) { return found }
                }
                return nil
            }
            return find(host)
        }

        /// The text field that SwiftUI puts in the card for the words that can be selected, which
        /// is there once the words are shown all. It is the field that is selected in, and its
        /// editor is made when it has the keyboard.
        var selectableWords: NSTextField? {
            func find(_ view: NSView) -> NSTextField? {
                if let text = view as? NSTextField { return text }
                for sub in view.subviews {
                    if let found = find(sub) { return found }
                }
                return nil
            }
            return find(host)
        }

        /// A press and a release of the left button at `point`, which is of the card, from its
        /// top left.
        ///
        /// A press on text that can be selected does not return before the button is up, and a
        /// test cannot lift it while it is inside the press: a timer posts the release, so that
        /// a press that missed its button is a test that fails, not one that never ends.
        func click(at point: CGPoint) {
            let location = content.convert(point, to: nil)
            func mouse(_ type: NSEvent.EventType) -> NSEvent? {
                NSEvent.mouseEvent(
                    with: type, location: location, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                    clickCount: 1, pressure: 1)
            }
            guard let down = mouse(.leftMouseDown), let up = mouse(.leftMouseUp) else {
                Issue.record("a press at \(point) could not be made")
                return
            }

            nonisolated(unsafe) let release = up
            let rescue = Timer(timeInterval: 5, repeats: false) { _ in
                MainActor.assumeIsolated { NSApp.postEvent(release, atStart: true) }
            }
            RunLoop.current.add(rescue, forMode: .common)
            NSApp.sendEvent(down)
            rescue.invalidate()
            settle()
            NSApp.sendEvent(up)
            settle()
        }
    }

    private func stage(_ text: String?) -> Stage {
        _ = NSApplication.shared
        let model = QRCardModel()
        let pressed = Pressed()
        let view = QRCodeCardView(
            payload: QRPayload(decoded: text), model: model,
            onCopy: { [pressed] in pressed.copied += 1 },
            onOpen: { [pressed] in pressed.opened += 1 })
        let host = QRCardHostingView(
            rootView: AnyView(view.environment(\.locale, Locale(identifier: "en"))))
        host.sizingOptions = [.intrinsicContentSize]
        host.safeAreaRegions = []
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 400, height: 400),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = Flipped(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        content.addSubview(host)
        window.contentView = content
        window.orderFrontRegardless()
        let stage = Stage(
            window: window, content: content, host: host, model: model, pressed: pressed)
        stage.settle()
        return stage
    }

    /// The middle of a box, which is of the card from its top left.
    private func middle(of box: CGRect) -> CGPoint {
        CGPoint(x: box.midX, y: box.midY)
    }

    @Test("a press on Copy and on Open does what they say, and each only once")
    func buttonsArePressed() {
        let stage = stage(longAddress)
        defer { stage.window.orderOut(nil) }

        stage.click(at: middle(of: buttonBox(1)))
        #expect(stage.pressed.copied == 1 && stage.pressed.opened == 0)
        stage.click(at: middle(of: buttonBox(0)))
        #expect(stage.pressed.copied == 1 && stage.pressed.opened == 1)
    }

    @Test("the last button ends 6 points from the end of the row, and a press past that is nothing")
    func lastButtonEndsSixPointsFromTheEnd() {
        let stage = stage(longAddress)
        defer { stage.window.orderOut(nil) }

        // The row is 300 points wide and Open is the last button: it is 266 to 294, 5 points
        // below the top and 28 high.
        stage.click(at: CGPoint(x: 292, y: 19))
        #expect(stage.pressed.opened == 1, "two points inside the end of Open")

        stage.click(at: CGPoint(x: 296, y: 19))
        #expect(stage.pressed.opened == 1, "two points past it is the room at the end of the row")
        #expect(stage.pressed.copied == 0)
    }

    @Test("the line before the buttons has 9 points to itself, which are not the chevron's")
    func chevronEndsNinePointsBeforeTheButtons() {
        let stage = stage(longAddress)
        defer { stage.window.orderOut(nil) }

        // The buttons begin at 238, and the 9 points before them, 229 to 238, are the line's.
        stage.click(at: CGPoint(x: 232, y: 19))
        #expect(!stage.model.isExpanded, "the room of the line is not a button")

        // The chevron is 28 points wide and ends where that room begins: 201 to 229.
        stage.click(at: CGPoint(x: 226, y: 19))
        #expect(stage.model.isExpanded)
    }

    @Test("a text has one button, and it is Copy: where Open is for a link there is nothing")
    func textHasOneButton() {
        let stage = stage("Hello, SnapFlare!")
        defer { stage.window.orderOut(nil) }

        stage.click(at: middle(of: buttonBox(0)))
        #expect(stage.pressed.copied == 1 && stage.pressed.opened == 0)
        stage.click(at: middle(of: buttonBox(1)))
        #expect(stage.pressed.copied == 1 && stage.pressed.opened == 0)
    }

    @Test("a code that is not read has no buttons: a press where they would be does nothing")
    func unreadableHasNoButtons() {
        let stage = stage(nil)
        defer { stage.window.orderOut(nil) }

        for place in 0...2 { stage.click(at: middle(of: buttonBox(place))) }

        #expect(stage.pressed.copied == 0 && stage.pressed.opened == 0)
        #expect(!stage.model.isExpanded)
    }

    @Test("the chevron shows all of the content and then folds it again, where it was")
    func chevronUnfoldsAndFolds() {
        let stage = stage(longAddress)
        defer { stage.window.orderOut(nil) }
        let chevron = middle(of: chevronBox(buttons: 2))
        let folded = stage.host.frame.height

        stage.click(at: chevron)
        #expect(stage.model.isExpanded)
        #expect(stage.host.frame.height > folded)
        #expect(stage.host.frame.width == QRCodeCardView.width)

        // It points up now, and is in the same place: the same press folds it.
        stage.click(at: chevron)
        #expect(!stage.model.isExpanded)
        #expect(stage.host.frame.height == folded)
        #expect(stage.pressed.copied == 0 && stage.pressed.opened == 0)
    }

    @Test("a card that is shown all keeps its buttons in the first row, where they were")
    func buttonsStayAtTheTop() {
        let stage = stage(longText)
        defer { stage.window.orderOut(nil) }

        stage.click(at: middle(of: chevronBox(buttons: 1)))
        #expect(stage.model.isExpanded)
        #expect(stage.host.frame.height > 100)

        // It scrolls, and the buttons are as far from the end as its scroller needs.
        stage.click(at: middle(of: buttonBox(0, gutter: QRCodeCardView.scrollerGutter)))
        #expect(stage.pressed.copied == 1, "Copy is at the top of a tall card, not in its middle")
    }

    // MARK: The part that scrolls

    @Test("the scroller of a card that scrolls is at the end of the card, where its edge is")
    func scrollerIsAtTheEdgeOfTheCard() throws {
        let stage = stage(longText)
        defer { stage.window.orderOut(nil) }
        #expect(stage.scrollView == nil, "a folded card does not scroll")

        stage.click(at: middle(of: chevronBox(buttons: 1)))
        let scroll = try #require(stage.scrollView)
        let frame = scroll.convert(scroll.bounds, to: stage.content)

        // The part that scrolls begins where the words do and ends where the card does, so that
        // its scroller is the last thing at the end of the card, and not between the words and
        // the buttons. The room above and below the words is round it, so that the scroller has
        // as much room above and below as the words, and clear of the round corners.
        #expect(frame.minX == QRCodeCardView.leading)
        #expect(frame.maxX == QRCodeCardView.width)
        #expect(frame.minY == QRCodeCardView.rowInset + QRCodeCardView.textInset)
        #expect(frame.height == QRCodeCardView.maxContentHeight)
        #expect(stage.host.frame.height == QRCodeCardView.chrome + QRCodeCardView.maxContentHeight)
    }

    @Test("the buttons of a card that scrolls are before its scroller, and clear of the widest one")
    func buttonsAreClearOfTheScroller() throws {
        let stage = stage(longText)
        defer { stage.window.orderOut(nil) }
        stage.click(at: middle(of: chevronBox(buttons: 1)))

        // The room at the end of the buttons holds a scroller of the kind that takes room (the
        // one of a mouse), so that the scroller of any kind does not cover the last button.
        let widest = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
        #expect(QRCodeCardView.trailing + QRCodeCardView.scrollerGutter >= widest)

        // And it is the buttons that are before it, as drawn: the last of them ends where the
        // room begins, and nothing of the card is drawn in the room, in the row of the buttons.
        let (image, scale) = try #require(stage.drawn())
        func inked(_ frame: CGRect) -> CGRect? {
            ink(
                of: image,
                in: CGRect(
                    x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale,
                    height: frame.height * scale))
        }
        let last = buttonBox(0, gutter: QRCodeCardView.scrollerGutter)
        #expect(inked(last) != nil, "Copy is drawn where the room for the scroller begins")
        // Not the corner of the card, which has its border there, and not the last two points.
        let room = CGRect(
            x: last.maxX, y: QRCodeCardView.cornerRadius,
            width: QRCodeCardView.width - 2 - last.maxX,
            height: last.maxY - QRCodeCardView.cornerRadius - 2)
        #expect(QRCodeCardView.width - last.maxX >= widest)
        #expect(inked(room) == nil, "\(String(describing: inked(room)))")

        stage.click(at: middle(of: buttonBox(0, gutter: QRCodeCardView.scrollerGutter)))
        #expect(stage.pressed.copied == 1)
        // The chevron is before the line, and takes the press where it is now.
        stage.click(at: middle(of: chevronBox(buttons: 1, gutter: QRCodeCardView.scrollerGutter)))
        #expect(!stage.model.isExpanded, "the chevron folds the card again")
        #expect(stage.scrollView == nil)
    }

    @Test("the words of a card that scrolls end before its buttons: nothing runs under them")
    func wordsStopBeforeTheButtons() throws {
        let stage = stage(longText)
        defer { stage.window.orderOut(nil) }
        stage.click(at: middle(of: chevronBox(buttons: 1)))
        let (image, scale) = try #require(stage.drawn())

        func inked(_ frame: CGRect) -> CGRect? {
            ink(
                of: image,
                in: CGRect(
                    x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale,
                    height: frame.height * scale))
        }
        // Under the buttons, from the line before them to the end of the card, there are only
        // words if they run under the buttons. Not the first row, in which the buttons are.
        let chevron = chevronBox(buttons: 1, gutter: QRCodeCardView.scrollerGutter)
        let below = CGRect(
            x: chevron.minX, y: 40, width: QRCodeCardView.width - chevron.minX, height: 190)
        #expect(inked(below) == nil, "\(String(describing: inked(below)))")
        // And there are words where the card has room for them.
        let words = CGRect(x: QRCodeCardView.leading, y: 40, width: chevron.minX - 24, height: 190)
        #expect(inked(words) != nil)
    }

    @Test("the first line of a card that scrolls is in the middle of the first button, as before")
    func firstLineIsInTheMiddleOfTheButtons() throws {
        let stage = stage(longText)
        defer { stage.window.orderOut(nil) }
        stage.click(at: middle(of: chevronBox(buttons: 1)))
        let (image, scale) = try #require(stage.drawn())

        // The first line is 16 points high, from 11 to 27 (the row inset and the room round
        // the words); the second one is below it.
        let line = CGRect(x: 12 * scale, y: 5 * scale, width: 180 * scale, height: 22 * scale)
        let first = try #require(ink(of: image, in: line))

        #expect(abs(first.midY / scale - buttonBox(0).midY) <= 3, "\(first)")
    }

    @Test(
        "the words of a card that can be selected are selected in a field editor, which is a field")
    func selectableWordsAreAFieldEditor() throws {
        for text in [longText, twelveLines] {
            let stage = stage(text)
            defer { stage.window.orderOut(nil) }
            stage.click(at: middle(of: chevronBox(buttons: 1)))
            #expect(!stage.window.hasFieldEditorFocus, "nothing has the keyboard yet")

            // What the window leaves its shortcuts for is a field editor: the one that the words
            // are selected in, so that ⌘C copies what is selected in them, and not the picture.
            // (That a press gives them the keyboard is what the system does, and is for L4.)
            let words = try #require(stage.selectableWords)
            #expect(words.isSelectable && !words.isEditable)
            words.selectText(nil)
            let editor = try #require(words.currentEditor() as? NSTextView)
            #expect(editor.isFieldEditor)
            editor.setSelectedRange(NSRange(location: 0, length: 12))

            #expect(stage.window.hasFieldEditorFocus)
            #expect(stage.window.firstResponder === editor)
            #expect(editor.selectedRange().length == 12)
        }
    }

    @Test("a card that is shown all and has room for all of it does not scroll, and has no gutter")
    func aCardThatFitsDoesNotScroll() {
        let stage = stage(twelveLines)
        defer { stage.window.orderOut(nil) }
        let folded = stage.host.frame.height

        stage.click(at: middle(of: chevronBox(buttons: 1)))

        #expect(stage.model.isExpanded)
        #expect(stage.scrollView == nil, "twelve lines are 192 points, and fit")
        #expect(stage.host.frame.height == QRCodeCardView.chrome + 12 * 16)
        #expect(stage.host.frame.height > folded)
        // The buttons did not move: the same press folds the card, and then Copy is pressed.
        stage.click(at: middle(of: chevronBox(buttons: 1)))
        #expect(!stage.model.isExpanded)
        stage.click(at: middle(of: buttonBox(0)))
        #expect(stage.pressed.copied == 1)
    }

    @Test("a card that has too little room for all of its words scrolls them, and only then")
    func roomMakesItScroll() {
        let stage = stage(twelveLines)
        defer { stage.window.orderOut(nil) }
        stage.model.availableHeight = 120
        stage.click(at: middle(of: chevronBox(buttons: 1)))

        #expect(stage.scrollView != nil)
        #expect(stage.host.frame.height == 120)

        stage.model.availableHeight = .infinity
        stage.settle()
        #expect(stage.scrollView == nil)
        #expect(stage.host.frame.height == QRCodeCardView.chrome + 12 * 16)
    }

    @Test("the buttons take the first click: the card is in a window that is not the key one")
    func firstClick() {
        let stage = stage(longAddress)
        defer { stage.window.orderOut(nil) }

        #expect(!stage.window.isKeyWindow)
        #expect(stage.host.acceptsFirstMouse(for: nil))
        stage.click(at: middle(of: buttonBox(0)))
        #expect(stage.pressed.opened == 1)
    }
}
