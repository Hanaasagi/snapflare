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
        _ lines: [FixedLine], frame: CGRect? = nil, bounds: CGRect? = nil
    ) -> [SensitiveRegion] {
        LabeledValues.regions(
            in: lines, frame: frame ?? self.bounds, bounds: bounds ?? self.bounds)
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

    @Test("A value that is at most 20 heights of the label away is its value, and no further")
    func reach() {
        // A label 20 points high, whose right edge is at 116: the value may begin at 516.
        let label = line("手机号码", x: 36, y: 100, width: 80)
        #expect(regions([label, line("13800001234", x: 510, y: 100, width: 100)]).count == 1)
        #expect(regions([label, line("13800001234", x: 540, y: 100, width: 100)]).isEmpty)
    }

    @Test("The reach is in heights of the label, so a small label has less of it")
    func reachFollowsTheLabel() {
        // A label 10 points high, whose right edge is at 116: the value may begin at 316.
        let small = line("手机号码", x: 36, y: 105, width: 80, height: 10)
        #expect(regions([small, line("13800001234", x: 300, y: 100, width: 100)]).count == 1)
        #expect(regions([small, line("13800001234", x: 340, y: 100, width: 100)]).isEmpty)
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
}
