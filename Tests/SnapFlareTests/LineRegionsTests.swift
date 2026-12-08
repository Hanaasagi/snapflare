import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

struct LineRegionsTests {
    /// A picture of 1000 × 500 points, which is also the frame of the lines.
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 500)
    private var outset: CGFloat { DetectionGeometry.outset }

    private func regions(
        _ lines: [any RecognizedLine], frame: CGRect? = nil, bounds: CGRect? = nil,
        now: Date = .now, names: any NameRecognizing = NoNames()
    ) -> [SensitiveRegion] {
        LineRegions.regions(
            in: lines, frame: frame ?? self.bounds, bounds: bounds ?? self.bounds, now: now,
            names: names)
    }

    @Test("The region is where the characters of the match are, and the words before it stay out")
    func onlyTheValue() throws {
        let line = UniformLine(
            text: "手机号：13812345678", box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05))
        let found = regions([line])
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.phoneNumber])
        // 4 of 15 characters are the label; the value is the other 11.
        let value = CGRect(x: 180, y: 100, width: 220, height: 25)
        #expect(
            region.rect.isClose(to: value.insetBy(dx: -outset, dy: -outset)), "\(region.rect)")
    }

    @Test("A line that cannot say where the match is gives the whole line")
    func wholeLineWithoutAnExactPlace() throws {
        let line = FixedLine(
            text: "手机号：13812345678", box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05))
        let region = try #require(regions([line]).first)
        let whole = CGRect(x: 100, y: 100, width: 300, height: 25)
        #expect(region.rect.isClose(to: whole.insetBy(dx: -outset, dy: -outset)))
    }

    @Test("A place without size is no place: the whole line is covered instead")
    func emptyPlaceFallsBack() throws {
        let line = FixedLine(
            text: "13812345678", box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05),
            exact: CGRect(x: 0.2, y: 0.2, width: 0, height: 0.05))
        let region = try #require(regions([line]).first)
        #expect(region.rect.width > 300)
    }

    @Test("A line without a place at all gives no region")
    func noPlace() {
        let line = FixedLine(text: "13812345678", box: .zero)
        #expect(regions([line]).isEmpty)
    }

    @Test("The frame of a band places the lines of it in the picture")
    func bandFrame() throws {
        // A band of 1000 × 125 points, 250 points down a picture of 1000 × 500.
        let band = CGRect(x: 0, y: 250, width: 1000, height: 125)
        let line = FixedLine(
            text: "13812345678", box: CGRect(x: 0, y: 0.5, width: 1, height: 0.25))
        let region = try #require(regions([line], frame: band).first)
        let expected = CGRect(x: 0, y: 312.5, width: 1000, height: 31.25)
        #expect(
            region.rect.isClose(to: expected.insetBy(dx: -outset, dy: -outset).intersection(bounds))
        )
    }

    @Test("Regions are cut down to the picture")
    func clipped() throws {
        let line = FixedLine(
            text: "13812345678", box: CGRect(x: 0, y: 0, width: 0.25, height: 0.0625))
        let region = try #require(regions([line]).first)
        #expect(region.rect.minX == 0)
        #expect(region.rect.minY == 0)
    }

    @Test("Matches that are closer than the outset on both sides are one region")
    func closeMatchesAreOne() {
        // 23 characters of 2.5 points each: the comma between the numbers is 2.5 points wide.
        let line = UniformLine(
            text: "13812345678,13987654321",
            box: CGRect(x: 0.1, y: 0.2, width: 0.0575, height: 0.05))
        let found = regions([line])
        #expect(found.count == 1)
        #expect(found.first?.categories == [.phoneNumber])
    }

    @Test("Matches that are further apart stay two regions")
    func farMatchesAreTwo() {
        let line = UniformLine(
            text: "13812345678,13987654321", box: CGRect(x: 0.1, y: 0.2, width: 0.46, height: 0.05))
        #expect(regions([line]).count == 2)
    }

    @Test("Every line is looked at, and a line with nothing in it gives nothing")
    func severalLines() {
        let lines: [any RecognizedLine] = [
            UniformLine(text: "客户备注 加急处理", box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.05)),
            UniformLine(
                text: "邮箱 a@example.com", box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05)),
            UniformLine(
                text: "手机 13812345678", box: CGRect(x: 0.1, y: 0.4, width: 0.3, height: 0.05)),
        ]
        let found = regions(lines)
        #expect(found.map(\.categories) == [[.email], [.phoneNumber]])
        #expect(found[0].rect.minY < found[1].rect.minY)
    }

    @Test("The day that is given decides which ID numbers are regions")
    func nowIsPassedOn() {
        let line = FixedLine(
            text: "110105204912310018", box: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05))
        #expect(regions([line], now: Date(timeIntervalSince1970: 0)).isEmpty)
        #expect(
            regions([line], now: Date(timeIntervalSince1970: 2_600_000_000)).map(\.categories)
                == [[.idNumber]])
    }

    @Test("No lines, no regions")
    func noLines() {
        #expect(regions([]).isEmpty)
    }

    // MARK: A value in a line of its own

    @Test("A value in a line of its own is a region of the kind that its label says")
    func labelAndValueInTwoLines() throws {
        // A name has no form that a rule could find: only the label says what it is.
        let lines: [any RecognizedLine] = [
            FixedLine(text: "联系人", box: CGRect(x: 0.036, y: 0.2, width: 0.06, height: 0.04)),
            FixedLine(text: "林晓宁", box: CGRect(x: 0.13, y: 0.2, width: 0.06, height: 0.04)),
        ]
        let found = regions(lines)
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.name])
        let value = CGRect(x: 130, y: 100, width: 60, height: 20)
        #expect(region.rect.isClose(to: value.insetBy(dx: -outset, dy: -outset)), "\(region.rect)")
    }

    @Test("The regions of the text and the regions of the labels are both there")
    func textAndLabels() {
        let lines: [any RecognizedLine] = [
            UniformLine(
                text: "手机：13812345678", box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.04)),
            FixedLine(text: "联系人", box: CGRect(x: 0.036, y: 0.2, width: 0.06, height: 0.04)),
            FixedLine(text: "林晓宁", box: CGRect(x: 0.13, y: 0.2, width: 0.06, height: 0.04)),
        ]
        #expect(regions(lines).map(\.categories) == [[.phoneNumber], [.name]])
    }

    @Test("A value that its label says is of another kind than the text of it is both")
    func aValueOfAnotherKindIsKept() {
        // A number that a rule of the text takes for a phone number, after a label of passwords.
        let lines: [any RecognizedLine] = [
            FixedLine(text: "Password", box: CGRect(x: 0.036, y: 0.2, width: 0.06, height: 0.04)),
            FixedLine(text: "13812345678", box: CGRect(x: 0.13, y: 0.2, width: 0.08, height: 0.04)),
        ]
        let kinds = Set(regions(lines).flatMap(\.categories))
        #expect(kinds == [.phoneNumber, .secret])
    }

    @Test("A value of which a rule of the text found only a part is covered whole")
    func aValueIsCoveredWhole() {
        // The rule of the text finds the number after "(86) "; the label says that the whole
        // line is the value.
        let lines: [any RecognizedLine] = [
            FixedLine(text: "电话", box: CGRect(x: 0.036, y: 0.2, width: 0.04, height: 0.04)),
            UniformLine(
                text: "(86) 138 1234 5678",
                box: CGRect(x: 0.13, y: 0.2, width: 0.2, height: 0.04)),
        ]
        let value = CGRect(x: 130, y: 100, width: 200, height: 20)
        let whole = value.insetBy(dx: -outset, dy: -outset)
        #expect(regions(lines).contains { $0.rect.isClose(to: whole) })
    }

    @Test("The recognizer of names is given to the pairing of keys and values")
    func namesArePassedOn() {
        let lines: [any RecognizedLine] = [
            FixedLine(text: "Pilot", box: CGRect(x: 0.036, y: 0.2, width: 0.06, height: 0.04)),
            FixedLine(
                text: "Emily Parker", box: CGRect(x: 0.13, y: 0.2, width: 0.09, height: 0.04)),
        ]
        #expect(regions(lines).isEmpty)
        #expect(regions(lines, names: StubNames("Emily Parker")).map(\.categories) == [[.name]])
    }
}
