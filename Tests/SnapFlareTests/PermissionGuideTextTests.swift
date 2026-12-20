import Foundation
import Testing

@testable import SnapFlare

@Suite("PermissionGuideText")
struct PermissionGuideTextTests {
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")
    private static let locales = [english, chinese]

    private static let legacy = PermissionGuideVersion(majorVersion: 14, minorVersion: 6)
    private static let modern = PermissionGuideVersion(majorVersion: 26, minorVersion: 6)
    private static let afterDrag = PermissionGuideVersion(majorVersion: 27, minorVersion: 3)
    private static let versions = [legacy, modern, afterDrag]
    private static let steps: [PermissionGuideModel.Step] = [.turnOn, .drag, .clickPlus]

    private func text(_ key: String, locale: Locale) -> String {
        RecentsText.string(key, locale: locale)
    }

    @Test("every state says something in every language, and no text is left with a placeholder")
    func complete() {
        for version in Self.versions {
            for locale in Self.locales {
                for step in Self.steps {
                    let card = PermissionGuideText.card(for: step, version: version, locale: locale)
                    let all =
                        [card.title, card.body, card.closeLabel]
                        + [card.fallback, card.notListedLink, card.dragLabel].compactMap { $0 }
                    for line in all {
                        #expect(!line.isEmpty, "\(step) \(locale.identifier)")
                        #expect(!line.contains("%@"), "\(step) \(locale.identifier): \(line)")
                    }
                }
            }
        }
    }

    @Test("A says to turn the switch on and where to find it, in the words of the version of macOS")
    func stateA() {
        let english = Self.english
        let chinese = Self.chinese
        let modern = PermissionGuideText.card(for: .turnOn, version: Self.modern, locale: english)
        #expect(modern.title == "Turn on the switch for SnapFlare")
        // From macOS 15 there are two lists, and the card says which one by where it is.
        #expect(modern.body == "Find SnapFlare in the list above.")
        let legacy = PermissionGuideText.card(for: .turnOn, version: Self.legacy, locale: english)
        #expect(legacy.body == "Find SnapFlare in the “Screen Recording” list.")
        let modernZh = PermissionGuideText.card(
            for: .turnOn, version: Self.modern, locale: chinese)
        #expect(modernZh.title == "打开 SnapFlare 的开关")
        #expect(modernZh.body == "在上面的列表里找到 SnapFlare。")
        let legacyZh = PermissionGuideText.card(
            for: .turnOn, version: Self.legacy, locale: chinese)
        #expect(legacyZh.body == "在“屏幕录制”的列表里找到 SnapFlare。")
    }

