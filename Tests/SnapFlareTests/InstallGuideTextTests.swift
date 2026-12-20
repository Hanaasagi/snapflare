import Foundation
import Testing

@testable import SnapFlare

/// The texts that M11.2 adds to the String Catalog: what a second copy of the app says before it
/// quits (F-018), what the move to Applications says (F-016), and what the permission guide says
/// (F-017). `LocalizationTests` already says that every entry is translated and that the
/// placeholders of both languages agree; this says that these keys are there at all, each with a
/// text of its own in each language, and takes the arguments the code gives it.
@Suite("InstallGuideText")
struct InstallGuideTextTests {
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")

    /// Every key, with the number of `%@` its text takes.
    private static let keys: [(key: String, arguments: Int)] = [
        ("instance.notice.title", 0),
        ("instance.notice.hint", 0),
        ("instance.notice.hint.pid", 0),
        ("install.move.title", 0),
        ("install.move.message.volume", 0),
        ("install.move.message.translocated", 0),
        ("install.move.button.move", 0),
        ("install.move.button.keep", 0),
        ("install.move.fail.title", 0),
        ("install.move.fail.notWritable", 0),
        ("install.move.fail.newer", 1),
        ("install.move.fail.copy", 1),
        ("install.move.fail.verify", 0),
        ("install.move.fail.open.title", 0),
        ("install.move.fail.open", 1),
        ("permission.pane.screen.legacy", 0),
        ("permission.pane.screen.modern", 0),
        ("permission.guide.a.title", 0),
        ("permission.guide.a.body.legacy", 1),
        ("permission.guide.a.body.modern", 0),
        ("permission.guide.a.fallback", 1),
        ("permission.guide.link.notListed", 0),
        ("permission.guide.b.title", 0),
        ("permission.guide.b.body", 0),
        ("permission.guide.b.drag.label", 0),
        ("permission.guide.c.title", 0),
        ("permission.guide.c.body", 0),
        ("permission.guide.close", 0),
    ]

    @Test("every new key has a text of its own in English and in Chinese")
    func everyKeyIsThere() {
        for (key, _) in Self.keys {
            // A key that is missing from the catalog comes back as itself.
            let english = RecentsText.string(key, locale: Self.english)
            let chinese = RecentsText.string(key, locale: Self.chinese)
            #expect(english != key, "\(key) has no English text")
            #expect(chinese != key, "\(key) has no Chinese text")
            #expect(english != chinese, "\(key) says the same in both languages")
        }
    }

    @Test("a text takes as many arguments as the code gives it")
    func argumentsMatch() {
        for (key, arguments) in Self.keys {
            for locale in [Self.english, Self.chinese] {
                let text = RecentsText.string(key, locale: locale)
                let found = text.components(separatedBy: "%@").count - 1
                #expect(
                    found == arguments, "\(key) has \(found) of %@, the code gives \(arguments)")
            }
        }
    }

    @Test("the hint with a process number takes the number once, as a number")
    func processNumber() {
        for locale in [Self.english, Self.chinese] {
            let text = RecentsText.string("instance.notice.hint.pid", locale: locale)
            let found = text.components(separatedBy: "%lld").count - 1
            #expect(found == 1, "\(locale.identifier): \(text)")
        }
    }

    @Test("a language the app has no translation for gets English")
    func otherLanguagesGetEnglish() {
        #expect(
            RecentsText.string("permission.guide.close", locale: Locale(identifier: "fr"))
                == "Close")
    }
}
