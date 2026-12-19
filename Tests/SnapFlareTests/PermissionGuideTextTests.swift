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
    private static let steps: [PermissionGuideModel.Step] = [.turnOn, .drag, .clickPlus, .allowed]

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
                        + [
                            card.note, card.fallback, card.notListedLink, card.alreadyOnLink,
                            card.dragLabel, card.reopenButton,
                        ].compactMap { $0 }
                    for line in all {
                        #expect(!line.isEmpty, "\(step) \(locale.identifier)")
                        #expect(!line.contains("%@"), "\(step) \(locale.identifier): \(line)")
                    }
                }
            }
        }
    }

    @Test("A says to turn the switch on, in the words of the version of macOS")
    func stateA() {
        for locale in Self.locales {
            let audioOnly = text("permission.pane.audioOnly", locale: locale)
            let legacyName = text("permission.pane.screen.legacy", locale: locale)
            let modern = PermissionGuideText.card(
                for: .turnOn, version: Self.modern, locale: locale)
            #expect(modern.title == text("permission.guide.a.title", locale: locale))
            // From macOS 15 the guide points away from the second list, by its name.
            #expect(modern.body.contains(audioOnly))
            let legacy = PermissionGuideText.card(
                for: .turnOn, version: Self.legacy, locale: locale)
            #expect(legacy.body.contains(legacyName))
            #expect(!legacy.body.contains(audioOnly))
            #expect(legacy.note == text("permission.guide.a.note", locale: locale))
        }
    }

    @Test("A has both links, and no other state has the one that says the app is not listed")
    func links() {
        for version in Self.versions {
            let a = PermissionGuideText.card(for: .turnOn, version: version, locale: Self.english)
            #expect(a.notListedLink == "SnapFlare isn’t in the list?")
            #expect(a.alreadyOnLink == "I’ve turned it on")
            for step in [PermissionGuideModel.Step.drag, .clickPlus, .allowed] {
                let card = PermissionGuideText.card(
                    for: step, version: version, locale: Self.english)
                #expect(card.notListedLink == nil, "\(step)")
            }
            for step in [PermissionGuideModel.Step.drag, .clickPlus] {
                let card = PermissionGuideText.card(
                    for: step, version: version, locale: Self.english)
                #expect(card.alreadyOnLink == "I’ve turned it on", "\(step)")
            }
            #expect(
                PermissionGuideText.card(for: .allowed, version: version, locale: Self.english)
                    .alreadyOnLink == nil)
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
            for step in [PermissionGuideModel.Step.drag, .clickPlus, .allowed] {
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

    @Test("B has the label of the icon that is dragged, and C and D do not")
    func dragLabel() {
        let b = PermissionGuideText.card(for: .drag, version: Self.modern, locale: Self.english)
        #expect(b.dragLabel == "SnapFlare icon. Drag it into the list.")
        for step in [PermissionGuideModel.Step.turnOn, .clickPlus, .allowed] {
            #expect(
                PermissionGuideText.card(for: step, version: Self.modern, locale: Self.english)
                    .dragLabel == nil, "\(step)")
        }
    }

    @Test("D has the button that reopens the app, and no other state has")
    func reopenButton() {
        let d = PermissionGuideText.card(for: .allowed, version: Self.modern, locale: Self.english)
        #expect(d.reopenButton == "Reopen")
        #expect(d.title == "Allowed")
        for step in [PermissionGuideModel.Step.turnOn, .drag, .clickPlus] {
            #expect(
                PermissionGuideText.card(for: step, version: Self.modern, locale: Self.english)
                    .reopenButton == nil, "\(step)")
        }
    }

    @Test("B and C say what they say")
    func statesBAndC() {
        let b = PermissionGuideText.card(for: .drag, version: Self.modern, locale: Self.english)
        #expect(b.title == "Drag SnapFlare into the list above")
        let c = PermissionGuideText.card(
            for: .clickPlus, version: Self.afterDrag, locale: Self.english)
        #expect(c.title == "Click + below the list")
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
