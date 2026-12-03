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
            SettingsText.message(for: .needsModifier, shortcut: name, locale: english)
                == "A shortcut needs ⌘, ⌃ or ⌥.")
        #expect(
            SettingsText.message(for: .needsModifier, shortcut: name, locale: chinese)
                == "快捷键需要包含 ⌘、⌃ 或 ⌥。")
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
        let english = ScreenshotCaptureKind.allCases.map {
            SettingsText.actionName(for: $0, locale: english)
        }
        let chinese = ScreenshotCaptureKind.allCases.map {
            SettingsText.actionName(for: $0, locale: chinese)
        }

        #expect(
            english == [
                "Capture", "Window capture", "Full-screen capture", "Scrolling capture",
            ])
        #expect(chinese == ["截图", "窗口截图", "全屏截图", "滚动截图"])
    }

    @Test("each recorder is named for VoiceOver after its action, in both languages")
    func recorderLabels() {
        let english = ScreenshotCaptureKind.allCases.map {
            SettingsText.recorderLabel(for: $0, locale: english)
        }
        let chinese = ScreenshotCaptureKind.allCases.map {
            SettingsText.recorderLabel(for: $0, locale: chinese)
        }

        #expect(
            english == [
                "Capture shortcut", "Window capture shortcut",
                "Full-screen capture shortcut", "Scrolling capture shortcut",
            ])
        #expect(chinese == ["截图快捷键", "窗口截图快捷键", "全屏截图快捷键", "滚动截图快捷键"])
    }

    @Test("the row of the Capture shortcut says that Space switches to a scrolling capture")
    func captureDetail() {
        #expect(
            SettingsText.detail(for: .region, locale: english)
                == "After you press it, drag to choose an area. Press Space to switch to a scrolling capture, and again to switch back."
        )
        #expect(
            SettingsText.detail(for: .region, locale: chinese)
                == "按下后拖动框选区域；按空格切换到滚动截图，再按一次切回区域。")
    }

    @Test("the other rows have nothing to add under them")
    func noDetailForTheOthers() {
        for kind in ScreenshotCaptureKind.allCases where kind != .region {
            #expect(SettingsText.detail(for: kind, locale: english) == nil)
            #expect(SettingsText.detail(for: kind, locale: chinese) == nil)
        }
    }

    @Test("the direct shortcuts are introduced as optional, and say what they spare the user")
    func directShortcuts() {
        #expect(SettingsText.directTitle(locale: english) == "Direct shortcuts (optional)")
        #expect(SettingsText.directTitle(locale: chinese) == "直达快捷键（可选）")
        #expect(
            SettingsText.directDetail(locale: english)
                == "Starts a scrolling capture right away, without the Capture shortcut and Space. Leave it empty if you don’t need it."
        )
        #expect(
            SettingsText.directDetail(locale: chinese)
                == "按下后直接开始滚动截图，不必先按“截图”的快捷键再按空格；用不到可以留空。")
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
}
