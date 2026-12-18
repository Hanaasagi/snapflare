import Foundation
import Testing

@testable import SnapFlare

/// The line of the notice (F-015): one line, in the language of the user.
@Suite("LaunchNoticeText")
struct LaunchNoticeTextTests {
    @Test("English says it is running")
    func english() {
        #expect(
            LaunchNoticeText.running(locale: Locale(identifier: "en")) == "SnapFlare is running")
    }

    @Test("Chinese says the same")
    func chinese() {
        #expect(
            LaunchNoticeText.running(locale: Locale(identifier: "zh-Hans")) == "SnapFlare 已在运行")
    }

    @Test("a language the app has no translation for gets English")
    func other() {
        #expect(
            LaunchNoticeText.running(locale: Locale(identifier: "fr")) == "SnapFlare is running")
    }

    @Test("the line is one line: it has no line break")
    func oneLine() {
        for language in ["en", "zh-Hans"] {
            let line = LaunchNoticeText.running(locale: Locale(identifier: language))
            #expect(!line.contains("\n"), "\(language)")
        }
    }
}
