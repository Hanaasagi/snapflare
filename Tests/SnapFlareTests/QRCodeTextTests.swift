import Foundation
import Testing

@testable import SnapFlare

/// The texts of the QR code tool (F-019), written out here as the specification lists them and
/// checked against the compiled catalog in both languages. Writing them twice is the point: a
/// typo in the catalog, or a wording that drifts away from the specification, shows up as a
/// difference.
@Suite("QRCodeText")
struct QRCodeTextTests {
    private struct Row {
        let key: String
        let english: String
        let chinese: String
    }

    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh_Hans_CN")

    private func bundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    /// Every key of the table "文案" of F-019, except the one with a plural (the number of codes),
    /// which the tests below ask for by count and the one with two numbers in it.
    private static let rows: [Row] = [
        Row(
            key: "editor.qr.scanning", english: "Looking for QR codes…", chinese: "正在查找二维码…"),
        Row(key: "editor.qr.empty", english: "No QR code found", chinese: "没有发现二维码"),
        Row(key: "editor.qr.show", english: "Show QR codes", chinese: "显示二维码"),
        Row(key: "editor.qr.hide", english: "Hide QR codes", chinese: "隐藏二维码"),
        Row(
            key: "editor.qr.scanning.help",
            english: "Searching the picture. The button is ready when it is done.",
            chinese: "正在图片里查找二维码，找完后按钮就能用。"),
        Row(
            key: "editor.qr.empty.help",
            english: "There is no QR code in the part of the picture that is kept.",
            chinese: "保留的图片范围里没有二维码。"),
        Row(
            key: "editor.qr.show.help",
            english: "Puts a badge on each QR code. Point at one to read what it says.",
            chinese: "在每个二维码上放一个标记，指向标记就能看到内容。"),
        Row(
            key: "editor.qr.hide.help", english: "Takes the badges off the picture.",
            chinese: "隐藏图片上的二维码标记。"),
        Row(key: "qr.badge.single", english: "QR code", chinese: "二维码"),
        Row(key: "qr.badge.hint", english: "Shows what the code says.", chinese: "显示二维码的内容。"),
        Row(key: "qr.card.link", english: "Link", chinese: "链接"),
        Row(key: "qr.card.text", english: "Text", chinese: "文本"),
        Row(
            key: "qr.card.unreadable",
            english: "This QR code does not hold text that can be read.",
            chinese: "这个二维码里没有能读出来的文字。"),
        Row(key: "qr.card.copy", english: "Copy", chinese: "复制"),
        Row(key: "qr.card.copied", english: "Copied", chinese: "已复制"),
        Row(key: "qr.card.open", english: "Open in Browser", chinese: "在浏览器中打开"),
        Row(key: "qr.card.expand", english: "Show All", chinese: "展开"),
        Row(key: "qr.card.collapse", english: "Show Less", chinese: "收起"),
    ]

    @Test("every text of the specification is in the compiled catalog, in both languages")
    func textsMatchTheSpecification() throws {
        let languages = [("en", \Row.english), ("zh-Hans", \Row.chinese)]
        for (language, text) in languages {
            let bundle = try bundle(language)
            for row in Self.rows {
                let actual = bundle.localizedString(forKey: row.key, value: "<missing>", table: nil)
                #expect(actual == row[keyPath: text], "\(row.key) in \(language)")
            }
        }
    }

    // MARK: The button

    private func title(_ state: QRCodeScan.ButtonState, _ language: String, _ locale: Locale)
        throws -> String
    {
        QRCodeText.buttonTitle(for: state, bundle: try bundle(language), locale: locale)
    }

    private func help(_ state: QRCodeScan.ButtonState, _ language: String, _ locale: Locale)
        throws -> String
    {
        QRCodeText.buttonHelp(for: state, bundle: try bundle(language), locale: locale)
    }

    @Test("the button says its name in each state, and while it is dimmed says why")
    func buttonTitles() throws {
        #expect(try title(.scanning, "en", english) == "Looking for QR codes…")
        #expect(try title(.empty, "en", english) == "No QR code found")
        #expect(try title(.available(2), "en", english) == "Show QR codes")
        #expect(try title(.showing(2), "en", english) == "Hide QR codes")
        #expect(try title(.scanning, "zh-Hans", chinese) == "正在查找二维码…")
        #expect(try title(.empty, "zh-Hans", chinese) == "没有发现二维码")
        #expect(try title(.available(2), "zh-Hans", chinese) == "显示二维码")
        #expect(try title(.showing(2), "zh-Hans", chinese) == "隐藏二维码")
    }

