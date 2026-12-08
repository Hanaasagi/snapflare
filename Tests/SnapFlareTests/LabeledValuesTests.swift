import CoreGraphics
import Testing

@testable import SnapFlare

/// The values that a label on the same row says are sensitive (F-103): the number beside "手机号码",
/// the name beside "联系人", the key beside "Secret Key".
struct LabeledValuesTests {
    /// A picture of 1000 × 500 points, which is also the frame of the lines.
    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 500)
    private var outset: CGFloat { DetectionGeometry.outset }

    /// A line at a place in points, 20 points high unless said, in the frame of the picture.
    private func line(
        _ text: String, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat = 20,
        in frame: CGRect? = nil
    ) -> FixedLine {
        let frame = frame ?? bounds
        return FixedLine(
            text: text,
            box: CGRect(
                x: (x - frame.minX) / frame.width, y: (y - frame.minY) / frame.height,
                width: width / frame.width, height: height / frame.height))
    }

    private func regions(
        _ lines: [any RecognizedLine], frame: CGRect? = nil, bounds: CGRect? = nil,
        names: any NameRecognizing = NoNames()
    ) -> [SensitiveRegion] {
        LabeledValues.regions(
            in: lines, frame: frame ?? self.bounds, bounds: bounds ?? self.bounds, names: names)
    }

    private func grown(_ rect: CGRect) -> CGRect {
        rect.insetBy(dx: -outset, dy: -outset)
    }

    // MARK: What is paired

    @Test("The value on the row of its label is covered, and the label is not")
    func valueOnTheRow() throws {
        let found = regions([
            line("手机号码", x: 36, y: 100, width: 80),
            line("138 0000 1234", x: 130, y: 100, width: 100),
        ])
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.phoneNumber])
        #expect(region.rect.isClose(to: grown(CGRect(x: 130, y: 100, width: 100, height: 20))))
    }

    @Test("Every row of a card is paired by itself, with the kind of its own label")
    func manyRows() {
        let found = regions([
            line("联系人", x: 36, y: 100, width: 60), line("林晓宁", x: 130, y: 100, width: 60),
            line("手机号码", x: 36, y: 130, width: 80),
            line("138 0000 1234", x: 130, y: 130, width: 100),
            line("服务时段", x: 36, y: 160, width: 80),
            line("周一至周五 09:00–18:00", x: 130, y: 160, width: 160),
            line("办公地址", x: 36, y: 190, width: 80),
            line("上海市浦东新区示例路 88 号 2 栋 601 室", x: 130, y: 190, width: 300),
        ])
        #expect(found.map(\.categories) == [[.name], [.phoneNumber], [.address]])
        for (region, top) in zip(found, [100, 130, 190] as [CGFloat]) {
            #expect(abs(region.rect.minY - (top - outset)) < 1e-6, "\(region.rect)")
            // None of them reaches a label.
            #expect(region.rect.minX > 116, "\(region.rect)")
        }
    }

    @Test("A label of a secret pairs with a value that no rule of the text would find")
    func secretValue() throws {
        let value = "Zt41-kD93-xQ7b"
        #expect(SecretRule.matches(in: value).isEmpty)
        let found = regions([
            line("Secret Key", x: 535, y: 440, width: 70), line(value, x: 629, y: 440, width: 120),
        ])
        #expect(found.map(\.categories) == [[.secret]])
    }

    @Test("A name is covered by the label of a name, a family name by the label of a family name")
    func namesAndPartsOfNames() {
        let found = regions([
            line("Contact", x: 535, y: 100, width: 50),
            line("Emily Parker", x: 629, y: 100, width: 90),
            line("姓", x: 36, y: 200, width: 12), line("林", x: 130, y: 200, width: 12),
        ])
        #expect(found.map(\.categories) == [[.name], [.name]])
    }

    @Test("The nearest line to the right of the label is the value, though one is further off")
    func nearestIsTheValue() throws {
        // Both are within the reach of the label, and the tag is the further one.
        let found = regions([
            line("联系人", x: 36, y: 100, width: 60),
            line("林晓宁", x: 130, y: 100, width: 60),
            line("中国大陆", x: 300, y: 100, width: 80),
        ])
        #expect(found.count == 1)
        let region = try #require(found.first)
        #expect(region.rect.maxX < 200)
    }

    @Test("When the nearest line is not of the form of the label, a line further off is not taken")
    func nearestDecides() {
        #expect(
            regions([
                line("手机号码", x: 36, y: 100, width: 80),
                line("暂无", x: 130, y: 100, width: 40),
                line("13800001234", x: 300, y: 100, width: 100),
            ]).isEmpty)
    }

    @Test("The row is the row of the label: a line that shares half of its height is on it")
    func sameRow() {
        let label = line("手机号码", x: 36, y: 100, width: 80)
        // 12 of 20 points high are shared (60%): the same row.
        #expect(
            regions([label, line("13800001234", x: 130, y: 108, width: 100)]).count == 1)
        // 8 of 20 (40%): the next row, which has its own label.
        #expect(
            regions([label, line("13800001234", x: 130, y: 112, width: 100)]).isEmpty)
        // A whole row below.
        #expect(
            regions([label, line("13800001234", x: 130, y: 130, width: 100)]).isEmpty)
    }

    @Test("A value is its value however far to the right of its label it is")
    func reach() {
        // A card on a wide page has its labels at one end and its values at the other.
        let label = line("手机号码", x: 36, y: 100, width: 80)
        #expect(regions([label, line("13800001234", x: 510, y: 100, width: 100)]).count == 1)
        #expect(regions([label, line("13800001234", x: 540, y: 100, width: 100)]).count == 1)
        #expect(regions([label, line("13800001234", x: 880, y: 100, width: 100)]).count == 1)
    }

    @Test("A small label has as far a reach as a big one")
    func reachIsTheSameForASmallLabel() {
        let small = line("手机号码", x: 36, y: 105, width: 80, height: 10)
        #expect(regions([small, line("13800001234", x: 300, y: 100, width: 100)]).count == 1)
        #expect(regions([small, line("13800001234", x: 340, y: 100, width: 100)]).count == 1)
        #expect(regions([small, line("13800001234", x: 880, y: 100, width: 100)]).count == 1)
    }

    @Test("A line that begins a little before the end of the label is still to the right of it")
    func touching() {
        let label = line("手机号码", x: 36, y: 100, width: 80)
        #expect(regions([label, line("13800001234", x: 115, y: 100, width: 100)]).count == 1)
        #expect(regions([label, line("13800001234", x: 105, y: 100, width: 100)]).isEmpty)
    }

    @Test("A line to the left of the label, or above it, is not its value")
    func wrongSide() {
        #expect(
            regions([
                line("13800001234", x: 36, y: 100, width: 100),
                line("手机号码", x: 200, y: 100, width: 80),
            ]).isEmpty)
        #expect(
            regions([
                line("13800001234", x: 130, y: 70, width: 100),
                line("手机号码", x: 130, y: 100, width: 80),
            ]).isEmpty)
    }

    // MARK: What is not paired

    @Test("A line that is a label is not the value of the label before it")
    func aLabelIsNotAValue() {
        // The nearest to the right of "联系人" is "手机号码", so there is no value for it.
        #expect(
            regions([
                line("联系人", x: 36, y: 100, width: 60),
                line("手机号码", x: 130, y: 100, width: 80),
                line("13800001234", x: 300, y: 100, width: 100),
            ]).map(\.categories) == [[.phoneNumber]])
    }

    @Test("The headings of a table are not the values of the headings beside them")
    func headingsOfATable() {
        // "姓名" is the label of a name, and the heading beside it has the form of one.
        #expect(
            regions([
                line("姓名", x: 36, y: 100, width: 40), line("部门", x: 200, y: 100, width: 40),
                line("邮箱", x: 360, y: 100, width: 40), line("电话", x: 520, y: 100, width: 40),
            ]).isEmpty)
        #expect(
            regions([
                line("Full Name", x: 36, y: 100, width: 70),
                line("Job Title", x: 200, y: 100, width: 60),
                line("Email Address", x: 360, y: 100, width: 90),
                line("Phone", x: 520, y: 100, width: 40),
            ]).isEmpty)
    }

    @Test("A row of a card with two labels in it has the value of each of them")
    func twoLabelsInARow() {
        let found = regions([
            line("联系人", x: 36, y: 100, width: 60), line("林晓宁", x: 130, y: 100, width: 60),
            line("手机号码", x: 400, y: 100, width: 80),
            line("13800001234", x: 500, y: 100, width: 100),
        ])
        #expect(found.map(\.categories) == [[.name], [.phoneNumber]])
    }

    @Test(
        "A value that is of the wrong form for its label is left alone",
        arguments: [
            ("手机号码", "暂无"), ("手机号码", "2026-12-01 14:35"), ("联系人", "暂无"),
            ("联系人", "请填写联系人"), ("Token", "Copy"), ("Password", "••••••••"),
            ("身份证号", "已认证"), ("银联卡号", "未绑定"), ("办公地址", "192.168.1.1"),
        ])
    func wrongForm(label: String, value: String) {
        #expect(
            regions([
                line(label, x: 36, y: 100, width: 80), line(value, x: 130, y: 100, width: 100),
            ]).isEmpty, "\(label) \(value)")
    }

    @Test("The heading of a card, and the tag at its other end, are not a label and its value")
    func headingAndTag() {
        #expect(
            regions([
                line("主要联系人", x: 36, y: 100, width: 100),
                line("中国大陆", x: 440, y: 100, width: 60),
                line("海外联系人", x: 536, y: 200, width: 100),
                line("United States", x: 900, y: 200, width: 80),
            ]).isEmpty)
    }

    @Test("A label alone, a line that is not a label and no lines give nothing")
    func nothingToPair() {
        #expect(regions([line("手机号码", x: 36, y: 100, width: 80)]).isEmpty)
        #expect(
            regions([
                line("订单编号", x: 36, y: 100, width: 80),
                line("ORD-20261201-00128", x: 130, y: 100, width: 150),
            ]).isEmpty)
        #expect(regions([]).isEmpty)
    }

    @Test("A line with no place is no value, and a label with no place has none")
    func noPlace() {
        let nowhere = FixedLine(text: "13800001234", box: .zero)
        #expect(regions([line("手机号码", x: 36, y: 100, width: 80), nowhere]).isEmpty)
        #expect(
            regions([
                FixedLine(text: "手机号码", box: .zero),
                line("13800001234", x: 130, y: 100, width: 100),
            ])
            .isEmpty)
    }

    // MARK: Where the regions are

    @Test("The region is cut down to the picture")
    func cut() throws {
        let found = regions(
            [
                line("手机号码", x: 36, y: 100, width: 80),
                line("13800001234", x: 130, y: 100, width: 100),
            ], bounds: CGRect(x: 0, y: 0, width: 200, height: 500))
        let region = try #require(found.first)
        #expect(region.rect.maxX == 200)
    }

    @Test("A value that is outside the picture gives no region")
    func outside() {
        #expect(
            regions(
                [
                    line("手机号码", x: 36, y: 100, width: 80),
                    line("13800001234", x: 130, y: 100, width: 100),
                ], bounds: CGRect(x: 0, y: 300, width: 1000, height: 200)
            ).isEmpty)
    }

    @Test("The frame of a band places the lines of it in the picture")
    func bandFrame() throws {
        // A band of 1000 × 250 points, 250 points down a picture of 1000 × 500.
        let band = CGRect(x: 0, y: 250, width: 1000, height: 250)
        let found = regions(
            [
                line("手机号码", x: 36, y: 300, width: 80, in: band),
                line("13800001234", x: 130, y: 300, width: 100, in: band),
            ], frame: band)
        let region = try #require(found.first)
        #expect(region.rect.isClose(to: grown(CGRect(x: 130, y: 300, width: 100, height: 20))))
    }

    // MARK: Under a label, in a column of a table, in a line of its own

    /// A line of 20 points high at a place, whose characters are all as wide as any other.
    private func uniform(
        _ text: String, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat = 20
    ) -> UniformLine {
        UniformLine(
            text: text,
            box: CGRect(
                x: x / bounds.width, y: y / bounds.height, width: width / bounds.width,
                height: height / bounds.height))
    }

    @Test("The value under its label, where the label has nothing beside it, is covered")
    func valueUnderTheLabel() throws {
        let found = regions([
            line("手机号码", x: 40, y: 100, width: 80, height: 14),
            line("138 0000 1234", x: 40, y: 117, width: 100, height: 16),
        ])
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.phoneNumber])
        #expect(region.rect.isClose(to: grown(CGRect(x: 40, y: 117, width: 100, height: 16))))
    }

    @Test("A page of labels with their values under them is paired label by label")
    func labelsWithTheirValuesUnder() {
        let found = regions([
            line("联系人", x: 40, y: 100, width: 60, height: 14),
            line("林晓宁", x: 40, y: 117, width: 60, height: 16),
            line("手机号码", x: 40, y: 148, width: 80, height: 14),
            line("138 0000 1234", x: 40, y: 165, width: 100, height: 16),
            line("办公地址", x: 40, y: 196, width: 80, height: 14),
            line("上海市浦东新区示例路 88 号 2 栋 601 室", x: 40, y: 213, width: 300, height: 16),
        ])
        #expect(found.map(\.categories) == [[.name], [.phoneNumber], [.address]])
    }

    /// A table of four columns and three rows: names, departments, e-mail addresses and phones.
    private var table: [FixedLine] {
        var rows = [
            line("姓名", x: 40, y: 100, width: 40), line("部门", x: 250, y: 100, width: 40),
            line("邮箱", x: 430, y: 100, width: 40), line("电话", x: 650, y: 100, width: 40),
        ]
        for (row, name) in ["林晓宁", "王小明", "陈佳怡"].enumerated() {
            let y = 132 + 32 * CGFloat(row)
            rows += [
                line(name, x: 40, y: y, width: 60), line("财务部", x: 250, y: y, width: 60),
                line("lin@example.com", x: 430, y: y, width: 150),
                line("138 0000 123\(row)", x: 650, y: y, width: 100),
            ]
        }
        return rows
    }

    @Test("The cells under the heading of a table are covered, when it says what they are")
    func cellsUnderAHeading() {
        let found = regions(table)
        #expect(
            found.map(\.categories) == Array(repeating: [.name], count: 3)
                + Array(repeating: [.phoneNumber], count: 3))
        // The cells of the other two columns, and the headings, are left alone.
        #expect(found.allSatisfy { $0.rect.minX < 100 || $0.rect.minX > 600 })
        #expect(found.allSatisfy { $0.rect.minY > 120 })
    }

    @Test("The cells of a column are covered when at least two of them are values, and half")
    func columnNeedsTwoValues() {
        var lines = table
        // The names of the last two rows are a place for a value and what is there for none.
        lines[8] = line("请填写", x: 40, y: 164, width: 60)
        lines[12] = line("暂无", x: 40, y: 196, width: 60)
        #expect(regions(lines).map(\.categories) == Array(repeating: [.phoneNumber], count: 3))
        lines[8] = line("王小明", x: 40, y: 164, width: 60)
        #expect(
            regions(lines).map(\.categories)
                == Array(repeating: [.name], count: 2) + Array(repeating: [.phoneNumber], count: 3))
    }

    /// A table of three columns, headed "姓名", "部门" and "邮箱", with a row for each of `names`.
    private func tableOfNames(_ names: [String]) -> [FixedLine] {
        var rows = [
            line("姓名", x: 40, y: 100, width: 40), line("部门", x: 250, y: 100, width: 40),
            line("邮箱", x: 430, y: 100, width: 40),
        ]
        for (row, name) in names.enumerated() {
            let y = 132 + 32 * CGFloat(row)
            rows += [
                line(name, x: 40, y: y, width: 60), line("财务部", x: 250, y: y, width: 60),
                line("lin@example.com", x: 430, y: y, width: 150),
            ]
        }
        return rows
    }

    @Test("A column of one value is none: a cell that is a name does not make the rest of them so")
    func oneValueIsNoColumn() {
        #expect(regions(tableOfNames(["林晓宁", "暂无"])).isEmpty)
    }

    @Test("A column with a few values among many cells is none")
    func fewValuesAreNoColumn() {
        #expect(regions(tableOfNames(["林晓宁", "王小明", "暂无", "暂无", "请填写"])).isEmpty)
    }

    @Test("A column of which half of the cells are values is one")
    func halfTheCellsAreAColumn() {
        let found = regions(tableOfNames(["林晓宁", "王小明", "暂无", "请填写"]))
        #expect(found.map(\.categories) == [[.name], [.name]])
    }

    @Test("A cell that two keys say what it is is covered as what the first of them says")
    func theFirstKeyDecides() {
        // The numbers are under "Phone" and beside "Password" and "Token", which come first.
        var lines = [
            line("Team", x: 40, y: 100, width: 40), line("Phone", x: 250, y: 100, width: 50),
            line("Note", x: 430, y: 100, width: 40),
        ]
        for (row, key) in ["Password", "Token"].enumerated() {
            let y = 132 + 32 * CGFloat(row)
            lines += [
                line(key, x: 40, y: y, width: 70),
                line("1381234567\(row)", x: 250, y: y, width: 100),
                line("Remark", x: 430, y: y, width: 60),
            ]
        }
        #expect(regions(lines).map(\.categories) == [[.secret], [.secret]])
    }

    @Test("A cell that two others say is a value is covered once")
    func oneRegionForAValue() {
        // "Token" is a label, and the cell beside "Emily" is under it and beside a key.
        var lines = [
            line("Team", x: 40, y: 100, width: 40), line("Owner", x: 250, y: 100, width: 50),
            line("Token", x: 430, y: 100, width: 50),
        ]
        for (row, secret) in ["Xk9#mP2$vL8@qR4z", "aB3$kL9!mN2#pQ7x"].enumerated() {
            let y = 132 + 32 * CGFloat(row)
            lines += [
                line("Finance", x: 40, y: y, width: 60), line("Emily", x: 250, y: y, width: 50),
                line(secret, x: 430, y: y, width: 150),
            ]
        }
        let found = regions(lines)
        #expect(found.map(\.categories) == [[.secret], [.secret]])
    }

    @Test("In a line of a key and a value, only the value is covered")
    func inlineValue() throws {
        // 16 characters in 160 points, 10 points each: the value begins at the sixth.
        let found = regions([uniform("手机号码：13800001234", x: 36, y: 100, width: 160)])
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.phoneNumber])
        #expect(region.rect.isClose(to: grown(CGRect(x: 86, y: 100, width: 110, height: 20))))
    }

    @Test("A line whose characters the recognizer cannot place is covered whole")
    func inlineWithoutAnExactPlace() throws {
        let found = regions([line("手机号码：13800001234", x: 36, y: 100, width: 160)])
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.rect.isClose(to: grown(CGRect(x: 36, y: 100, width: 160, height: 20))))
    }

    @Test("A line of a label and a value of the wrong form is left alone")
    func inlineWrongForm() {
        #expect(regions([uniform("手机号码：暂无", x: 36, y: 100, width: 100)]).isEmpty)
        #expect(regions([uniform("Token: Copy", x: 36, y: 100, width: 100)]).isEmpty)
    }

    // MARK: Names and credentials

    @Test("A name beside a key that is no label is covered when the recognizer says it is a name")
    func aNameBesideAnyKey() {
        let lines = [
            line("Pilot", x: 36, y: 100, width: 60),
            line("Emily Parker", x: 130, y: 100, width: 90),
        ]
        #expect(regions(lines).isEmpty)
        #expect(regions(lines, names: StubNames("Emily Parker")).map(\.categories) == [[.name]])
    }

    @Test("A name in a line with its key is covered, and the key is not")
    func aNameInALine() throws {
        let found = regions(
            [uniform("Pilot: Emily Parker", x: 36, y: 100, width: 190)],
            names: StubNames("Emily Parker"))
        let region = try #require(found.first)
        #expect(found.count == 1)
        // 19 characters in 190 points, 10 points each: the name begins at the eighth and has 12.
        #expect(region.rect.isClose(to: grown(CGRect(x: 106, y: 100, width: 120, height: 20))))
    }

    @Test("A name under a key that is no label is covered, as one in the column of a table is")
    func aNameUnderAnyKey() {
        let names = StubNames("Emily Parker", "Tom Wilson")
        #expect(
            regions(
                [
                    line("Pilot", x: 40, y: 100, width: 40, height: 14),
                    line("Emily Parker", x: 40, y: 117, width: 90, height: 16),
                ], names: names
            ).map(\.categories) == [[.name]])
        let lines = [
            line("Name", x: 40, y: 100, width: 40), line("Team", x: 250, y: 100, width: 40),
            line("Mail", x: 430, y: 100, width: 40),
            line("Emily Parker", x: 40, y: 132, width: 90),
            line("Finance", x: 250, y: 132, width: 50),
            line("emily@example.com", x: 430, y: 132, width: 150),
            line("Tom Wilson", x: 40, y: 164, width: 80), line("Design", x: 250, y: 164, width: 50),
            line("tom@example.com", x: 430, y: 164, width: 130),
        ]
        #expect(regions(lines).isEmpty)
        #expect(regions(lines, names: names).map(\.categories) == [[.name], [.name]])
    }

    @Test("A name beside a name is two entries of a list, not a key and its value")
    func aNameBesideAName() {
        let names = StubNames("Emily Parker", "Tom Wilson")
        #expect(
            regions(
                [
                    line("Emily Parker", x: 36, y: 100, width: 90),
                    line("Tom Wilson", x: 200, y: 100, width: 80),
                ], names: names
            ).isEmpty)
    }

    @Test("A name alone, or in the text of a line, is not covered: it is not the value of a key")
    func aNameAlone() {
        let names = StubNames("Emily Parker")
        #expect(regions([line("Emily Parker", x: 36, y: 100, width: 90)], names: names).isEmpty)
        #expect(
            regions([line("Emily Parker wrote to me", x: 36, y: 100, width: 200)], names: names)
                .isEmpty)
    }

    @Test("A key that is a label says what its value is, and a name or a credential is not that")
    func aLabelIsNotOverruled() {
        let names = StubNames("Emily Parker")
        // A value of the wrong form for the label is left alone, though it is a name or a secret.
        #expect(
            regions(
                [
                    line("手机号码", x: 36, y: 100, width: 80),
                    line("Emily Parker", x: 130, y: 100, width: 90),
                ], names: names
            ).isEmpty)
        #expect(
            regions([
                line("手机号码", x: 36, y: 100, width: 80),
                line("Xk9#mP2$vL8@qR4z", x: 130, y: 100, width: 140),
            ]).isEmpty)
        // A value of the right form is what the label says, whatever else it is.
        #expect(
            regions(
                [
                    line("Secret Key", x: 36, y: 100, width: 80),
                    line("Emily Parker", x: 130, y: 100, width: 90),
                ], names: names
            ).map(\.categories) == [[.secret]])
    }

    @Test("A value of the characters of a credential beside any key is covered as a secret")
    func aCredentialBesideAnyKey() {
        let value = "Xk9#mP2$vL8@qR4z"
        // No rule of the text finds it: only the characters of it say what it is.
        #expect(SecretRule.matches(in: value).isEmpty)
        #expect(
            regions([
                line("Reference", x: 36, y: 100, width: 80),
                line(value, x: 130, y: 100, width: 140),
            ]).map(\.categories) == [[.secret]])
    }

    @Test(
        "The ids and numbers that look like a credential are not covered beside any key",
        arguments: [
            ("Request ID", "7c9e6679-7425-40de-944b-e07fc1f90ae7"),
            ("Request ID", "7c9e6679-7425-40de-944b-\u{20AC}07tc190ae7"),
            ("Reference", "ORD-20261201-00128"), ("Reference", "SKU-202612-1042"),
            ("Reference", "a3f9c2e4b1d8"), ("Build", "v2.14.1-rc1"),
            ("Time", "2026-12-02T14:35:08Z"), ("Trace", "00-4bf92f3577b34da6-01"),
            ("INFO", "order=6620901891554782"), ("Time zone", "America/New_York"),
            ("Name", "Annual_Report_2026.pdf"), ("Site", "api.eu-west-2.example.com"),
            ("Branch", "feature/login-redesign-v2"), ("Background", "rgba(255,255,255,0.5)"),
        ])
    func lookAlikesAreLeftAlone(key: String, value: String) {
        #expect(
            regions([
                line(key, x: 36, y: 100, width: 80), line(value, x: 130, y: 100, width: 200),
            ]).isEmpty, "\(key) \(value)")
    }

    @Test("A sentence of another script after a colon is not covered as a secret")
    func aSentenceIsNoSecret() {
        // "三" and "十" are numbers to Unicode, and the comma is a mark, but it is a sentence.
        #expect(
            regions([uniform("备注：会议改到下午三点，请提前十分钟到场", x: 36, y: 100, width: 340)])
                .isEmpty)
    }

    @Test("A key and a value that are plain words are not covered, whatever the key")
    func plainWords() {
        #expect(
            regions(
                [
                    line("Pilot", x: 36, y: 100, width: 60),
                    line("Hamburg", x: 130, y: 100, width: 70),
                ],
                names: StubNames("Emily Parker")
            ).isEmpty)
    }
}
