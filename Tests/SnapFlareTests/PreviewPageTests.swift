import CoreGraphics
import Testing

@testable import SnapFlare

/// The made-up page of the previews (F-005, F-103). It does not ship, but the previews of the
/// automatic mosaic lean on what it does: the boxes of the words that a detector would find are
/// where those words are drawn, and the dark page is dark, with light writing on it.
@MainActor
@Suite("PreviewPage")
struct PreviewPageTests {
    /// The rows of the line with the number `index`, counted from the top: more than the writing
    /// takes, and less than the distance to the next line.
    private func rows(ofLine index: Int) -> ClosedRange<Int> {
        let middle = Int(PreviewPage.lineMiddle(index))
        return (middle - 8)...(middle + 8)
    }

    /// The columns, counted from the left, in which a pixel of `rows` is writing: not the color of
    /// the page. Only the part of the page that is the text's own is looked at, between the stripe
    /// on the left and the chart on the right.
    private func writingColumns(
        in page: RenderedImage, rows: ClosedRange<Int>, dark: Bool = false
    ) -> [Int] {
        (20..<460).filter { column in
            rows.contains { page.pixel(column: column, row: $0).isWriting(dark: dark) }
        }
    }

    /// The number of the line that has `fragment`.
    private func line(of fragment: String) throws -> Int {
        try #require(PreviewPage.lines.firstIndex { $0.contains(fragment) })
    }

    // MARK: - The boxes of words

    @Test("words that no line has have no box")
    func noBox() {
        #expect(PreviewPage.box(of: "words that no line has") == nil)
        #expect(PreviewPage.box(of: "") == nil)
    }

    @Test("every one of the words that the previews cover is on the page")
    func sensitiveWordsAreOnThePage() {
        #expect(!PreviewPage.sensitive.isEmpty)
        #expect(PreviewPage.sensitiveBoxes.count == PreviewPage.sensitive.count)
    }

    @Test("a box is as much larger than its words as the padding says, on every side")
    func paddingGrowsEverySide() throws {
        for fragment in PreviewPage.sensitive {
            let bare = try #require(PreviewPage.box(of: fragment, padding: 0))
            let padded = try #require(PreviewPage.box(of: fragment, padding: 5))
            #expect(abs(padded.minX - (bare.minX - 5)) < 0.001)
            #expect(abs(padded.minY - (bare.minY - 5)) < 0.001)
            #expect(abs(padded.width - (bare.width + 10)) < 0.001)
            #expect(abs(padded.height - (bare.height + 10)) < 0.001)
        }
    }

    @Test(
        "the middle of a box is the middle of its line, whatever the padding",
        arguments: [
            ("alex.morgan@example.com", 0), ("4417 1234 5678 9010", 1), ("555 0142 7788", 4),
        ]
    )
    func boxIsOnItsLine(fragment: String, line: Int) throws {
        for padding in [CGFloat(0), 3, 7] {
            let box = try #require(PreviewPage.box(of: fragment, padding: padding))
            #expect(abs(box.midY - PreviewPage.lineMiddle(line)) < 0.001)
        }
    }

    @Test("a later word starts further to the right, and more words are wider")
    func boxesFollowTheWords() throws {
        let name = try #require(PreviewPage.box(of: "Alex Morgan"))
        let mail = try #require(PreviewPage.box(of: "alex.morgan@example.com"))
        let both = try #require(PreviewPage.box(of: "Alex Morgan, alex.morgan@example.com"))
        #expect(name.minX < mail.minX)
        #expect(name.maxX < mail.minX)
        #expect(abs(both.minX - name.minX) < 0.001)
        #expect(abs(both.maxX - mail.maxX) < 1)
        #expect(both.width > mail.width)
    }

    @Test("the box of a whole line begins at the text's left and ends where the writing does")
    func boxOfALine() throws {
        let page = RenderedImage(PreviewPage.shot().image)
        for index in [0, 1, 4, 11] {
            let box = try #require(PreviewPage.box(of: PreviewPage.lines[index], padding: 0))
            let columns = writingColumns(in: page, rows: rows(ofLine: index))
            let first = try #require(columns.first)
            let last = try #require(columns.last)
            #expect(box.minX == 40)
            #expect(abs(Double(first) - box.minX) <= 2)
            #expect(abs(Double(last + 1) - box.maxX) <= 2)
        }
    }

