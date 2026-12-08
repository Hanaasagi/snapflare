import CoreGraphics
import Testing

@testable import SnapFlare

/// Which line is the value of which, from where the lines are (ADR-029): the four arrangements of
/// a page.
struct KeyValueLayoutTests {
    private typealias Slot = KeyValueLayout.Slot

    /// A line at a place in points, 20 points high unless said.
    private func line(
        _ text: String, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat = 20
    ) -> PageLine {
        PageLine(text: text, rect: CGRect(x: x, y: y, width: width, height: height))
    }

    private func slots(_ lines: [PageLine], labels: Set<String> = []) -> [Slot] {
        KeyValueLayout.slots(in: lines) { labels.contains($0) }
    }

    /// The slot of a key and a value that is a line of its own.
    private func slot(_ key: Int, _ value: Int, _ arrangement: Slot.Arrangement) -> Slot {
        Slot(key: key, value: .line(value), arrangement: arrangement)
    }

    /// The text that a slot of characters of a line has.
    private func text(of slot: Slot, in lines: [PageLine]) -> String? {
        guard case .characters(let index, let range) = slot.value else { return nil }
        return String(lines[index].text[range])
    }

    // MARK: Beside

    @Test("The value of a key is the nearest line to the right of it on its row")
    func besideIsTheNearest() {
        let lines = [
            line("Contact", x: 36, y: 100, width: 60),
            line("Emily Parker", x: 130, y: 100, width: 90),
            line("Berlin 10115", x: 300, y: 100, width: 80),
        ]
        #expect(slots(lines).contains(slot(0, 1, .beside)))
        #expect(!slots(lines).contains(slot(0, 2, .beside)))
    }

    @Test("There is no limit to how far to the right the value is")
    func besideHasNoReach() {
        // A card on a wide page: the key at one end, the value at the other.
        let lines = [
            line("Token", x: 36, y: 100, width: 40), line("abc", x: 5_000, y: 100, width: 60),
        ]
        #expect(slots(lines) == [slot(0, 1, .beside)])
    }

    @Test("Of two lines that are as near as each other, the first one is the value")
    func besideTieGoesToTheFirst() {
        let key = line("Contact", x: 36, y: 100, width: 60)
        let first = line("Emily", x: 130, y: 100, width: 50)
        let second = line("Parker", x: 130, y: 100, width: 80)
        // Three lines that are all of the form of a key are a row of headings, which a label is not.
        #expect(slots([key, first, second], labels: ["Contact"]).contains(slot(0, 1, .beside)))
        #expect(slots([key, second, first], labels: ["Contact"]).contains(slot(0, 1, .beside)))
    }

