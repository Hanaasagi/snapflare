import Foundation
import Testing

@testable import SnapFlare

/// The three protections of the settings startup (F-025): their words in both languages and their
/// button roles. Built with an explicit locale, never shown.
@MainActor
@Suite("SettingsProtectionAlert")
struct SettingsProtectionAlertTests {
    private func text(_ key: String, _ locale: Locale) -> String {
        String(
            localized: String.LocalizationValue(key), bundle: .snapflare(matching: locale),
            locale: locale)
    }

    private func hasHan(_ value: String) -> Bool {
        value.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    @Test("the version-too-high alert only quits, in both languages")
    func tooNew() {
        for tag in ["en", "zh-Hans"] {
            let locale = Locale(identifier: tag)
            let content = CaptureAlert.settingsContent(.tooNew, locale: locale)
            #expect(content.title == text("settings.tooNew.title", locale))
            #expect(content.message == text("settings.tooNew.message", locale))
            #expect(content.buttons == [text("alert.button.quit", locale)])
            #expect(content.cancelButton == nil)
            #expect(content.destructiveButton == nil)
            #expect(!content.title.isEmpty && !content.message.isEmpty)
            if tag == "zh-Hans" {
                #expect(hasHan(content.title) && hasHan(content.message))
            } else {
                #expect(!hasHan(content.title) && !hasHan(content.message))
            }
        }
    }

    @Test("the lock and failure alerts retry first and quit last")
    func retryableProtections() {
        for protection in [SettingsMigrationManager.Protection.needsLock, .failed] {
            let titleKey =
                protection == .needsLock ? "settings.locked.title" : "settings.failed.title"
            let messageKey =
                protection == .needsLock ? "settings.locked.message" : "settings.failed.message"
            for tag in ["en", "zh-Hans"] {
                let locale = Locale(identifier: tag)
                let content = CaptureAlert.settingsContent(protection, locale: locale)
                #expect(content.title == text(titleKey, locale))
                #expect(content.message == text(messageKey, locale))
                #expect(
                    content.buttons == [
                        text("alert.button.tryAgain", locale), text("alert.button.quit", locale),
                    ])
                #expect(content.defaultButton == 0)
                #expect(content.cancelButton == 1)
                #expect(content.destructiveButton == nil)
            }
        }
    }

    @Test("the enum cases build the same content as the factory")
    func casesMatchFactory() {
        let locale = Locale(identifier: "en")
        #expect(CaptureAlert.settingsTooNew.content == CaptureAlert.settingsContent(.tooNew))
        #expect(CaptureAlert.settingsLocked.content == CaptureAlert.settingsContent(.needsLock))
        #expect(CaptureAlert.settingsFailed.content == CaptureAlert.settingsContent(.failed))
        _ = locale
    }
}
