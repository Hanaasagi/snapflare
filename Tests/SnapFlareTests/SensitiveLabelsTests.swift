import Testing

@testable import SnapFlare

/// What a label says that the value beside it is, and what a value may look like for each kind of
/// label (F-103).
struct SensitiveLabelsTests {
    typealias Kind = SensitiveLabels.Kind

    // MARK: Labels

    @Test(
        "A line that is a label says what the value beside it is",
        arguments: [
            ("手机号码", Kind.phoneNumber), ("手机号", .phoneNumber), ("电话", .phoneNumber),
            ("联系电话", .phoneNumber), ("Phone", .phoneNumber), ("Mobile Number", .phoneNumber),
            ("Home Phone", .phoneNumber), ("身份证号", .idNumber), ("证件号码", .idNumber),
            ("ID Number", .idNumber), ("ID Card Number", .idNumber), ("银联卡号", .bankCard),
            ("Visa 卡号", .bankCard), ("Card Number", .bankCard), ("办公地址", .address),
            ("收货地址", .address), ("Address", .address), ("Billing Address", .address),
            ("联系人", .name), ("姓名", .name), ("收件人", .name), ("Contact", .name),
            ("Full Name", .name), ("Cardholder", .name), ("First Name", .partOfName),
            ("姓", .partOfName), ("Secret Key", .secret), ("GitHub Token", .secret),
            ("Access Key ID", .secret), ("API Key", .secret), ("Password", .secret),
            ("登录密码", .secret), ("密钥", .secret), ("验证码", .secret),
        ])
    func kinds(label: String, kind: Kind) {
        #expect(SensitiveLabels.kind(of: label) == kind)
    }

    @Test(
        "Colons, stars, blanks, the case and the way the words are joined do not matter",
        arguments: [
            "手机号码：", "手机号码:", "  手机号码  ", "* 手机号码", "手机号码 *", "＊手机号码",
            "手机 号码", "手机号码 ：",
        ])
    func chineseLabelsAreTheSameWhatIsAroundThem(_ text: String) {
        #expect(SensitiveLabels.kind(of: text) == .phoneNumber)
    }

    @Test(
        "A label of letters is the same in any case and with any joint between its words",
        arguments: [
            "ACCESS KEY ID", "access key id", "Access  Key  ID", "Access-Key-ID", "access_key_id",
            "AccessKeyID", "Access Key ID:", "* Access Key ID *",
        ])
    func latinLabelsAreTheSameWhatIsAroundThem(_ text: String) {
        #expect(SensitiveLabels.kind(of: text) == .secret)
    }

    @Test("A word that says something is the label of what its last words say")
    func theEndOfALabelSaysWhatItIs() {
        #expect(SensitiveLabels.kind(of: "Wi-Fi Password") == .secret)
        #expect(SensitiveLabels.kind(of: "Client Secret") == .secret)
        #expect(SensitiveLabels.kind(of: "新密码") == .secret)
        #expect(SensitiveLabels.kind(of: "紧急联系电话") == .phoneNumber)
        #expect(SensitiveLabels.kind(of: "家庭住址") == .address)
    }

    @Test("A label that could be two kinds is the one that comes first: secret, ID, card, phone")
    func theMoreSpecificKindWins() {
        // The password of a phone is a password, and the number of an ID card is not a card.
        #expect(SensitiveLabels.kind(of: "Phone Password") == .secret)
        #expect(SensitiveLabels.kind(of: "ID Card Number") == .idNumber)
    }

    @Test(
        "What is not a label says nothing about the line beside it",
        arguments: [
            "Order", "订单编号", "API Endpoint", "Time zone", "服务时段", "Tokenizer", "Secretary",
            "Name", "名称", "File Name", "Headline", "Max tokens", "邮箱", "Email Address",
            // The headings of cards: the person is what is under them, not what is beside them.
            "主要联系人", "海外联系人", "Contact us", "Contacts", "Contact Details",
            // Too long for a label: a sentence that ends in one.
            "Please enter your password to continue with the login",
            "这是一句很长的说明文字用来说明这里应当填写的是您本人的手机号码",
            // Nothing in it at all.
            "", "   ", "：", "***",
        ])
    func notLabels(_ text: String) {
        #expect(SensitiveLabels.kind(of: text) == nil)
    }

    // MARK: Values