    @Test("A line is on the row of the key when it shares half of the height of the smaller one")
    func besideSameRow() {
        let key = line("Contact", x: 36, y: 100, width: 60)
        // 12 of 20 points are shared: the same row.
        #expect(
            slots([key, line("Emily", x: 130, y: 108, width: 50)]).contains(slot(0, 1, .beside)))
        // 8 of 20: the next row.
        #expect(slots([key, line("Emily", x: 130, y: 112, width: 50)]).isEmpty)
    }

    @Test("A line that begins a little before the end of the key is still to the right of it")
    func besideTouching() {
        let key = line("Contact", x: 36, y: 100, width: 80)
        #expect(
            slots([key, line("Emily", x: 115, y: 100, width: 50)]).contains(slot(0, 1, .beside)))
        #expect(slots([key, line("Emily", x: 105, y: 100, width: 50)]).isEmpty)
    }

    @Test("A line to the left of the key, or on a row above it, is not its value")
    func besideWrongSide() {
        let key = line("Contact", x: 200, y: 100, width: 80)
        #expect(!slots([line("Emily", x: 36, y: 100, width: 100), key]).contains { $0.key == 1 })
        #expect(!slots([line("Emily", x: 200, y: 60, width: 100), key]).contains { $0.key == 1 })
    }

    @Test("A line with no place is neither a key nor a value")
    func besideNoPlace() {
        let nowhere = PageLine(text: "Emily", rect: .zero)
        #expect(slots([line("Contact", x: 36, y: 100, width: 80), nowhere]).isEmpty)
        #expect(
            slots([
                PageLine(text: "Contact", rect: .zero), line("Emily", x: 130, y: 100, width: 50),
            ]).isEmpty)
    }

    // MARK: Keys

    @Test(
        "What is not of the form of a key is not a key",
        arguments: [
            "13800001234", "Phone 2", "Room 12", "---", "&&", "", String(repeating: "a", count: 33),
        ])
    func notAKey(_ text: String) {
        let lines = [
            line(text, x: 36, y: 100, width: 80), line("Emily", x: 130, y: 100, width: 50),
        ]
        #expect(slots(lines).isEmpty, "\(text)")
    }

    @Test(
        "A short text with letters in it and no digit is a key, in any script, with a colon or not",
        arguments: [
            "Contact", "Departamento", "联系人", "名前", "Name:", "名称：", "E-mail",
            String(repeating: "a", count: 32), "一二三",
        ])
    func aKey(_ text: String) {
        let lines = [
            line(text, x: 36, y: 100, width: 80), line("Emily", x: 130, y: 100, width: 50),
        ]
        #expect(slots(lines).contains { $0.key == 0 }, "\(text)")
    }

    @Test("A label is a key whatever its text, as one with a digit in it may be")
    func aLabelIsAKey() {
        let lines = [
            line("Phone 2", x: 36, y: 100, width: 80), line("555", x: 130, y: 100, width: 50),
        ]
        #expect(slots(lines).isEmpty)
        #expect(slots(lines, labels: ["Phone 2"]) == [slot(0, 1, .beside)])
    }

    // MARK: Headings

    @Test("The cells of a row of headings are not the keys of each other")
    func headings() {
        let row = [
            line("Nombre", x: 36, y: 100, width: 60),
            line("Departamento", x: 200, y: 100, width: 90),
            line("Correo", x: 360, y: 100, width: 50), line("Teléfono", x: 520, y: 100, width: 70),
        ]
        #expect(slots(row).isEmpty)
    }

    @Test("A label that is in a row of headings still has the cell beside it")
    func aLabelInHeadings() {
        let row = [
            line("Nombre", x: 36, y: 100, width: 60),
            line("Departamento", x: 200, y: 100, width: 90),
            line("Correo", x: 360, y: 100, width: 50),
        ]
        #expect(slots(row, labels: ["Nombre"]) == [slot(0, 1, .beside)])
    }

    @Test("A row is one of headings only when every line in it is of the form of a key")
    func aRowWithAValueIsNoHeadings() {
        let row = [
            line("Name", x: 36, y: 100, width: 60), line("Emily Parker", x: 200, y: 100, width: 90),
            line("Phone", x: 360, y: 100, width: 50),
            line("138 0000 1234", x: 520, y: 100, width: 90),
        ]
        #expect(slots(row).contains(slot(0, 1, .beside)))
        #expect(slots(row).contains(slot(2, 3, .beside)))
    }

    @Test("Two lines in a row are not a row of headings")
    func twoCellsAreNoHeadings() {
        let row = [
            line("Name", x: 36, y: 100, width: 60), line("Department", x: 200, y: 100, width: 90),
        ]
        #expect(slots(row) == [slot(0, 1, .beside)])
    }

    /// A row of headings, and under it a row of three lines of the form of a key, of which `under`
    /// are right under a heading and the others are far to the right of all of them.
    private func headingsAndARow(under: Int) -> [PageLine] {
        var lines = [
            line("Name", x: 40, y: 100, width: 40), line("Team", x: 250, y: 100, width: 40),
            line("Mail", x: 430, y: 100, width: 40),
        ]
        let texts = [("Emily", 40 as CGFloat), ("Finance", 250), ("Design", 430)]
        for (index, text) in texts.enumerated() {
            let x = index < under ? text.1 : 700 + 100 * CGFloat(index)
            lines.append(line(text.0, x: x, y: 132, width: 50))
        }
        return lines
    }

    @Test("A row with no line under a row of keys, or one only, is a row of headings too")
    func fewerThanTwoCellsAreNoRowOfCells() {
        #expect(slots(headingsAndARow(under: 0)).isEmpty)
        #expect(slots(headingsAndARow(under: 1)).isEmpty)
    }

    @Test("Two lines under a row of keys are a row of cells, whatever the third is")
    func twoCellsAreARowOfCells() {
        let found = slots(headingsAndARow(under: 2))
        #expect(found.contains(slot(0, 3, .column)))
        #expect(found.contains(slot(1, 4, .column)))
        // The third is far to the right of the heading that it is in the row of.
        #expect(!found.contains(slot(2, 5, .column)))
    }

    // MARK: Inline

    @Test("The part of a line after its first colon is the value of what is before it")
    func inline() throws {
        let lines = [line("Name: Emily Parker", x: 36, y: 100, width: 200)]
        let found = try #require(slots(lines).first)
        #expect(slots(lines).count == 1)
        #expect(found.key == 0)
        #expect(found.arrangement == .inline)
        #expect(text(of: found, in: lines) == "Emily Parker")
    }

    @Test(
        "The colon may be a full-width one, and the blanks around the value are not in it",
        arguments: [
            ("姓名：林晓宁", "林晓宁"), ("Name:   Emily Parker  ", "Emily Parker"), ("Name:Emily", "Emily"),
        ])
    func inlineValue(line text: String, value: String) throws {
        let lines = [line(text, x: 36, y: 100, width: 200)]
        #expect(self.text(of: try #require(slots(lines).first), in: lines) == value)
    }

    @Test("Only the first colon splits a line")
    func inlineFirstColon() throws {
        let lines = [line("Re: Note: hello", x: 36, y: 100, width: 200)]
        #expect(text(of: try #require(slots(lines).first), in: lines) == "Note: hello")
    }

    @Test("A colon with nothing after it is a key that has its value beside it")
    func inlineWithoutAValue() {
        let lines = [
            line("Name:", x: 36, y: 100, width: 60), line("Emily", x: 130, y: 100, width: 50),
        ]
        #expect(slots(lines) == [slot(0, 1, .beside)])
    }

    @Test("A line that has its own value in it has no other one beside it")
    func inlineBeforeBeside() {
        let lines = [
            line("Name: Emily", x: 36, y: 100, width: 100),
            line("Parker", x: 200, y: 100, width: 50),
        ]
        #expect(slots(lines).filter { $0.key == 0 }.map(\.arrangement) == [.inline])
    }

    @Test(
        "A colon is not between a key and a value in an address of the web, a time or a number",
        arguments: ["https://example.com/a", "12:30 Emily", "Room 12: 30 people"])
    func notInline(_ text: String) {
        #expect(slots([line(text, x: 36, y: 100, width: 200)]).isEmpty, "\(text)")
    }

    @Test("A label with a digit in it is a key before a colon too")
    func inlineLabel() {
        let lines = [line("Phone 2: 555", x: 36, y: 100, width: 100)]
        #expect(slots(lines).isEmpty)
        #expect(slots(lines, labels: ["Phone 2"]).count == 1)
    }

    // MARK: Below

    /// A key of 14 points and a value of 16 under it, 3 points apart; the next key is 15 points
    /// under the value: a page of keys with their values under them.
    private var stacked: [PageLine] {
        [
            line("Contact", x: 40, y: 100, width: 60, height: 14),
            line("Emily Parker", x: 40, y: 117, width: 100, height: 16),
            line("Phone", x: 40, y: 148, width: 50, height: 14),
            line("138 0000 1234", x: 40, y: 165, width: 100, height: 16),
        ]
    }

    @Test(
        "The value of a key with nothing beside it is the line under it that begins where it does")
    func below() {
        #expect(slots(stacked).contains(slot(0, 1, .below)))
        #expect(slots(stacked).contains(slot(2, 3, .below)))
    }

    @Test("A key that has a line beside it has no value under it")
    func belowNeedsNothingBeside() {
        var lines = stacked
        lines.append(line("Home", x: 150, y: 100, width: 40, height: 14))
        #expect(!slots(lines).contains(slot(0, 1, .below)))
    }

    @Test("The value begins where the key does, to within the height of the key")
    func belowIsAligned() {
        var near = stacked
        near[1] = line("Emily Parker", x: 50, y: 117, width: 100, height: 16)
        #expect(slots(near).contains(slot(0, 1, .below)))
        var far = stacked
        far[1] = line("Emily Parker", x: 60, y: 117, width: 100, height: 16)
        #expect(!slots(far).contains(slot(0, 1, .below)))
    }

    @Test("The value is no further down than the height of the key")
    func belowIsClose() {
        // The key is 14 points high, and its bottom is at 114.
        var near = stacked
        near[1] = line("Emily Parker", x: 40, y: 128, width: 100, height: 16)
        near[2] = line("Phone", x: 40, y: 180, width: 50, height: 14)
        near[3] = line("138 0000 1234", x: 40, y: 197, width: 100, height: 16)
        #expect(slots(near).contains(slot(0, 1, .below)))
        var far = near
        far[1] = line("Emily Parker", x: 40, y: 129, width: 100, height: 16)
        #expect(!slots(far).contains(slot(0, 1, .below)))
    }

    @Test("A line that has a line beside it is a row of a card, not a value under a key")
    func belowIsAlone() {
        var lines = stacked
        lines.append(line("Germany", x: 200, y: 117, width: 60, height: 16))
        #expect(!slots(lines).contains(slot(0, 1, .below)))
    }

    @Test("The lines of a list that are the same distance apart are not keys and values")
    func aListIsNotStacked() {
        let list = [
            line("Alpha", x: 40, y: 100, width: 60), line("Bravo", x: 40, y: 130, width: 60),
            line("Charlie", x: 40, y: 160, width: 60), line("Delta", x: 40, y: 190, width: 60),
        ]
        #expect(slots(list).isEmpty)
    }

    @Test("The value is nearer to its key than to the line after it")
    func belowIsNearerThanTheNext() {
        // The key and the value are 3 points apart, the value and the next line 3 points too.
        let lines = [
            line("Contact", x: 40, y: 100, width: 60, height: 14),
            line("Emily Parker", x: 40, y: 117, width: 100, height: 16),
            line("Phone", x: 40, y: 136, width: 50, height: 14),
        ]
        #expect(!slots(lines).contains(slot(0, 1, .below)))
    }

    @Test("A key that is nearer to the line before it than to its value is not a key")
    func belowIsNearerThanThePrevious() {
        let lines = [
            line("Heading", x: 40, y: 80, width: 60, height: 14),
            line("Contact", x: 40, y: 97, width: 60, height: 14),
            line("Emily Parker", x: 40, y: 114, width: 100, height: 16),
        ]
        #expect(!slots(lines).contains(slot(1, 2, .below)))
        // With the heading further up, it is.
        let spaced = [
            line("Heading", x: 40, y: 60, width: 60, height: 14),
            lines[1], lines[2],
        ]
        #expect(slots(spaced).contains(slot(1, 2, .below)))
    }

    // MARK: Column

    /// A table of four columns and three rows, the cells of a column beginning where its heading
    /// does. Row 1 is the cells 4 to 7, and so on.
    private var table: [PageLine] {
        var lines = [
            line("姓名", x: 40, y: 100, width: 40), line("部门", x: 250, y: 100, width: 40),
            line("邮箱", x: 430, y: 100, width: 40), line("电话", x: 650, y: 100, width: 40),
        ]
        for row in 0..<3 {
            let y = 132 + 32 * CGFloat(row)
            lines += [
                line("林晓宁", x: 40, y: y, width: 60), line("财务部", x: 250, y: y, width: 60),
                line("lin@example.com", x: 430, y: y, width: 150),
                line("138 0000 1234", x: 650, y: y, width: 100),
            ]
        }
        return lines
    }

    @Test("The cells under a heading of a table are its values")
    func column() {
        let found = slots(table).filter { $0.arrangement == .column }
        #expect(found.filter { $0.key == 0 } == [4, 8, 12].map { slot(0, $0, .column) })
        #expect(found.filter { $0.key == 3 } == [7, 11, 15].map { slot(3, $0, .column) })
        #expect(found.count == 12)
    }

    @Test("The headings of a table have no value beside them or under them but their column")
    func headingsHaveNothingElse() {
        #expect(slots(table).filter { $0.arrangement != .column }.allSatisfy { $0.key >= 4 })
    }

    @Test("A column goes on while the cells are not more than two lines apart")
    func columnStopsAtAGap() {
        var lines = table
        lines.append(line("王小明", x: 40, y: 132 + 32 * 2 + 32 + 60, width: 60))
        let first = slots(lines).filter { $0.arrangement == .column && $0.key == 0 }
        #expect(first.count == 3)
    }

    @Test("A cell that is wider than its heading belongs to the heading it is under most")
    func columnWideCell() {
        var lines = table
        // Under the first column, reaching a little into the second.
        lines[4] = line("Maria Garcia Lopez de la Torre", x: 40, y: 132, width: 220)
        #expect(slots(lines).contains(slot(0, 4, .column)))
        #expect(!slots(lines).contains(slot(1, 4, .column)))
    }

    @Test("A column of numbers that are right-aligned is under its heading by where they end")
    func columnRightAligned() {
        let lines = [
            line("Item", x: 40, y: 100, width: 40), line("Qty", x: 400, y: 100, width: 40),
            line("Amount", x: 700, y: 100, width: 60),
            line("Pens", x: 40, y: 132, width: 40), line("12", x: 420, y: 132, width: 20),
            line("1,288.00", x: 660, y: 132, width: 100),
        ]
        #expect(slots(lines).contains(slot(2, 5, .column)))
        #expect(slots(lines).contains(slot(1, 4, .column)))
    }

    @Test("A second table under the first has its cells under its own headings")
    func twoTables() {
        var lines = table
        let headings = lines.count
        let top = 132 + 32 * 2 + 32 + 40 as CGFloat
        lines += [
            line("姓名", x: 40, y: top, width: 40), line("部门", x: 250, y: top, width: 40),
            line("邮箱", x: 430, y: top, width: 40),
            line("王小明", x: 40, y: top + 32, width: 60), line("研发部", x: 250, y: top + 32, width: 60),
            line("wang@example.com", x: 430, y: top + 32, width: 150),
        ]
        #expect(slots(lines).contains(slot(headings, headings + 3, .column)))
        #expect(!slots(lines).contains(slot(0, headings + 3, .column)))
        // The headings of the second table are not cells of the first.
        #expect(!slots(lines).contains(slot(0, headings, .column)))
    }

    @Test("A table of text only has its rows of cells under its row of headings, not as headings")
    func columnsOfText() {
        // Not a digit in it: every row of it is of the form of a row of headings.
        let lines = [
            line("Name", x: 40, y: 100, width: 40), line("Team", x: 250, y: 100, width: 40),
            line("Mail", x: 430, y: 100, width: 40),
            line("Emily Parker", x: 40, y: 132, width: 90),
            line("Finance", x: 250, y: 132, width: 50),
            line("emily@example.com", x: 430, y: 132, width: 150),
            line("Tom Wilson", x: 40, y: 164, width: 80), line("Design", x: 250, y: 164, width: 50),
            line("tom@example.com", x: 430, y: 164, width: 130),
        ]
        let found = slots(lines).filter { $0.arrangement == .column }
        #expect(found.filter { $0.key == 0 } == [slot(0, 3, .column), slot(0, 6, .column)])
        #expect(found.filter { $0.key == 1 } == [slot(1, 4, .column), slot(1, 7, .column)])
        #expect(found.filter { $0.key == 2 } == [slot(2, 5, .column), slot(2, 8, .column)])
        // The headings are not keys of each other.
        #expect(slots(lines).filter { $0.arrangement != .column }.allSatisfy { $0.key >= 3 })
    }

    @Test("A row of headings with a title row above it that is not a row of keys is still headings")
    func headingsUnderATitle() {
        let lines = [
            line("Contacts of the month 2026", x: 40, y: 60, width: 220),
            line("Name", x: 40, y: 100, width: 40), line("Team", x: 250, y: 100, width: 40),
            line("Mail", x: 430, y: 100, width: 40),
            line("Emily Parker", x: 40, y: 132, width: 90),
            line("Finance", x: 250, y: 132, width: 50),
            line("emily@example.com", x: 430, y: 132, width: 150),
        ]
        #expect(slots(lines).contains(slot(1, 4, .column)))
    }

    @Test("Without a row of headings there are no columns")
    func columnNeedsHeadings() {
        let lines = [
            line("Contact", x: 40, y: 100, width: 60), line("Emily", x: 40, y: 132, width: 60),
            line("Parker", x: 40, y: 164, width: 60),
        ]
        #expect(slots(lines).allSatisfy { $0.arrangement != .column })
    }

    // MARK: Many lines

    @Test("A very wide row of lines of the form of a key is worked out in no time")
    func aVeryWideRow() {
        // A hundred and sixty lines in one row, none with a digit in it: all of them are headings.
        let lines = (0..<160).map { line("Key", x: 10 + 5 * CGFloat($0), y: 100, width: 4) }

        let started = ContinuousClock.now
        let found = slots(lines)
        let elapsed = ContinuousClock.now - started

        #expect(found.isEmpty)
        // It takes some milliseconds. This leaves room for a busy machine, and not for the half a
        // minute that a row takes when each of its lines asks again for the lines under the row.
        #expect(elapsed < .seconds(5))
    }
}
