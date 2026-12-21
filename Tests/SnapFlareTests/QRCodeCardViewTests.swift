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
    private let threeLines = "one\ntwo\nthree"

    /// The size the card asks for, which is what the overlay gives it.
    private func size(
        _ text: String?, expanded: Bool = false, room: CGFloat = .infinity,
        position: QRCodeCardView.Position? = nil, locale: String = "en"
    ) -> CGSize {
        let model = QRCardModel(scheduler: ManualScheduler())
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
        // Two lines, and the edges of two sheets under them.
        #expect(size(threeLines).height == 60)
        #expect(QRCodeCardView.foldedHeight(lines: 2) == 60)
    }

    @Test("a text of one line wraps to two before it is folded, and is folded at the third")
    func wrappedLinesAreCounted() {
        #expect(size(String(repeating: "word ", count: 10)).height == 54)
        #expect(size(String(repeating: "word ", count: 18)).height == 60)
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
        #expect(size(longText, room: 70).height == 60)
        #expect(size("Hello", room: 10).height == 38)
        #expect(size(longAddress, room: 10).height == 38)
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
        copied: Bool = false, behind: Color = .white
    ) -> RenderedImage? {
        let model = QRCardModel(scheduler: ManualScheduler())
        model.isExpanded = expanded
        if copied { model.copied() }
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
    private func buttonBox(_ place: Int, width: CGFloat = QRCodeCardView.width) -> CGRect {
        let side = QRCodeCardView.buttonSide
        return CGRect(
            x: width - QRCodeCardView.trailing - side * CGFloat(place + 1),
            y: QRCodeCardView.rowInset, width: side, height: side)
    }

    /// The box of the chevron of a card that has `buttons` buttons: before the line, which is
    /// before them.
    private func chevronBox(buttons: Int) -> CGRect {
        buttonBox(buttons - 1).offsetBy(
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
        // ... as large as the drawing is: 20 of the 24 units of 16 points...
        #expect(abs(copy.width - 20.0 / 24 * QRCodeCardView.iconSize) <= 1.5, "\(copy)")
        // ... and each is in the middle of its button.
        for (box, picture) in [(boxes.copy, copy), (boxes.open, open)] {
            #expect(abs(picture.midX - box.midX) <= 1 && abs(picture.midY - box.midY) <= 1)
        }
    }

    @Test("the chevron is in the middle of a button as the others are, and as the picture says")
    func chevronIsInItsButton() throws {
        let image = try #require(render(longAddress))
        let chevron = chevronBox(buttons: 2)

        let ink = try #require(ink(of: image, in: chevron))

        #expect(abs(ink.midX - chevron.midX) <= 1 && abs(ink.midY - chevron.midY) <= 1)
        // A chevron is wider than it is high: 14 by 8 units of 14 points.
        #expect(ink.width > ink.height)
    }

    /// Whether `column` has a dark pixel in `rows`.
    private func hasInk(_ image: RenderedImage, column: Int, rows: Range<Int>) -> Bool {
        rows.contains { row in
            let pixel = image.pixel(column: column, row: row)
            return Int(pixel.red) + Int(pixel.green) + Int(pixel.blue) < 420
        }
    }

    @Test("the chevron points down on a card that is folded, and up on one that is shown all")
    func chevronPoints() throws {
        for text in [longAddress, longText] {
            let folded = try #require(render(text))
            let shown = try #require(render(text, expanded: true))
            for (image, pointsDown) in [(folded, true), (shown, false)] {
                // A link has two buttons, and a text has one, which is Copy.
                let chevron = chevronBox(buttons: text == longAddress ? 2 : 1)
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

    @Test("Copy shows a green check for a moment, and the button is a button of the card")
    func copiedShowsACheck() throws {
        let before = try #require(render("Hello, SnapFlare!"))
        let after = try #require(render("Hello, SnapFlare!", copied: true))
        let box = buttonBox(0)

        func greens(_ image: RenderedImage) -> Int {
            var count = 0
            for row in Int(box.minY)..<Int(box.maxY) {
                for column in Int(box.minX)..<Int(box.maxX) {
                    let pixel = image.pixel(column: column, row: row)
                    if Int(pixel.green) > Int(pixel.red) + 50,
                        Int(pixel.green) > Int(pixel.blue) + 50
                    {
                        count += 1
                    }
                }
            }
            return count
        }

        #expect(greens(before) == 0)
        #expect(greens(after) > 8)
    }

    @Test("a folded text has the edges of two sheets under it, and no other card has")
    func sheetsUnderAFoldedText() throws {
        let folded = try #require(render(longText))
        let shown = try #require(render("one\ntwo"))
        let address = try #require(render(longAddress))
        func edge(_ image: RenderedImage, row: Int) -> Bool {
            image.pixel(column: 150, row: row).red < 235
        }

        #expect(folded.height == 60)
        // The card is 54 high; its edge is the last row of it, and then the sheets: 3 and 6 lower.
        #expect(edge(folded, row: 53), "the card")
        #expect(!edge(folded, row: 54) && !edge(folded, row: 55))
        #expect(edge(folded, row: 56), "the first sheet")
        #expect(!edge(folded, row: 57) && !edge(folded, row: 58))
        #expect(edge(folded, row: 59), "the second sheet")
        // Not under what is shown as it is, and not under an address: it is not a pile.
        #expect(shown.height == 54)
        #expect(address.height == 38)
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

        /// A press and a release of the left button at `point`, which is of the card, from its
        /// top left.
        func click(at point: CGPoint) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: type, location: content.convert(point, to: nil), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                    clickCount: 1, pressure: 1)
                if let event { NSApp.sendEvent(event) }
                settle()
            }
        }
    }

    private func stage(_ text: String?) -> Stage {
        _ = NSApplication.shared
        let model = QRCardModel(scheduler: ManualScheduler())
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

        stage.click(at: middle(of: buttonBox(0)))
        #expect(stage.pressed.copied == 1, "Copy is at the top of a tall card, not in its middle")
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