    @Test("A value that has the form of a phone number is accepted for a phone label")
    func phoneValues() {
        for value in [
            "138 0000 1234", "13800001234", "+1 (415) 555-0138", "（010）8888 1234", "010-88881234",
            "+86 138-0000-1234", "555-0138", "415.555.0138", "010－88881234", "＋1 415 555 0138",
            "１３８００００１２３４",
        ] {
            #expect(SensitiveLabels.accepts(value, as: .phoneNumber), "\(value)")
        }
        for value in [
            "2026-12-01 14:35", "ABC", "12345", "暂无", "未设置", "138 0000 1234 5678 9012 3456",
            "Call us", "",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .phoneNumber), "\(value)")
        }
    }

    @Test("A value that has the form of an ID number is accepted for an ID label")
    func idValues() {
        for value in [
            "310101199001011234", "31010119900101123X", "31010119900101123x",
            "3101 0119 9001 0112 34", "310101900101123",
        ] {
            #expect(SensitiveLabels.accepts(value, as: .idNumber), "\(value)")
        }
        for value in [
            "12345", "已认证", "310101199001011234567", "3101011990010112345", "31010119900101",
            "身份证号", "31010119900101123Y",
            // A letter anywhere but at the end is not an ID number.
            "3101011990A101123X", "310101199001011A34",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .idNumber), "\(value)")
        }
    }

    @Test("A value that has the form of a card number is accepted for a card label")
    func cardValues() {
        for value in [
            "6222 0200 0000 0000 000", "4111 1111 1111 1111", "6222-0200-0000-0000",
            "6222－0200－0000－0000", "6222 0200 0000",
        ] {
            #expect(SensitiveLabels.accepts(value, as: .bankCard), "\(value)")
        }
        for value in [
            "1234 5678", "未绑定", "6222 0200 000", "6222 0200 0000 0000 0000",
            "4111 1111 1111 1111 1111 1111", "6222 0200 0000 000A",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .bankCard), "\(value)")
        }
    }

    @Test("What can be a place is accepted for an address label, and what is another thing is not")
    func addressValues() {
        for value in ["上海市浦东新区示例路 88 号 2 栋 601 室", "123 Example Ave, Apt 4B", "Seattle, WA 98101"] {
            #expect(SensitiveLabels.accepts(value, as: .address), "\(value)")
        }
        for value in [
            "192.168.1.1", "00:1A:2B:3C:4D:5E", "https://example.com/a", "a@example.com",
            "api.example.com", "无", "暂无", "",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .address), "\(value)")
        }
    }

    @Test("A name of 2 to 6 Chinese characters, or of 2 to 4 capitalized words, is accepted")
    func nameValues() {
        for value in [
            "林晓宁", "欧阳娜娜", "买买提·艾力", "Emily Parker", "Mary-Jane O’Neil", "Jean-Luc Picard",
            "Anne Marie van Dyke", "Simone de Beauvoir", "John F. Kennedy",
        ] {
            #expect(SensitiveLabels.accepts(value, as: .name), "\(value)")
        }
        for value in [
            "暂无", "未填写", "匿名", "同上", "N/A", "Emily", "emily parker", "联系人", "Phone Number",
            "Support Team", "Not Provided", "林", "Emily Parker Smith Jones Brown", "13800001234",
            "van Dyke", "Anne van", "Emily 13800001234", "Emily parker Smith",
            // What a field says before anyone has typed in it.
            "请填写联系人", "请输入姓名", "未填写姓名", "点击添加", "输入姓名", "选择联系人", "填写姓名",
            "添加联系人", "待补充", "暂未填写", "Please Enter", "Click Here", "Tap Here", "Enter Name",
            "Select Contact", "Choose One", "Add Contact", "Type Here",
            "",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .name), "\(value)")
        }
    }

    @Test(
        "The heading of a column of a table is no value, whatever the label before it is",
        arguments: [
            "部门", "部門", "职位", "職位", "职务", "岗位", "性别", "性別", "年龄", "年齡", "学号", "工号",
            "班级", "备注", "備註", "状态", "狀態", "公司", "单位", "角色", "类型", "邮箱", "電子郵件",
            "创建时间", "更新时间", "Department", "Job Title", "Email Address", "E-mail", "Status",
            "Role", "Notes", "Created At", "created_at", "Last Login", "Actions", "Company Name",
        ])
    func columnHeadingsAreNoValues(_ heading: String) {
        for kind in [Kind.name, .partOfName, .address, .secret] {
            #expect(!SensitiveLabels.accepts(heading, as: kind), "\(heading) as \(kind)")
        }
    }

    @Test("Only the whole of a cell is a heading: a longer cell with one in it is still a value")
    func aHeadingInsideAValue() {
        #expect(SensitiveLabels.accepts("欧阳部门", as: .name))
        #expect(SensitiveLabels.accepts("Role1234", as: .secret))
    }

    @Test("A family name or a given name may be one word")
    func partOfNameValues() {
        for value in ["林", "晓宁", "欧阳娜娜", "Emily", "O’Neil", "Parker", "Li"] {
            #expect(SensitiveLabels.accepts(value, as: .partOfName), "\(value)")
        }
        for value in [
            "暂无", "n/a", "emily", "First Name", "Not Provided", "13800001234", "E", "欧阳娜娜娜",
            "请填写", "",
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .partOfName), "\(value)")
        }
    }

    @Test("Whatever is there is accepted for a secret label, but a button or a place for a value")
    func secretValues() {
        for value in [
            "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY", "hunter22", "abcd", "p@ss w0rd",
            "AKIAIOSFODNN7EXAMPLE", "open sesame 42",
        ] {
            #expect(SensitiveLabels.accepts(value, as: .secret), "\(value)")
        }
        for value in [
            "Copy", "复制", "显示", "Show", "Reveal", "••••••••", "********", "abc", "Token",
            "获取验证码", "The token is shown only once", "Reveal token", "暂无", "未设置", "",
            "open sesame please", "a b c d e1", "重新生成", "Regenerate", "点击复制",
            String(repeating: "a1", count: 151),
        ] {
            #expect(!SensitiveLabels.accepts(value, as: .secret), "\(value)")
        }
    }

    @Test("A value that is a label itself is not the value of the label before it")
    func aLabelIsNoValue() {
        #expect(!SensitiveLabels.accepts("手机号码", as: .address))
        #expect(!SensitiveLabels.accepts("Phone", as: .secret))
        #expect(!SensitiveLabels.accepts("联系人", as: .name))
    }

    @Test("Each kind of label has the category of what it finds")
    func categories() {
        #expect(Kind.phoneNumber.category == .phoneNumber)
        #expect(Kind.idNumber.category == .idNumber)
        #expect(Kind.bankCard.category == .bankCard)
        #expect(Kind.address.category == .address)
        #expect(Kind.name.category == .name)
        #expect(Kind.partOfName.category == .name)
        #expect(Kind.secret.category == .secret)
    }
}
