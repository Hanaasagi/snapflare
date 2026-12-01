import Foundation
import Testing

@testable import SnapFlare

/// The texts of the automatic mosaic (F-103), written out here as the specification lists them
/// and checked against the compiled catalog in both languages. Writing them twice is the point: a
/// typo in the catalog, or a wording that drifts away from the specification, shows up as a
/// difference.
@Suite("AutoMosaicStrings")
struct AutoMosaicStringsTests {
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

    /// Every key of the table "文案" of F-103 that belongs to the editor, except the two with a
    /// plural (the title of the button that clears, and the note of the places covered), which
    /// the tests below ask for by count.
    private static let rows: [Row] = [
        Row(key: "editor.autoMosaic.idle", english: "Smart Mosaic", chinese: "智能马赛克"),
        Row(
            key: "editor.autoMosaic.detecting", english: "Smart Mosaic (detecting…)",
            chinese: "智能马赛克（识别中…）"),
        Row(
            key: "editor.autoMosaic.idle.help",
            english: "Finds sensitive info in the picture and covers it with mosaic.",
            chinese: "找出图中的敏感信息并打上马赛克。"),
        Row(
            key: "editor.autoMosaic.detecting.help",
            english: "Detecting. To cancel, use Stop on the picture.",
            chinese: "正在识别。要取消，请点图上的“停止”。"),
        Row(
            key: "editor.autoMosaic.clear.help",
            english: "Removes the mosaic that was added automatically. Regions you changed stay.",
            chinese: "清除自动打上的马赛克，你改过的区域会保留。"),
        Row(
            key: "editor.autoMosaic.capsule", english: "Looking for sensitive info…",
            chinese: "正在识别敏感信息…"),
        Row(
            key: "editor.autoMosaic.capsule.copy",
            english: "Will copy when detection finishes…", chinese: "识别完成后自动复制…"),
        Row(
            key: "editor.autoMosaic.capsule.save",
            english: "Will save when detection finishes…", chinese: "识别完成后自动保存…"),
        Row(key: "editor.autoMosaic.stop", english: "Stop", chinese: "停止"),
        Row(
            key: "editor.autoMosaic.toast.none",
            english:
                "No sensitive info was found. Detection can miss things, so take a look yourself.",
            chinese: "没有识别到敏感信息。识别可能有遗漏，请自己再看一眼。"),
        Row(
            key: "editor.autoMosaic.toast.covered",
            english: "Everything it found already has mosaic on it.",
            chinese: "识别到的地方都已经有马赛克了。"),
        Row(
            key: "editor.autoMosaic.toast.failed",
            english:
                "Auto mosaic didn’t finish and the picture is unchanged. Try again, or use the mosaic tool.",
            chinese: "没能完成自动马赛克，图片还是原样的。可以再试一次，或用马赛克工具手动涂。"),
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

    private func title(_ state: AutoMosaic.ButtonState, _ language: String, _ locale: Locale)
        throws -> String
    {
        AutoMosaicText.buttonTitle(for: state, bundle: try bundle(language), locale: locale)
    }

    private func help(_ state: AutoMosaic.ButtonState, _ language: String, _ locale: Locale)
        throws -> String
    {
        AutoMosaicText.buttonHelp(for: state, bundle: try bundle(language), locale: locale)
    }

    @Test("the button says its name, in each state, and with regions how many a tap clears")
    func buttonTitles() throws {
        #expect(try title(.idle, "en", english) == "Smart Mosaic")
        #expect(try title(.detecting, "en", english) == "Smart Mosaic (detecting…)")
        #expect(try title(.hasRegions(1), "en", english) == "Clear Smart Mosaic (1 place)")
        #expect(try title(.hasRegions(5), "en", english) == "Clear Smart Mosaic (5 places)")
        #expect(try title(.idle, "zh-Hans", chinese) == "智能马赛克")
        #expect(try title(.detecting, "zh-Hans", chinese) == "智能马赛克（识别中…）")
        #expect(try title(.hasRegions(5), "zh-Hans", chinese) == "清除智能马赛克（5 处）")
    }

    @Test("the tooltip has the whole number: the button has no room for one, so nothing cuts it")
    func manyRegions() throws {
        #expect(
            try title(.hasRegions(1_234), "en", english) == "Clear Smart Mosaic (1,234 places)")
        #expect(try title(.hasRegions(1_234), "zh-Hans", chinese) == "清除智能马赛克（1,234 处）")
    }

