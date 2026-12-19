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

    // MARK: The notice of a second copy (F-018)

    @Test("a second copy says in English that another one runs, and what to do")
    func alreadyRunningEnglish() {
        let lines = LaunchNoticeText.alreadyRunning(locale: Locale(identifier: "en"))

        #expect(lines.title == "Another copy of SnapFlare is already running")
        #expect(lines.hint == "Quit it first, then open SnapFlare again.")
    }

    @Test("a second copy says it in Chinese")
    func alreadyRunningChinese() {
        let lines = LaunchNoticeText.alreadyRunning(locale: Locale(identifier: "zh-Hans"))

        #expect(lines.title == "已有正在运行的 SnapFlare")
        #expect(lines.hint == "请先退出它，再重新打开")
    }

    @Test("a language the app has no translation for gets the English of a second copy")
    func alreadyRunningOther() {
        let lines = LaunchNoticeText.alreadyRunning(locale: Locale(identifier: "fr"))

        #expect(lines.title == "Another copy of SnapFlare is already running")
    }

    @Test("each line of a second copy is one line, and is not the line of the app that runs")
    func alreadyRunningLines() {
        for language in ["en", "zh-Hans"] {
            let locale = Locale(identifier: language)
            let lines = LaunchNoticeText.alreadyRunning(locale: locale)
            #expect(!lines.title.contains("\n"), "\(language)")
            #expect(!lines.hint.contains("\n"), "\(language)")
            #expect(lines.title != LaunchNoticeText.running(locale: locale), "\(language)")
        }
    }

    @Test("VoiceOver is told the line, and the hint after it when there is one")
    func spoken() {
        #expect(LaunchNoticeText.spoken("One", hint: "Two") == "One. Two")
        #expect(LaunchNoticeText.spoken("One", hint: nil) == "One")
    }
}