    @Test("the cards say what to do, and nothing of what not to do or of what macOS asks itself")
    func saysWhatToDo() {
        // Said before, and taken out: the name of the list that is not the one (it differs from
        // one macOS to the next), the line about the permission being needed, the line about the
        // password of macOS, and the line that asked the user to look after the drop.
        let leftOut = [
            "not in", "Audio Recording Only", "仅系统", "不是", "needs this permission",
            "需要这个权限", "password", "密码", "Touch ID", "After you drop", "松手",
        ]
        for version in Self.versions {
            for locale in Self.locales {
                for step in Self.steps {
                    let card = PermissionGuideText.card(for: step, version: version, locale: locale)
                    let said = [card.title, card.body, card.fallback].compactMap { $0 }
                    for line in said {
                        for words in leftOut {
                            #expect(
                                !line.contains(words),
                                "\(step) \(locale.identifier): “\(line)” has “\(words)”")
                        }
                    }
                }
            }
        }
    }

    @Test("A has the link that says the app is not listed, and no other state has it")
    func links() {
        for version in Self.versions {
            let a = PermissionGuideText.card(for: .turnOn, version: version, locale: Self.english)
            #expect(a.notListedLink == "SnapFlare isn’t in the list?")
            for step in [PermissionGuideModel.Step.drag, .clickPlus] {
                let card = PermissionGuideText.card(
                    for: step, version: version, locale: Self.english)
                #expect(card.notListedLink == nil, "\(step)")
            }
        }
    }

    @Test("the line for a deep link that did not arrive is in A on macOS 27.3 and later only")
    func fallbackLine() {
        for locale in Self.locales {
            let name = text("permission.pane.screen.modern", locale: locale)
            let after = PermissionGuideText.card(
                for: .turnOn, version: Self.afterDrag, locale: locale)
            #expect(after.fallback?.contains(name) == true)
            for version in [Self.legacy, Self.modern] {
                #expect(
                    PermissionGuideText.card(for: .turnOn, version: version, locale: locale)
                        .fallback == nil)
            }
            for step in [PermissionGuideModel.Step.drag, .clickPlus] {
                #expect(
                    PermissionGuideText.card(for: step, version: Self.afterDrag, locale: locale)
                        .fallback == nil)
            }
        }
    }

    @Test("the permission has the name of the version of macOS")
    func paneName() {
        #expect(
            PermissionGuideText.paneName(version: Self.legacy, locale: Self.english)
                == "Screen Recording")
        #expect(
            PermissionGuideText.paneName(version: Self.modern, locale: Self.english)
                == "Screen & System Audio Recording")
        #expect(
            PermissionGuideText.paneName(version: Self.modern, locale: Self.chinese)
                == "屏幕与系统音频录制")
        #expect(
            PermissionGuideText.paneName(version: Self.legacy, locale: Self.chinese)
                == "屏幕录制")
    }

    @Test("B has the label of the icon that is dragged, and A and C do not")
    func dragLabel() {
        let b = PermissionGuideText.card(for: .drag, version: Self.modern, locale: Self.english)
        #expect(b.dragLabel == "SnapFlare icon. Drag it into the list.")
        for step in [PermissionGuideModel.Step.turnOn, .clickPlus] {
            #expect(
                PermissionGuideText.card(for: step, version: Self.modern, locale: Self.english)
                    .dragLabel == nil, "\(step)")
        }
    }

    @Test("B and C say what they say")
    func statesBAndC() {
        let b = PermissionGuideText.card(for: .drag, version: Self.modern, locale: Self.english)
        #expect(b.title == "Drag SnapFlare into the list above")
        #expect(b.body == "Or click + below the list and choose SnapFlare.")
        let c = PermissionGuideText.card(
            for: .clickPlus, version: Self.afterDrag, locale: Self.english)
        #expect(c.title == "Click + below the list")
        #expect(c.body == "Choose SnapFlare in Applications.")
        let bZh = PermissionGuideText.card(for: .drag, version: Self.modern, locale: Self.chinese)
        #expect(bZh.title == "把 SnapFlare 拖进上面的列表")
        #expect(bZh.body == "也可以点列表下面的 +，选择 SnapFlare。")
        let cZh = PermissionGuideText.card(
            for: .clickPlus, version: Self.afterDrag, locale: Self.chinese)
        #expect(cZh.title == "点列表下面的 +")
        #expect(cZh.body == "在“应用程序”里选择 SnapFlare。")
    }

    @Test("the line for a deep link that did not arrive says where to open the list")
    func fallbackWords() {
        let after = PermissionGuideText.card(
            for: .turnOn, version: Self.afterDrag, locale: Self.english)
        #expect(
            after.fallback
                == "Don’t see this list? Open “Screen & System Audio Recording” under Privacy & Security."
        )
        let afterZh = PermissionGuideText.card(
            for: .turnOn, version: Self.afterDrag, locale: Self.chinese)
        #expect(afterZh.fallback == "没有看到这个列表？在“隐私与安全性”里打开“屏幕与系统音频录制”。")
    }

    @Test("the card has a label for the button that closes it")
    func closeLabel() {
        for locale in Self.locales {
            #expect(
                PermissionGuideText.card(for: .turnOn, version: Self.modern, locale: locale)
                    .closeLabel == text("permission.guide.close", locale: locale))
        }
    }
}
