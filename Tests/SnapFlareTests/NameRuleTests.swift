import Testing

@testable import SnapFlare

/// The names of people that a label in the same line says are names (F-103): "联系人：林晓宁",
/// "Contact: Emily Parker".
struct NameRuleTests {
    private func found(_ text: String) -> [String] {
        NameRule.matches(in: text).map { String(text[$0.range]) }
    }

    @Test(
        "The name after a label and a colon is found, and the label is not part of it",
        arguments: [
            ("联系人：林晓宁", "林晓宁"), ("联系人: 林晓宁", "林晓宁"), ("姓名：欧阳娜娜", "欧阳娜娜"),
            ("收件人：林晓宁，电话 13800001234", "林晓宁"), ("主要联系人：林晓宁", "林晓宁"),
            ("持卡人 ： 林晓宁", "林晓宁"), ("Contact: Emily Parker", "Emily Parker"),
            ("contact: Emily Parker", "Emily Parker"), ("Fullname: Emily Parker", "Emily Parker"),
            ("Full name: Emily Parker, Seattle", "Emily Parker"),
            ("CARDHOLDER：Emily Parker", "Emily Parker"),
            ("Recipient: Mary-Jane O’Neil", "Mary-Jane O’Neil"),
        ])
    func afterALabelAndAColon(text: String, name: String) {
        #expect(found(text) == [name])
        #expect(NameRule.matches(in: text).map(\.category) == [.name])
    }

    @Test("A line that is a label and a name, with no colon, is found: they were read as one")
    func aLabelAndANameInOneLine() {
        #expect(found("联系人 林晓宁") == ["林晓宁"])
        #expect(found("  姓名   林晓宁  ") == ["林晓宁"])
        #expect(found("Contact Emily Parker") == ["Emily Parker"])
        #expect(found("Recipient   Emily Parker") == ["Emily Parker"])
        // The case of the label is of no matter.
        #expect(found("CONTACT Emily Parker") == ["Emily Parker"])
        #expect(found("cardholder Emily Parker") == ["Emily Parker"])
    }

    @Test("Words that go on after a name without a colon are not taken for the name")
    func aLabelInTheMiddleOfAnotherLine() {
        #expect(found("联系人 林晓宁 请及时回复").isEmpty)
        #expect(found("Contact Emily Parker for details").isEmpty)
        #expect(found("请联系联系人 如有问题").isEmpty)
    }

    @Test("A label with no colon begins the line, or what is after it is not taken for a name")
    func aLabelAfterOtherWords() {
        #expect(found("Please contact Emily Parker").isEmpty)
        #expect(found("For questions, contact Emily Parker").isEmpty)
        #expect(found("如有问题请联系联系人 林晓宁").isEmpty)
    }

    @Test(
        "What is after the label and is not the name of a person is left alone",
        arguments: [
            "联系人：", "联系人：暂无", "联系人：未填写", "联系人：匿名", "联系人：林", "联系人：13800001234",
            "联系人：xiaoning", "Contact: Support Team", "Contact: emily parker", "Contact: Emily",
            "Contact: 13800001234", "Contact: ", "Contact: Not Provided", "Name: Emily Parker",
            "File Name: Annual Report", "Contacts: Emily Parker", "Contact us: Mon to Fri",
            "Contact Support Team", "姓名", "Contact",
            // The label is the end of a longer word, or is joined to the name with no mark.
            "Subcontact: Emily Parker", "联系人林晓宁",
        ])
    func notNames(_ text: String) {
        #expect(found(text).isEmpty, "\(text)")
    }

    @Test("A row of headings, read as one line, has no name in it")
    func aRowOfHeadings() {
        for text in ["姓名 部门", "姓名 部門", "联系人 职位", "Contact Job Title", "Full Name Email Address"] {
            #expect(found(text).isEmpty, "\(text)")
        }
    }

    @Test("Two names in a line are two matches")
    func twoNames() {
        #expect(found("联系人：林晓宁 收件人：王小明") == ["林晓宁", "王小明"])
    }

    @Test("A text with nothing in it that is a name gives nothing")
    func nothing() {
        #expect(found("").isEmpty)
        #expect(found("Total: 1,234.56 USD  Order #A12345").isEmpty)
    }
}
