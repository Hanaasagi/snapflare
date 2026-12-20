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
        #expect(lines.hint == "请退出后再重新打开")
    }

    @Test("when it knows which process runs, a second copy says its number, in English")
    func namesTheRunningCopyEnglish() {
        let lines = LaunchNoticeText.alreadyRunning(
            locale: Locale(identifier: "en"), holder: 4321)

        #expect(lines.title == "Another copy of SnapFlare is already running")
        #expect(lines.hint == "Quit it first, then open SnapFlare again (pid: 4321).")
    }

    @Test("when it knows which process runs, a second copy says its number, in Chinese")
    func namesTheRunningCopyChinese() {
        let lines = LaunchNoticeText.alreadyRunning(
            locale: Locale(identifier: "zh-Hans"), holder: 4321)

        #expect(lines.title == "已有正在运行的 SnapFlare")
        #expect(lines.hint == "请退出后再重新打开 (pid: 4321)")
    }

    @Test("the number is written as it is, with no separator in it, in every language")
    func numberIsPlain() {
        for language in ["en", "zh-Hans", "fr"] {
            let lines = LaunchNoticeText.alreadyRunning(
                locale: Locale(identifier: language), holder: 1_234_567)
            #expect(lines.hint.contains("(pid: 1234567)"), "\(language): \(lines.hint)")
        }
    }

    @Test("without a number there is no pid in the hint, and a number of none is not written")
    func noNumberNoPid() {
        for language in ["en", "zh-Hans"] {
            let locale = Locale(identifier: language)
            #expect(!LaunchNoticeText.alreadyRunning(locale: locale).hint.contains("pid"))
            #expect(
                LaunchNoticeText.alreadyRunning(locale: locale, holder: nil)
                    == LaunchNoticeText.alreadyRunning(locale: locale))
        }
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
            for holder in [nil, Int32(4321)] {
                let lines = LaunchNoticeText.alreadyRunning(locale: locale, holder: holder)
                #expect(!lines.title.contains("\n"), "\(language)")
                #expect(!lines.hint.contains("\n"), "\(language)")
                #expect(lines.title != LaunchNoticeText.running(locale: locale), "\(language)")
            }
        }
    }

    @Test("VoiceOver is told the line, and the hint after it when there is one")
    func spoken() {
        #expect(LaunchNoticeText.spoken("One", hint: "Two") == "One. Two")
        #expect(LaunchNoticeText.spoken("One", hint: nil) == "One")
    }
}