    @Test("the hint says what a tap does, and while it detects, how to stop")
    func buttonHelps() throws {
        #expect(
            try help(.idle, "en", english)
                == "Finds sensitive info in the picture and covers it with mosaic.")
        #expect(
            try help(.detecting, "en", english) == "Detecting. To cancel, use Stop on the picture.")
        #expect(
            try help(.hasRegions(5), "en", english)
                == "Removes the mosaic that was added automatically. Regions you changed stay.")
        #expect(try help(.idle, "zh-Hans", chinese) == "找出图中的敏感信息并打上马赛克。")
        #expect(try help(.detecting, "zh-Hans", chinese) == "正在识别。要取消，请点图上的“停止”。")
        #expect(
            try help(.hasRegions(5), "zh-Hans", chinese) == "清除自动打上的马赛克，你改过的区域会保留。")
    }

    @Test("the capsule says that it looks, or what waits for it")
    func capsule() throws {
        func text(_ waiting: AutoMosaic.Export?, _ language: String, _ locale: Locale) throws
            -> String
        {
            AutoMosaicText.capsule(waiting: waiting, bundle: try bundle(language), locale: locale)
        }

        #expect(try text(nil, "en", english) == "Looking for sensitive info…")
        #expect(try text(.copy, "en", english) == "Will copy when detection finishes…")
        #expect(try text(.save, "en", english) == "Will save when detection finishes…")
        #expect(try text(nil, "zh-Hans", chinese) == "正在识别敏感信息…")
        #expect(try text(.copy, "zh-Hans", chinese) == "识别完成后自动复制…")
        #expect(try text(.save, "zh-Hans", chinese) == "识别完成后自动保存…")
    }

    @Test("the button of the capsule says Stop")
    func stopWords() throws {
        #expect(AutoMosaicText.stop(bundle: try bundle("en"), locale: english) == "Stop")
        #expect(AutoMosaicText.stop(bundle: try bundle("zh-Hans"), locale: chinese) == "停止")
        // Without a bundle the locale chooses the language.
        #expect(AutoMosaicText.stop(locale: english) == "Stop")
        #expect(AutoMosaicText.stop(locale: chinese) == "停止")
    }

    @Test("the note says how many places were covered, and English tells one from several")
    func noteWithTheCount() throws {
        func text(_ count: Int, _ language: String, _ locale: Locale) throws -> String {
            AutoMosaicText.toast(
                .applied(count), bundle: try bundle(language), locale: locale)
        }

        #expect(
            try text(1, "en", english)
                == "Covered 1 place automatically. Detection can miss or misjudge, so please check."
        )
        #expect(
            try text(2, "en", english)
                == "Covered 2 places automatically. Detection can miss or misjudge, so please check."
        )
        #expect(
            try text(1_200, "en", english)
                == "Covered 1,200 places automatically. Detection can miss or misjudge, so please check."
        )
        // Chinese has one form for all.
        #expect(try text(1, "zh-Hans", chinese) == "已自动打上 1 处马赛克。识别可能有遗漏或误判，请检查。")
        #expect(try text(12, "zh-Hans", chinese) == "已自动打上 12 处马赛克。识别可能有遗漏或误判，请检查。")
    }

    @Test("without a bundle the locale chooses the language, as a view given a locale needs")
    func localeChoosesTheLanguage() {
        // A preview in Chinese puts a Chinese locale in the environment of its views, and the
        // app is in English all the while: the words of the view are the locale's.
        #expect(AutoMosaicText.buttonTitle(for: .idle, locale: english) == "Smart Mosaic")
        #expect(AutoMosaicText.buttonTitle(for: .idle, locale: chinese) == "智能马赛克")
        #expect(
            AutoMosaicText.buttonTitle(for: .hasRegions(100), locale: chinese)
                == "清除智能马赛克（100 处）")
        #expect(
            AutoMosaicText.buttonHelp(for: .detecting, locale: chinese)
                == "正在识别。要取消，请点图上的“停止”。")
        #expect(AutoMosaicText.capsule(waiting: .copy, locale: chinese) == "识别完成后自动复制…")
        #expect(
            AutoMosaicText.toast(.applied(1), locale: english)
                == "Covered 1 place automatically. Detection can miss or misjudge, so please check."
        )
        #expect(
            AutoMosaicText.toast(.applied(2), locale: chinese)
                == "已自动打上 2 处马赛克。识别可能有遗漏或误判，请检查。")
        // A language the app has no words in is English.
        #expect(
            AutoMosaicText.buttonTitle(for: .idle, locale: Locale(identifier: "fr_FR"))
                == "Smart Mosaic")
    }

    @Test("the other notes: nothing found, all covered already, failed")
    func otherNotes() throws {
        func text(_ toast: AutoMosaic.Toast, _ language: String, _ locale: Locale) throws -> String
        {
            AutoMosaicText.toast(toast, bundle: try bundle(language), locale: locale)
        }

        #expect(
            try text(.nothingFound, "en", english)
                == "No sensitive info was found. Detection can miss things, so take a look yourself."
        )
        #expect(
            try text(.alreadyCovered, "en", english)
                == "Everything it found already has mosaic on it.")
        #expect(
            try text(.failed, "en", english)
                == "Auto mosaic didn’t finish and the picture is unchanged. Try again, or use the mosaic tool."
        )
        #expect(
            try text(.nothingFound, "zh-Hans", chinese) == "没有识别到敏感信息。识别可能有遗漏，请自己再看一眼。")
        #expect(try text(.alreadyCovered, "zh-Hans", chinese) == "识别到的地方都已经有马赛克了。")
        #expect(
            try text(.failed, "zh-Hans", chinese)
                == "没能完成自动马赛克，图片还是原样的。可以再试一次，或用马赛克工具手动涂。")
    }
}
