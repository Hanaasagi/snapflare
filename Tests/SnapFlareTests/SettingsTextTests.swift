import Foundation
import Testing

@testable import SnapFlare

@Suite("SettingsText")
struct SettingsTextTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")
    private let other = HotKeyBinding(keyCode: 0x05, modifiers: [.command, .shift])

    @Test("the version is written with the build number, and says so when it is unknown")
    func version() {
        let known = AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "7",
        ])
        let unknown = AboutInfo(infoDictionary: nil)

        #expect(SettingsText.version(known, locale: english) == "Version 0.1.0 (7)")
        #expect(SettingsText.version(known, locale: chinese) == "版本 0.1.0（7）")
        #expect(SettingsText.version(unknown, locale: english) == "Version unknown")
        #expect(SettingsText.version(unknown, locale: chinese) == "版本未知")
    }

    @Test("the source commit is shown small under the version, the same in both languages")
    func commit() {
        #expect(SettingsText.commit("8e56dd5", locale: english) == "· 8e56dd5")
        #expect(SettingsText.commit("8e56dd5", locale: chinese) == "· 8e56dd5")
        #expect(SettingsText.commit("8e56dd5-dirty", locale: english) == "· 8e56dd5-dirty")
    }

    @Test("the missing folder warning names where the screenshots go")
    func locationMissing() {
        #expect(
            SettingsText.locationMissing(using: "~/Desktop", locale: english)
                == "The chosen folder doesn’t exist, so screenshots are saved to ~/Desktop for now."
        )
        #expect(
            SettingsText.locationMissing(using: "~/Desktop", locale: chinese)
                == "所选文件夹不存在，截图暂时保存到 ~/Desktop。")
    }

    @Test("the notices under the recorder name the combination they are about")
    func notices() {
        let name: (HotKeyBinding) -> String = { $0.displayString }

        #expect(
            SettingsText.message(for: .notAShortcut, shortcut: name, locale: english)
                == "A shortcut needs ⌘, ⌃ or ⌥, or F1 to F20.")
        #expect(
            SettingsText.message(for: .notAShortcut, shortcut: name, locale: chinese)
                == "快捷键需要包含 ⌘、⌃ 或 ⌥，或者是 F1 至 F20。")
        #expect(
            SettingsText.message(for: .system(other), shortcut: name, locale: english)
                == "⇧⌘G is a macOS shortcut. Pick another one, or change it in System Settings › Keyboard › Keyboard Shortcuts."
        )
        #expect(
            SettingsText.message(for: .system(other), shortcut: name, locale: chinese)
                == "⇧⌘G 是 macOS 的系统快捷键。请换一个，或在“系统设置 › 键盘 › 键盘快捷键”里修改。")
        #expect(
            SettingsText.message(for: .refused(other), shortcut: name, locale: english)
                == "macOS refused ⇧⌘G, so the shortcut stays as it was.")
        #expect(
            SettingsText.message(for: .refused(other), shortcut: name, locale: chinese)
                == "macOS 拒绝了 ⇧⌘G，原来的快捷键保持不变。")
    }

    @Test("the notice about a taken combination names it, and the action that gave it up")
    func takenNotice() {
        let name: (HotKeyBinding) -> String = { $0.displayString }

        #expect(
            SettingsText.message(
                for: .taken(.region, from: .region), shortcut: name, locale: english)
                == "⌃⌥A was used by “Capture”. “Capture” now has no shortcut.")
        #expect(
            SettingsText.message(
                for: .taken(.region, from: .region), shortcut: name, locale: chinese)
                == "⌃⌥A 原来是“截图”的快捷键，现在“截图”没有快捷键了。")
        #expect(
            SettingsText.message(
                for: .taken(.fullScreen, from: .fullScreen), shortcut: name, locale: english)
                == "⌃⌥D was used by “Full-screen capture”. “Full-screen capture” now has no shortcut."
        )
    }

    @Test("each action is called by its own name, in both languages")
    func actionNames() {
        let english = HotKeyAction.allCases.map {
            SettingsText.actionName(for: $0, locale: english)
        }
        let chinese = HotKeyAction.allCases.map {
            SettingsText.actionName(for: $0, locale: chinese)
        }

        #expect(
            english == [
                "Capture", "Window capture", "Full-screen capture", "Scrolling capture",
                "Recent screenshots",
            ])
        #expect(chinese == ["截图", "窗口截图", "全屏截图", "滚动截图", "最近截图"])
    }

    @Test("each recorder is named for VoiceOver after its action, in both languages")
    func recorderLabels() {
        let english = HotKeyAction.allCases.map {
            SettingsText.recorderLabel(for: $0, locale: english)
        }
        let chinese = HotKeyAction.allCases.map {
            SettingsText.recorderLabel(for: $0, locale: chinese)
        }

        #expect(
            english == [
                "Capture shortcut", "Window capture shortcut",
                "Full-screen capture shortcut", "Scrolling capture shortcut",
                "Recent screenshots shortcut",
            ])
        #expect(
            chinese == [
                "截图快捷键", "窗口截图快捷键", "全屏截图快捷键", "滚动截图快捷键", "最近截图快捷键",
            ])
    }

    @Test("the row of the Capture shortcut says that Space switches to a scrolling capture")
    func captureDetail() {
        #expect(
            SettingsText.detail(for: .region, locale: english)
                == "Drag to select an area. Press Space to switch between region and scrolling capture."
        )
        #expect(
            SettingsText.detail(for: .region, locale: chinese)
                == "拖动选择区域。按空格键可在选区截图和滚动截图之间切换。")
    }

    @Test("the other rows have nothing to add under them")
    func noDetailForTheOthers() {
        for kind in HotKeyAction.allCases where kind != .region {
            #expect(SettingsText.detail(for: kind, locale: english) == nil)
            #expect(SettingsText.detail(for: kind, locale: chinese) == nil)
        }
    }

    @Test("the warning for a shortcut that is not in effect names it")
    func notInEffect() {
        #expect(
            SettingsText.notInEffect(shortcut: "⌃⌥D", locale: english)
                == "⌃⌥D isn’t working right now: macOS refused to register it.")
        #expect(
            SettingsText.notInEffect(shortcut: "⌃⌥D", locale: chinese)
                == "⌃⌥D 目前没有生效：macOS 拒绝了注册。")
    }

    // MARK: - How long the recent screenshots are kept

    private func bundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    @Test("the section of the setting is written out in both languages")
    func retentionTexts() {
        let rows: [(key: String, english: String, chinese: String)] = [
            ("settings.general.recents.title", "Recent screenshots", "最近截图"),
            ("settings.general.recents.keep.label", "Keep for", "保留时长"),
            (
                "settings.general.recents.menu.a11y", "How long to keep recent screenshots",
                "最近截图的保留时长"
            ),
            (
                "settings.general.recents.help",
                "Copies use up to 1 GB and are deleted when they expire. Clearing recent screenshots also moves their saved files to the Trash.",
                "副本最多占用 1 GB，到期后自动删除。手动清空还会将对应的截图文件移到废纸篓。"
            ),
        ]

        for row in rows {
            #expect(RecentsText.string(row.key, locale: english) == row.english)
            #expect(RecentsText.string(row.key, locale: chinese) == row.chinese)
        }
    }

    @Test("the unit after the number says day for one and days for any other number")
    func retentionUnit() {
        #expect(SettingsText.retentionUnit(days: 1, locale: english) == "day")
        #expect(SettingsText.retentionUnit(days: 7, locale: english) == "days")
        #expect(SettingsText.retentionUnit(days: 365, locale: english) == "days")
        #expect(SettingsText.retentionUnit(days: 1, locale: chinese) == "天")
        #expect(SettingsText.retentionUnit(days: 7, locale: chinese) == "天")
    }

    @Test("an item of the pop-up is the number and its unit, in either language")
    func retentionChoice() {
        #expect(SettingsText.retentionChoice(days: 1, locale: english) == "1 day")
        #expect(SettingsText.retentionChoice(days: 7, locale: english) == "7 days")
        #expect(SettingsText.retentionChoice(days: 90, locale: english) == "90 days")
        #expect(SettingsText.retentionChoice(days: 1, locale: chinese) == "1 天")
        #expect(SettingsText.retentionChoice(days: 30, locale: chinese) == "30 天")
    }

    @Test("the question about fewer days says how many, and English tells one day from more")
    func shortenTitle() throws {
        func title(_ days: Int, _ language: String, _ locale: Locale) throws -> String {
            SettingsText.shortenTitle(days: days, bundle: try bundle(language), locale: locale)
        }

        #expect(try title(3, "en", english) == "Keep recent screenshots for 3 days?")
        #expect(try title(1, "en", english) == "Keep recent screenshots for 1 day?")
        #expect(try title(3, "zh-Hans", chinese) == "最近截图只保留 3 天吗？")
        #expect(try title(1, "zh-Hans", chinese) == "最近截图只保留 1 天吗？")
    }

    @Test("the explanation says how many screenshots go now and that the saved files stay")
    func shortenMessage() throws {
        func message(_ count: Int, _ language: String, _ locale: Locale) throws -> String {
            SettingsText.shortenMessage(
                count: count, bundle: try bundle(language), locale: locale)
        }

        #expect(
            try message(12, "en", english)
                == "12 recent screenshots are older than that and will be deleted now. This can’t be undone. Screenshots you saved to a folder are not affected."
        )
        #expect(
            try message(1, "en", english)
                == "1 recent screenshot is older than that and will be deleted now. This can’t be undone. Screenshots you saved to a folder are not affected."
        )
        #expect(
            try message(12, "zh-Hans", chinese)
                == "有 12 张最近截图超过了这个时间，现在就会被删除，无法撤销。已保存到文件夹的截图不受影响。")
    }

    @Test(
        "the question before everything is cleared says how many go, and that the files are trashed"
    )
    func clearMessage() throws {
        func message(_ count: Int, _ language: String, _ locale: Locale) throws -> String {
            SettingsText.clearMessage(count: count, bundle: try bundle(language), locale: locale)
        }

        #expect(
            try message(12, "en", english)
                == "12 recent screenshots will be deleted. The screenshot files saved for them are moved to the Trash, so you can put them back. SnapFlare’s own copies can’t be recovered."
        )
        #expect(
            try message(1, "en", english)
                == "1 recent screenshot will be deleted. The screenshot files saved for them are moved to the Trash, so you can put them back. SnapFlare’s own copies can’t be recovered."
        )
        #expect(
            try message(0, "en", english)
                == "0 recent screenshots will be deleted. The screenshot files saved for them are moved to the Trash, so you can put them back. SnapFlare’s own copies can’t be recovered."
        )
        #expect(
            try message(12, "zh-Hans", chinese)
                == "将删除 12 张最近截图。为它们保存的截图文件会移到废纸篓，可以从废纸篓放回去；SnapFlare 自己保留的副本无法恢复。")
        #expect(
            try message(1, "zh-Hans", chinese)
                == "将删除 1 张最近截图。为它们保存的截图文件会移到废纸篓，可以从废纸篓放回去；SnapFlare 自己保留的副本无法恢复。")
    }

    @Test(
        "the words of the quit area, of the button that clears, and of its question are in both languages"
    )
    func quitAndClearTexts() {
        let rows: [(key: String, english: String, chinese: String)] = [
            ("settings.general.quit.button", "Quit SnapFlare", "退出 SnapFlare"),
            (
                "settings.general.quit.note",
                "After you quit, the screenshot shortcuts stop working.",
                "退出后，截图快捷键将停止工作。"
            ),
            ("settings.general.recents.clear", "Clear…", "清空…"),
            (
                "alert.clearRecents.title", "Clear all recent screenshots?",
                "清空全部最近截图？"
            ),
            ("alert.clearRecents.clear", "Clear", "清空"),
        ]

        for row in rows {
            #expect(RecentsText.string(row.key, locale: english) == row.english, "\(row.key)")
            #expect(RecentsText.string(row.key, locale: chinese) == row.chinese, "\(row.key)")
        }
    }
}
