import Foundation
import Testing

@testable import SnapFlare

/// The texts of the drawer, in both languages (F-013 "文案"). A key that is missing from the
/// catalog would show as the key itself, which none of these is.
@Suite("DrawerText")
struct DrawerTextTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")
    /// A moment after the record of the fixtures was taken.
    private let now = RecentFixtures.moment + 20

    @Test("the drawer is called Recent Screenshots for VoiceOver")
    func label() {
        #expect(DrawerText.accessibilityLabel(locale: english) == "Recent Screenshots")
        #expect(DrawerText.accessibilityLabel(locale: chinese) == "最近截图")
    }

    @Test("the buttons say what they do and which key does it too")
    func helps() {
        #expect(DrawerText.copyHelp(locale: english) == "Copy (↩)")
        #expect(DrawerText.copyHelp(locale: chinese) == "复制（↩）")
        #expect(DrawerText.pinHelp(locale: english) == "Pin to Screen (P)")
        #expect(DrawerText.pinHelp(locale: chinese) == "钉在屏幕上（P）")
        #expect(
            DrawerText.deleteHelp(locale: english)
                == "Delete (⌫) and move its saved file to the Trash")
        #expect(DrawerText.deleteHelp(locale: chinese) == "删除（⌫），并把保存的截图文件移到废纸篓")
    }

    @Test("the empty card names the key that starts a capture")
    func emptyMessage() {
        #expect(
            DrawerText.emptyMessage(shortcut: "⌃⌥A", locale: english)
                == "Press ⌃⌥A to start a capture. Finished screenshots stay here.")
        #expect(
            DrawerText.emptyMessage(shortcut: "⌃⌥A", locale: chinese)
                == "按 ⌃⌥A 开始截图，完成的截图会保留在这里")
    }

    @Test("without a shortcut the empty card sends the user to Settings")
    func emptyMessageWithoutAShortcut() {
        #expect(
            DrawerText.emptyMessage(shortcut: nil, locale: english)
                == "Set a capture shortcut in Settings, and your screenshots will stay here.")
        #expect(
            DrawerText.emptyMessage(shortcut: nil, locale: chinese)
                == "在设置里为截图设置一个快捷键，完成的截图会保留在这里。")
    }

    @Test("the label under a tile is the popover's time text")
    func caption() {
        let record = DrawerFixtures.record(secondsAfter: 0)
        #expect(DrawerText.caption(of: record, now: now, locale: english) == "Just now")
        #expect(DrawerText.caption(of: record, now: now, locale: chinese) == "刚刚")
        let later = RecentFixtures.moment + 5 * 60 + 10
        #expect(
            DrawerText.caption(of: record, now: later, locale: english)
                == RecentTimeText.text(for: record.capturedAt, now: later, locale: english))
        #expect(DrawerText.caption(of: record, now: later, locale: english) == "5 minutes ago")
    }

    @Test("VoiceOver reads a tile's time and size, or that it cannot be read")
    func tileLabel() {
        let record = DrawerFixtures.record(secondsAfter: 0)
        #expect(
            DrawerText.tileLabel(of: record, now: now, locale: english)
                == "Just now, 3024 by 1964 pixels")
        #expect(
            DrawerText.tileLabel(of: record, now: now, locale: chinese) == "刚刚，3024 × 1964 像素")
        let damaged = DrawerFixtures.record(secondsAfter: 0, damaged: true)
        #expect(DrawerText.tileLabel(of: damaged, now: now, locale: english) == "Can’t be read")
        #expect(DrawerText.tileLabel(of: damaged, now: now, locale: chinese) == "无法读取")
    }

    @Test("the whole text of a tile is its time and its size")
    func tooltip() {
        let record = DrawerFixtures.record(secondsAfter: 0)
        #expect(
            DrawerText.tooltip(of: record, now: now, locale: english) == "Just now · 3024 × 1964")
        #expect(
            DrawerText.tooltip(of: record, now: now, locale: chinese) == "刚刚 · 3024 × 1964")
        let damaged = DrawerFixtures.record(secondsAfter: 0, damaged: true)
        #expect(
            DrawerText.tooltip(of: damaged, now: now, locale: english)
                == "This screenshot’s record is damaged.")
        #expect(
            DrawerText.tooltip(of: damaged, now: now, locale: chinese) == "这张截图的记录已损坏。")
    }

    @Test("the actions of a tile are called as in the popover")
    func actionNames() {
        #expect(DrawerText.actionName(.body, locale: english) == "Edit")
        #expect(DrawerText.actionName(.copy, locale: english) == "Copy")
        #expect(DrawerText.actionName(.pin, locale: english) == "Pin to Screen")
        #expect(DrawerText.actionName(.delete, locale: english) == "Delete")
        #expect(DrawerText.actionName(.body, locale: chinese) == "编辑")
        #expect(DrawerText.actionName(.copy, locale: chinese) == "复制")
        #expect(DrawerText.actionName(.pin, locale: chinese) == "钉在屏幕上")
        #expect(DrawerText.actionName(.delete, locale: chinese) == "删除")
    }

    @Test("the settings page names the shortcut of the drawer in both languages")
    func settingsRow() {
        #expect(
            RecentsText.string("settings.shortcuts.recents.label", locale: english)
                == "Recent screenshots")
        #expect(RecentsText.string("settings.shortcuts.recents.label", locale: chinese) == "最近截图")
        #expect(
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.recents", locale: english)
                == "Recent screenshots shortcut")
        #expect(
            RecentsText.string(
                "settings.shortcuts.recorder.accessibilityLabel.recents", locale: chinese)
                == "最近截图快捷键")
    }
}