    @Test("the box of words in the middle of a line begins and ends where they are drawn")
    func boxHugsItsWords() throws {
        let page = RenderedImage(PreviewPage.shot().image)
        for fragment in PreviewPage.sensitive {
            let box = try #require(PreviewPage.box(of: fragment, padding: 0))
            let columns = writingColumns(in: page, rows: rows(ofLine: try line(of: fragment)))
            // The space before the words has nothing in it,
            let before = Int(box.minX.rounded(.down))
            #expect(!columns.contains { (before - 3)..<(before - 1) ~= $0 })
            // and the writing in the box begins and ends at the edges of the box.
            let inside = columns.filter { Double($0) >= box.minX - 1 && Double($0) < box.maxX }
            let first = try #require(inside.first)
            let last = try #require(inside.last)
            #expect(abs(Double(first) - box.minX) <= 2)
            #expect(abs(Double(last + 1) - box.maxX) <= 2)
        }
    }

    @Test("with its padding a box holds all of the writing of its words, above and below too")
    func boxHoldsTheWriting() throws {
        let page = RenderedImage(PreviewPage.shot().image)
        for fragment in PreviewPage.sensitive {
            let box = try #require(PreviewPage.box(of: fragment))
            let middle = Int(PreviewPage.lineMiddle(try line(of: fragment)))
            let columns = Int(box.minX + 1)..<Int(box.maxX - 1)
            let inked = ((middle - 14)...(middle + 14)).filter { row in
                columns.contains { page.pixel(column: $0, row: row).isWriting(dark: false) }
            }
            let top = try #require(inked.first)
            let bottom = try #require(inked.last)
            #expect(Double(top) >= box.minY - 1)
            #expect(Double(bottom + 1) <= box.maxY + 1)
            // A box of its own words, not of the lines above and below.
            #expect(box.height < 25)
        }
    }

    // MARK: - The dark page

    @Test("the dark page is dark with light writing; the light page is the other way round")
    func darkPage() throws {
        let light = RenderedImage(PreviewPage.shot().image)
        let dark = RenderedImage(PreviewPage.shot(dark: true).image)
        #expect(dark.width == light.width)
        #expect(dark.height == light.height)

        // The margin right of the chart is the page, and the band at the top is a band on it.
        #expect(light.pixel(column: 790, row: 300).red > 230)
        #expect(dark.pixel(column: 790, row: 300).red < 50)
        #expect(light.pixel(column: 700, row: 20).red > 200)
        #expect(dark.pixel(column: 700, row: 20).red < 80)

        // The writing of the first line: the darkest of the light page, the lightest of the dark.
        let band = rows(ofLine: 0)
        let columns = 40..<400
        let darkest = try #require(
            columns.flatMap { c in band.map { light.pixel(column: c, row: $0).red } }.min())
        let lightest = try #require(
            columns.flatMap { c in band.map { dark.pixel(column: c, row: $0).red } }.max())
        #expect(darkest < 80)
        #expect(lightest > 180)

        // The title, in the band at the top.
        let title = 16...46
        let titleDarkest = try #require(
            columns.flatMap { c in title.map { light.pixel(column: c, row: $0).red } }.min())
        let titleLightest = try #require(
            columns.flatMap { c in title.map { dark.pixel(column: c, row: $0).red } }.max())
        #expect(titleDarkest < 80)
        #expect(titleLightest > 180)

        // The line that the bars of the chart stand on.
        #expect(light.pixel(column: 600, row: 440).red < 100)
        #expect(dark.pixel(column: 600, row: 440).red > 150)
    }

    @Test("the stripe down the side is the same on both pages")
    func stripe() {
        let light = RenderedImage(PreviewPage.shot().image)
        let dark = RenderedImage(PreviewPage.shot(dark: true).image)
        for row in [100, 300, 450] {
            let a = light.pixel(column: 4, row: row)
            let b = dark.pixel(column: 4, row: row)
            #expect(a.red == b.red && a.green == b.green && a.blue == b.blue)
        }
    }

    @Test("a blank page has the band and the stripe and nothing else", arguments: [false, true])
    func blankPage(dark: Bool) {
        let page = RenderedImage(PreviewPage.shot(blank: true, dark: dark).image)
        for index in 0..<PreviewPage.lines.count {
            #expect(writingColumns(in: page, rows: rows(ofLine: index), dark: dark).isEmpty)
        }
        // Where the chart would be.
        #expect(!page.pixel(column: 600, row: 300).isWriting(dark: dark))
        #expect(!page.pixel(column: 600, row: 440).isWriting(dark: dark))
    }

    @Test("the dark page of a retina display is as large again, and as dark")
    func retinaDarkPage() {
        let page = RenderedImage(PreviewPage.shot(scale: 2, dark: true).image)
        #expect(page.width == 1600)
        #expect(page.height == 1000)
        #expect(page.pixel(column: 1580, row: 600).red < 50)
    }
}

extension RenderedImage.Pixel {
    /// A color that is not the one of the page: the writing, on a page that is light with dark
    /// writing, or dark with light writing.
    fileprivate func isWriting(dark: Bool) -> Bool { dark ? red > 100 : red < 200 }
}
