import Foundation

/// The words that say what the value beside them is (F-103): "手机号码", "Secret Key", "联系人".
///
/// A page with its labels in one column and its values in the next, as a table or a card has, is
/// read by the recognizer as one line for each. The line of a value then says nothing of what it
/// is: the label does. The rules over the text of a line find the values that have a form of their
/// own; a name or a password has none, and a number that the recognizer misread has lost its form
/// but not its label.
///
/// Only a line that is a label and nothing else is one, with the colon or the star that may be
/// after or before it. And only what is surely one: the heading of a card ("主要联系人") is not,
/// because the person is under it and not beside it.
enum SensitiveLabels {
    /// What the value beside a label is.
    enum Kind: Equatable, Sendable {
        case phoneNumber
        case idNumber
        case bankCard
        case address
        /// The name of a person in one value: "林晓宁", "Emily Parker".
        case name
        /// A family name or a given name on its own: "林", "Emily".
        case partOfName
        case secret

        var category: SensitiveCategory {
            switch self {
            case .phoneNumber: .phoneNumber
            case .idNumber: .idNumber
            case .bankCard: .bankCard
            case .address: .address
            case .name, .partOfName: .name
            case .secret: .secret
            }
        }
    }

    /// What `text` is the label of, or nil when it is not a label.
    ///
    /// A label is judged by its letters and digits alone: the case, the blanks and the marks
    /// between the words and round them do not matter. The words of a label of a number or of a
    /// secret may have more before them ("Home Phone", "Wi-Fi Password"); the labels of a name and
    /// of an address are exactly these and no more, since "Contact Us" and "Email Address" are not
    /// them.
    static func kind(of text: String) -> Kind? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= longestLabel else { return nil }
        let key = compact(trimmed)
        guard !key.isEmpty else { return nil }
        return vocabularies.first { $0.matches(key) }?.kind
    }

    /// Whether `value` can be what a label of `kind` is the label of. A value that is a label
    /// itself, the heading of a column of a table ("部门"), a button ("复制") and a place for a
    /// value ("请输入姓名") are not.
    static func accepts(_ value: String, as kind: Kind) -> Bool {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, Self.kind(of: text) == nil, !columnHeadings.contains(compact(text))
        else { return false }
        switch kind {
        case .phoneNumber: return isPhoneNumber(text)
        case .idNumber: return isIDNumber(text)
        case .bankCard: return isCardNumber(text)
        case .address: return isAddress(text)
        case .name: return isName(text)
        case .partOfName: return isPartOfName(text)
        case .secret: return isSecret(text)
        }
    }

    // MARK: The labels

    /// The most characters a label has: "Access Key ID" has 13. A sentence that ends in the words
    /// of a label is longer.
    private static let longestLabel = 24

    private struct Vocabulary {
        let kind: Kind
        /// The labels that are exactly one of these.
        let whole: Set<String>
        /// The labels that end with one of these.
        let endings: [String]

        init(_ kind: Kind, whole: [String] = [], endings: [String] = []) {
            self.kind = kind
            self.whole = Set(whole.map(SensitiveLabels.compact))
            self.endings = endings.map(SensitiveLabels.compact)
        }

        func matches(_ key: String) -> Bool {
            whole.contains(key) || endings.contains { key.hasSuffix($0) }
        }
    }

    /// The words of the labels of each kind, in the order that a label is looked up in: the first
    /// kind that has it wins, so the label of the password of a phone is the label of a secret.
    private static let vocabularies: [Vocabulary] = [
        Vocabulary(
            .secret,
            endings: [
                "password", "passcode", "passphrase", "secret", "secret key", "token", "api key",
                "apikey", "access key", "access key id", "private key", "signing key",
                "encryption key", "license key", "security code", "cvv", "cvc",
                "密码", "口令", "密钥", "秘钥", "私钥", "令牌", "安全码", "验证码",
            ]),
        Vocabulary(
            .idNumber,
            endings: [
                "身份证号", "身份证号码", "身份证", "证件号", "证件号码", "id number", "id no",
                "id card", "id card number", "passport number", "passport no",
            ]),
        Vocabulary(
            .bankCard,
            endings: [
                "银行卡号", "银联卡号", "信用卡号", "借记卡号", "储蓄卡号", "卡号", "银行卡", "信用卡",
                "借记卡", "储蓄卡", "银行账号", "card number", "card no", "credit card",
                "debit card", "bank card", "account number",
            ]),
        Vocabulary(
            .phoneNumber,
            whole: ["tel", "fax", "cell", "手机", "座机", "传真"],
            endings: [
                "手机号", "手机号码", "电话", "电话号码", "联系电话", "联系方式", "phone",
                "phone number", "mobile", "mobile number", "telephone", "telephone number",
            ]),
        Vocabulary(
            .address,
            whole: [
                "address", "home address", "billing address", "shipping address",
                "mailing address", "delivery address", "street address", "work address",
                "office address", "company address", "registered address",
            ],
            endings: ["地址", "住址", "所在地"]),
        Vocabulary(.name, whole: chineseNameLabels + latinNameLabels),
        Vocabulary(
            .partOfName,
            whole: [
                "姓", "名", "姓氏", "first name", "last name", "given name", "family name",
                "surname", "middle name",
            ]),
    ]

    /// The labels of the name of a person, which `NameRule` looks for in a line with a colon.
    static let chineseNameLabels = [
        "姓名", "联系人", "联系人姓名", "收件人", "收件人姓名", "收货人", "收货人姓名", "真实姓名",
        "客户姓名", "用户姓名", "持卡人", "持卡人姓名", "户名", "开户名", "账户名", "法人",
        "法定代表人", "申请人", "申请人姓名", "紧急联系人", "备用联系人", "患者姓名", "学生姓名",
        "家长姓名", "购买人", "订购人",
    ]

    static let latinNameLabels = [
        "Contact", "Contact Name", "Contact Person", "Full Name", "Customer Name", "Recipient",
        "Recipient Name", "Cardholder", "Cardholder Name", "Card Holder", "Account Holder",
        "Account Holder Name", "Emergency Contact", "Patient Name", "Student Name",
        "Parent Name", "Real Name", "Legal Name", "Passenger Name", "Billing Name",
    ]

    /// The letters and digits of `text`, in small letters: what a label is judged by.
    private static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    // MARK: The values

    /// What a table says at the head of a column, in the languages of the labels. In a row of
    /// headings, the one beside "姓名" is the heading of the next column ("部门"), and it has the
    /// form of a name; this and the others like it are the value of no label. The headings that
    /// are labels themselves ("电话", "手机号") are told by `kind(of:)` and are not listed.
    ///
    /// These are the common ones, not all of them. To tell a heading from a value by where the
    /// lines are on the page, without any words, is the work of the layout layer of ADR-029.
    private static let columnHeadings: Set<String> = Set(
        [
            "部门", "部門", "职位", "職位", "职务", "職務", "岗位", "崗位", "角色", "性别", "性別",
            "年龄", "年齡", "学号", "學號", "工号", "工號", "班级", "班級", "公司", "单位", "單位",
            "邮箱", "郵箱", "邮件", "郵件", "电子邮件", "電子郵件", "信箱", "备注", "備註", "状态",
            "狀態", "类型", "類型", "日期", "时间", "時間", "创建时间", "創建時間", "建立時間",
            "更新时间", "更新時間", "最后登录", "最後登入", "编号", "編號", "序号", "序號", "操作",
            "department", "position", "job title", "role", "email", "email address", "e-mail",
            "company", "company name", "status", "type", "notes", "remarks", "date", "created",
            "created at", "updated", "updated at", "last login", "last active", "actions",
        ].map(compact))

    /// A digit: the ones of the Latin alphabet and the ones of the full width.
    private static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character) || ("０"..."９").contains(character)
    }

    private static let phoneMarks: Set<Character> = [
        "+", "＋", "(", ")", "（", "）", "-", "－", ".", " ", "·",
    ]

    private static func isPhoneNumber(_ text: String) -> Bool {
        (7...15).contains(text.filter(isDigit).count)
            && text.allSatisfy { isDigit($0) || phoneMarks.contains($0) }
    }

    /// 15 to 18 characters: digits, and an X at the end that stands for 10.
    private static func isIDNumber(_ text: String) -> Bool {
        let characters = text.filter { !$0.isWhitespace }
        guard (15...18).contains(characters.count), let last = characters.last else {
            return false
        }
        return characters.dropLast().allSatisfy(isDigit) && (isDigit(last) || "Xx".contains(last))
    }

    private static func isCardNumber(_ text: String) -> Bool {
        (12...19).contains(text.filter(isDigit).count)
            && text.allSatisfy { isDigit($0) || " -－".contains($0) }
    }

    /// What is clearly another thing than a place: a web address, an email address, a number of
    /// the internet or of a network card, and the name of a host.
    private static let notAPlace = Pattern(
        #"^(?:[A-Za-z][A-Za-z0-9+.\-]*://\S*|\S+@\S+\.\S+|(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?::[0-9]+)?"#
            + #"|(?:[0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}"#
            + #"|[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+(?::[0-9]+)?(?:/\S*)?)$"#)

    private static func isAddress(_ text: String) -> Bool {
        (4...200).contains(text.count) && text.contains { $0.isLetter || $0.isNumber }
            && !notAPlace.isMatch(text)
    }

    private static let chineseName = Pattern(#"^[\p{Han}·•]{2,6}$"#)
    private static let chinesePartOfName = Pattern(#"^\p{Han}{1,4}$"#)

    /// What is written where a name is not yet: it is the same in any field.
    private static let notNames: Set<String> = [
        "暂无", "未填写", "未知", "无", "匿名", "保密", "同上", "待定", "不详", "未设置", "未命名", "默认",
        "管理员", "系统", "客户", "用户", "本人", "访客", "游客", "n/a", "na", "unknown", "anonymous",
        "not set", "not provided", "not available", "not specified", "same as above",
        "to be determined", "support team", "customer service", "customer support",
        "sales team", "help desk", "technical support", "no name",
    ]

    /// How a place for a name begins. No family name begins with one of these.
    private static let namePlaceholderStarts = [
        "请", "暂", "未", "待", "点击", "输入", "选择", "填写", "添加", "please ", "click ", "tap ",
        "enter ", "select ", "choose ", "add ", "type ",
    ]

    /// Words in the middle of a name that are not capitalized: Anne Marie van Dyke.
    private static let particles: Set<String> = [
        "van", "von", "de", "der", "den", "di", "da", "del", "della", "la", "le", "bin", "al",
        "el", "ibn", "ter", "dos", "das", "du", "y",
    ]

    private static func isPlaceholder(_ text: String) -> Bool {
        let lowercased = text.lowercased()
        return notNames.contains(lowercased)
            || namePlaceholderStarts.contains { lowercased.hasPrefix($0) }
    }

    /// A capital letter, and more letters, hyphens, apostrophes and points (initials have one).
    private static func isCapitalized(_ word: String) -> Bool {
        guard let first = word.first, first.isUppercase else { return false }
        return word.dropFirst().allSatisfy { $0.isLetter || "'’.-".contains($0) }
    }

    /// 2 to 6 Chinese characters, or 2 to 4 words that begin with a capital letter.
    private static func isName(_ text: String) -> Bool {
        guard !isPlaceholder(text) else { return false }
        if chineseName.isMatch(text) { return true }
        let words = text.split(separator: " ").map(String.init)
        guard (2...4).contains(words.count), let first = words.first, let last = words.last,
            isCapitalized(first), isCapitalized(last)
        else { return false }
        return words.allSatisfy { isCapitalized($0) || particles.contains($0) }
    }

    /// 1 to 4 Chinese characters, or one word that begins with a capital letter.
    private static func isPartOfName(_ text: String) -> Bool {
        guard !isPlaceholder(text) else { return false }
        return chinesePartOfName.isMatch(text) || (text.count >= 2 && isCapitalized(text))
    }

    /// What a button of the line of a secret says, and what is there when there is no secret.
    private static let notSecrets: Set<String> = Set(
        [
            "copy", "copied", "show", "hide", "reveal", "view", "edit", "delete", "remove", "reset",
            "regenerate", "revoke", "rotate", "create", "generate", "new", "add", "manage",
            "change", "update", "more", "none", "not set", "unset", "hidden", "masked",
            "redacted", "click to copy", "click to reveal", "click to view",
            "复制", "已复制", "显示", "隐藏", "查看", "编辑", "删除", "移除", "重置", "重新生成", "撤销",
            "轮换", "创建", "生成", "新建", "添加", "管理", "修改", "更多", "无", "暂无", "未设置",
            "已设置", "已隐藏", "点击复制", "点击查看", "点击显示",
        ].map(compact))

    /// At least 4 characters, a letter or a digit among them, not a button, and not a sentence: a
    /// secret has few blanks, and a line of words with no digit in it is something said.
    private static func isSecret(_ text: String) -> Bool {
        guard (4...300).contains(text.count), text.contains(where: { $0.isLetter || $0.isNumber }),
            !notSecrets.contains(compact(text))
        else { return false }
        let blanks = text.filter { $0 == " " }.count
        return blanks < 4 && (blanks < 2 || text.contains(where: \.isNumber))
    }
}
