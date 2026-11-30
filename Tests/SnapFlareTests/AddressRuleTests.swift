import Testing

@testable import SnapFlare

/// The first group asks the address detector of the system, so what it finds is what that system
/// version finds; these were written on macOS 26. When an update changes it, the case that fails
/// shows what changed. The second group tests the part that is ours, with ranges given.
struct AddressRuleTests {
    private func found(_ text: String) -> [String] {
        AddressRule.matches(in: text).texts(in: text)
    }

    @Test(
        "A street address is found whole, in the forms that are written",
        arguments: [
            "上海市徐汇区漕溪北路 398 号 3 楼",  // spaces: the detector stops before 楼
            "上海市徐汇区漕溪北路398号3楼",
            "北京市朝阳区建国路88号SOHO现代城C座1203室",
            "江苏省南京市鼓楼区中山路 18 号 2 单元 501 室",
            "杭州市西湖区文三路 90 号 1 幢 3 层 301 室",
        ])
    func addressForms(_ address: String) {
        #expect(found("收货地址：\(address)，请送货上门") == [address])
    }

    @Test("An address in English is found when the words around it are English")
    func englishAddress() {
        // The detector does not find it in the middle of Chinese text; Chinese addresses are
        // what the app is for, and English ones come as far as the system takes them (F-103).
        let address = "221B Baker Street, London NW1 6XE"
        #expect(found("Ship to: \(address)") == [address])
    }

    @Test(
        "A place on its own, or a word about an address, is not an address",
        arguments: [
            "海淀区", "上海交通大学", "公司地址请见官网", "请联系 13812345678 或 zhang@example.com",
            "Total: 1,234.56 USD  Order #A12345",
        ])
    func notAddresses(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("The match is of the category address")
    func category() {
        #expect(
            AddressRule.matches(in: "北京市海淀区中关村大街1号").map(\.category) == [.address])
    }

    // MARK: - extended(_:in:)

    /// `text` and the part of it up to the end of the first `end` in it, which is what a
    /// detector that stopped there would have given.
    private func cut(_ text: String, after end: String) -> (String, Range<String.Index>) {
        let stop = text.range(of: end)!.upperBound
        return (text, text.startIndex..<stop)
    }

    private func extended(_ text: String, after end: String) -> String {
        let (text, range) = cut(text, after: end)
        return String(text[AddressRule.extended(range, in: text)])
    }

    @Test("The word for the floor that follows a number with spaces is taken in")
    func floorAfterNumber() {
        #expect(
            extended("上海市漕溪北路 398 号 3 楼，电话", after: "号 3") == "上海市漕溪北路 398 号 3 楼")
    }

    @Test("Every part that follows is taken in: unit, floor and room")
    func severalParts() {
        #expect(
            extended("南京市中山路 18 号 2 单元 501 室 收", after: "号 2")
                == "南京市中山路 18 号 2 单元 501 室")
        #expect(
            extended("杭州市文三路 90 号 1 幢 3 层 301 室 收", after: "号 1")
                == "杭州市文三路 90 号 1 幢 3 层 301 室")
    }

    @Test("A word with no number in front of it is taken in as well")
    func wordWithoutNumber() {
        #expect(extended("北京市建国路 3 号 楼 内", after: "3 号") == "北京市建国路 3 号 楼")
        #expect(extended("北京市建国路3号楼", after: "3号") == "北京市建国路3号楼")
    }

    @Test("A number that no such word follows is not taken in")
    func numberAlone() {
        #expect(extended("北京市建国路1号 3天内送达", after: "1号") == "北京市建国路1号")
        #expect(extended("北京市建国路1号 12345", after: "1号") == "北京市建国路1号")
    }

    @Test("A range that nothing follows stays as it is")
    func nothingFollows() {
        #expect(extended("北京市建国路1号", after: "1号") == "北京市建国路1号")
        #expect(extended("北京市建国路1号，电话", after: "1号") == "北京市建国路1号")
    }

    @Test("What is in front of the range stays out of it")
    func startIsKept() {
        let text = "地址：北京市建国路 3 号 5 楼"
        let start = text.range(of: "北京")!.lowerBound
        let stop = text.range(of: "3 号")!.upperBound
        let range = AddressRule.extended(start..<stop, in: text)
        #expect(range.lowerBound == start)
        #expect(String(text[range]) == "北京市建国路 3 号 5 楼")
    }

    @Test("Only a handful of parts are taken in, so a long run does not take the whole line")
    func bounded() {
        let run = String(repeating: "1楼", count: 20)
        let text = "北京市建国路3号" + run
        let (_, range) = cut(text, after: "3号")
        let covered = String(text[AddressRule.extended(range, in: text)])
        #expect(covered.filter { $0 == "楼" }.count == 8)
    }
}