    @Test("the number of codes does not change the name of the button")
    func titlesDoNotDependOnTheNumber() throws {
        #expect(try title(.available(1), "en", english) == title(.available(30), "en", english))
        #expect(try title(.showing(1), "en", english) == title(.showing(30), "en", english))
    }

    @Test("the hint says what a tap does, or why there is nothing to tap")
    func buttonHelps() throws {
        #expect(
            try help(.scanning, "en", english)
                == "Searching the picture. The button is ready when it is done.")
        #expect(
            try help(.empty, "en", english)
                == "There is no QR code in the part of the picture that is kept.")
        #expect(
            try help(.available(1), "en", english)
                == "Puts a badge on each QR code. Point at one to read what it says.")
        #expect(try help(.showing(1), "en", english) == "Takes the badges off the picture.")
        #expect(try help(.empty, "zh-Hans", chinese) == "保留的图片范围里没有二维码。")
        #expect(try help(.showing(1), "zh-Hans", chinese) == "隐藏图片上的二维码标记。")
    }

    @Test("the value of the button is how many codes there are, as a plural, and none while dimmed")
    func buttonValues() throws {
        func value(_ state: QRCodeScan.ButtonState, _ language: String, _ locale: Locale) throws
            -> String?
        {
            QRCodeText.buttonValue(for: state, bundle: try bundle(language), locale: locale)
        }

        #expect(try value(.available(1), "en", english) == "1 QR code")
        #expect(try value(.available(2), "en", english) == "2 QR codes")
        #expect(try value(.showing(12), "en", english) == "12 QR codes")
        #expect(try value(.available(3), "zh-Hans", chinese) == "3 个二维码")
        #expect(try value(.scanning, "en", english) == nil)
        #expect(try value(.empty, "en", english) == nil)
    }

    // MARK: The badge and the card

    @Test("a badge says that it is a QR code, and which one when there are several")
    func badgeLabels() throws {
        let en = try bundle("en")
        let zh = try bundle("zh-Hans")

        #expect(QRCodeText.badgeLabel(index: 1, of: 1, bundle: en, locale: english) == "QR code")
        #expect(
            QRCodeText.badgeLabel(index: 2, of: 3, bundle: en, locale: english) == "QR code 2 of 3")
        #expect(QRCodeText.badgeLabel(index: 1, of: 1, bundle: zh, locale: chinese) == "二维码")
        #expect(QRCodeText.badgeLabel(index: 2, of: 3, bundle: zh, locale: chinese) == "二维码 2 / 3")
        #expect(
            QRCodeText.badgeLabel(index: 12, of: 20, bundle: en, locale: english)
                == "QR code 12 of 20")
    }

    @Test("the card says what kind of thing the code holds, and what it says when it holds none")
    func kinds() throws {
        let en = try bundle("en")
        let link = QRPayload(decoded: "https://example.com")

        #expect(QRCodeText.kind(of: link, bundle: en, locale: english) == "Link")
        #expect(QRCodeText.kind(of: .text("Hello"), bundle: en, locale: english) == "Text")
        #expect(QRCodeText.kind(of: .unreadable, bundle: en, locale: english) == nil)
        #expect(
            QRCodeText.unreadable(bundle: en, locale: english)
                == "This QR code does not hold text that can be read.")
        #expect(
            QRCodeText.kind(of: link, bundle: try bundle("zh-Hans"), locale: chinese) == "链接")
        #expect(
            QRCodeText.unreadable(bundle: try bundle("zh-Hans"), locale: chinese)
                == "这个二维码里没有能读出来的文字。")
    }

    @Test("without a bundle the locale chooses the language, as a preview in Chinese needs")
    func theLocaleChoosesTheLanguage() {
        #expect(QRCodeText.copy(locale: english) == "Copy")
        #expect(QRCodeText.copy(locale: chinese) == "复制")
        #expect(QRCodeText.copied(locale: chinese) == "已复制")
        #expect(QRCodeText.open(locale: chinese) == "在浏览器中打开")
        #expect(QRCodeText.expand(locale: english) == "Show All")
        #expect(QRCodeText.collapse(locale: chinese) == "收起")
        #expect(QRCodeText.badgeHint(locale: chinese) == "显示二维码的内容。")
        #expect(QRCodeText.buttonTitle(for: .empty, locale: chinese) == "没有发现二维码")
    }
}
