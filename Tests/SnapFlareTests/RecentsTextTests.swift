import Foundation
import Testing

@testable import SnapFlare

@Suite("RecentsText")
struct RecentsTextTests {
    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh_Hans_CN")

    @Test("the hint under the list says how many screenshots are kept")
    func hint() {
        #expect(
            RecentsText.hint(limit: 5, locale: english)
                == "Drag to another app · Click to edit · Keeps the last 5")
        #expect(
            RecentsText.hint(limit: 5, locale: chinese)
                == "拖动到其他 App · 单击编辑 · 仅保留最近 5 张")
    }

    @Test("the empty state names the shortcut it was given")
    func emptyMessage() {
        #expect(
            RecentsText.emptyMessage(shortcut: "⌃⌥D", locale: english)
                == "Press ⌃⌥D to capture the whole screen. Finished screenshots stay here.")
        #expect(
            RecentsText.emptyMessage(shortcut: "⌃⌥D", locale: chinese)
                == "按 ⌃⌥D 截取整个屏幕，完成的截图会保留在这里")
        #expect(
            RecentsText.emptyMessage(shortcut: "⌘⇧4", locale: english).contains("⌘⇧4"))
    }

    @Test("with no shortcut set, the empty state sends the user to Settings")
    func emptyMessageWithoutAShortcut() {
        #expect(
            RecentsText.emptyMessage(shortcut: nil, locale: english)
                == "Set a shortcut for full-screen capture in Settings, and your screenshots will stay here."
        )
        #expect(
            RecentsText.emptyMessage(shortcut: nil, locale: chinese)
                == "在设置里为全屏截图设置一个快捷键，完成的截图会保留在这里。")
    }

    @Test("the size is the pixel width and height, written the same in every language")
    func size() {
        #expect(RecentsText.size(width: 3024, height: 1964, locale: english) == "3024 × 1964")
        #expect(RecentsText.size(width: 3024, height: 1964, locale: chinese) == "3024 × 1964")
        // No thousands separator, so the text stays short in a narrow cell.
        #expect(RecentsText.size(width: 12345, height: 1, locale: english) == "12345 × 1")
    }

    @Test("a screenshot is read out with its time and its size")
    func accessibilityLabel() {
        #expect(
            RecentsText.accessibilityLabel(
                time: "Just now", width: 3024, height: 1964, locale: english)
                == "Just now, 3024 by 1964 pixels")
        #expect(
            RecentsText.accessibilityLabel(
                time: "刚刚", width: 3024, height: 1964, locale: chinese)
                == "刚刚，3024 × 1964 像素")
    }

    @Test("a language the app has no translation for is shown in English")
    func unknownLanguageFallsBackToEnglish() {
        let french = Locale(identifier: "fr_FR")
        #expect(
            RecentsText.hint(limit: 5, locale: french)
                == "Drag to another app · Click to edit · Keeps the last 5")
        #expect(RecentsText.justNow(locale: french) == "Just now")
    }

    @Test("a string without parts is looked up in the language that was asked for")
    func plainStrings() {
        #expect(RecentsText.justNow(locale: english) == "Just now")
        #expect(RecentsText.justNow(locale: chinese) == "刚刚")
        #expect(RecentsText.string("recents.title", locale: english) == "Recent Screenshots")
        #expect(RecentsText.string("recents.title", locale: chinese) == "最近截图")
    }

    /// A readable item and a damaged one, both taken `age` seconds before `now`.
    private let now = RecentFixtures.moment + 120
    private func item(damaged: Bool = false) -> RecentItem {
        RecentItem(
            id: RecentFixtures.id(), capturedAt: RecentFixtures.moment,
            details: damaged
                ? nil
                : RecentItem.Details(
                    pixelWidth: 3024, pixelHeight: 1964, scale: 2,
                    thumbnail: TestImages.redBlue(width: 8, height: 4)))
    }

    @Test("a readable item shows its size, a damaged one has none")
    func sizeOfItem() {
        #expect(RecentsText.size(of: item(), locale: english) == "3024 × 1964")
        #expect(RecentsText.size(of: item(damaged: true), locale: english) == nil)
    }

    @Test("VoiceOver reads a readable item with its time and size, a damaged one as unreadable")
    func accessibilityLabelOfItem() {
        #expect(
            RecentsText.accessibilityLabel(of: item(), now: now, locale: english)
                == "2 minutes ago, 3024 by 1964 pixels")
        #expect(
            RecentsText.accessibilityLabel(of: item(), now: now, locale: chinese)
                == "2分钟前，3024 × 1964 像素")
        #expect(
            RecentsText.accessibilityLabel(of: item(damaged: true), now: now, locale: english)
                == "Can’t be read")
        #expect(
            RecentsText.accessibilityLabel(of: item(damaged: true), now: now, locale: chinese)
                == "无法读取")
    }

    @Test("the tooltip carries the whole text of a tile, the damaged one says what is wrong")
    func tooltipOfItem() {
        #expect(
            RecentsText.tooltip(of: item(), now: now, locale: english)
                == "2 minutes ago · 3024 × 1964")
        #expect(
            RecentsText.tooltip(of: item(damaged: true), now: now, locale: english)
                == "This screenshot’s record is damaged.")
        #expect(
            RecentsText.tooltip(of: item(damaged: true), now: now, locale: chinese)
                == "这张截图的记录已损坏。")
    }
}
