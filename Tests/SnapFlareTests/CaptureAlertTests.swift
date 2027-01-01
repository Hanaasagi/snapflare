import Foundation
import Testing

@testable import SnapFlare

/// The alerts are only built here, never shown. A localization key that is missing from the
/// catalog would show up on screen as the key itself, so each test checks that no text still looks
/// like one.
@MainActor
@Suite("CaptureAlert")
struct CaptureAlertTests {
    private let english = Locale(identifier: "en")
    private func localized(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key), bundle: .snapflare(matching: english),
            locale: english)
    }

    private func expectResolved(_ content: CaptureAlert.Content) {
        let texts = [content.title, content.message] + content.buttons
        for text in texts {
            #expect(!text.isEmpty)
            #expect(!text.hasPrefix("alert."), "unresolved key: \(text)")
            #expect(!text.hasPrefix("permission."), "unresolved key: \(text)")
            #expect(!text.hasPrefix("editor."), "unresolved key: \(text)")
        }
    }

    @Test("the permission alert explains the permission and offers System Settings first")
    func permissionNeeded() {
        let content = CaptureAlert.permissionNeeded.content(in: english)
        expectResolved(content)
        #expect(content.message.contains(localized("permission.hint.denied")))
        #expect(content.message.contains(localized("permission.hint.restart")))
        #expect(
            content.buttons == [
                localized("permission.action.openSettings"), localized("alert.button.cancel"),
            ])
    }

    @Test("the permission alert can be written in another language, as a preview shows it")
    func permissionInAnotherLanguage() {
        let chinese = CaptureAlert.permissionContent(locale: Locale(identifier: "zh-Hans"))
        let english = CaptureAlert.permissionContent(locale: Locale(identifier: "en"))

        func hasHan(_ text: String) -> Bool {
            text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        }
        for content in [chinese, english] {
            expectResolved(content)
            #expect(content.buttons.count == 2)
        }
        #expect(
            hasHan(chinese.title) && hasHan(chinese.message) && chinese.buttons.allSatisfy(hasHan))
        #expect(!hasHan(english.title) && !hasHan(english.message))
        #expect(english.buttons.allSatisfy { !hasHan($0) })
    }

    @Test("the failure and information alerts delete nothing: no destructive button")
    func informativeAlertsDeleteNothing() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }
        let folder = URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true)
        let failure = SaveFailure(folder: folder, underlying: CocoaError(.fileWriteOutOfSpace))
        let alerts: [CaptureAlert] = [
            .captureFailed(CaptureEngine.Failure.displayNotFound),
            .saveFailed(failure, clipboard: true),
            .dragFailed(Boom()), .recentFailed(Boom(), clipboard: true),
            .recentCopyFailed(Boom()),
            .trashFailed(file: folder, error: Boom()), .renderFailed, .editorSaveFailed(failure),
            .editFailed(Boom()), .recentPinFailed(Boom()), .hotKeyUnavailable(.fullScreen),
            .hotKeyTakenBySystem(.fullScreen),
        ]

        for alert in alerts {
            #expect(alert.content(in: english).destructiveButton == nil, "\(alert)")
        }
    }

    @Test("the first button is the default one, and with two or more the last one cancels")
    func buttonRoles() {
        let one = CaptureAlert.Content(title: "T", message: "M", buttons: ["OK"])
        let two = CaptureAlert.Content(title: "T", message: "M", buttons: ["Open", "Cancel"])
        let three = CaptureAlert.Content(title: "T", message: "M", buttons: ["A", "B", "Cancel"])

        #expect([one, two, three].allSatisfy { $0.defaultButton == 0 })
        #expect(one.cancelButton == nil)
        #expect(two.cancelButton == 1)
        #expect(three.cancelButton == 2)
    }

    @Test("a missing display gets its own explanation")
    func displayGone() {
        let content = CaptureAlert.captureFailed(CaptureEngine.Failure.displayNotFound).content(
            in: english)
        expectResolved(content)
        #expect(content.title == localized("alert.captureFailed.title"))
        #expect(content.message == localized("alert.captureFailed.displayGone"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a window that is gone gets its own explanation, under the same title")
    func windowGone() {
        let content = CaptureAlert.captureFailed(CaptureEngine.Failure.windowNotFound).content(
            in: english)
        expectResolved(content)
        #expect(content.title == localized("alert.captureFailed.title"))
        #expect(content.message == localized("alert.captureFailed.windowGone"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a clipboard failure says the copy failed")
    func clipboardFailure() {
        let content = CaptureAlert.captureFailed(ClipboardWriter.Failure.writeFailed).content(
            in: english)
        expectResolved(content)
        #expect(content.title == localized("alert.clipboardFailed.title"))
        #expect(content.message == localized("alert.clipboardFailed.message"))
    }

    @Test(
        "each way a scrolling capture is given up has its own explanation, under one title",
        arguments: [
            (ScrollFailure.displayChanged, "alert.scrollFailed.displayChanged"),
            (ScrollFailure.areaUnusable, "alert.scrollFailed.areaUnusable"),
            (ScrollFailure.captureKeepsFailing, "alert.scrollFailed.captureFailing"),
        ])
    func scrollFailure(failure: ScrollFailure, key: String) {
        let content = CaptureAlert.captureFailed(failure).content(in: english)

        expectResolved(content)
        #expect(!content.message.hasPrefix("alert."))
        #expect(content.title == localized("alert.scrollFailed.title"))
        #expect(content.message == localized(key))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("the three explanations of a scrolling capture differ from each other")
    func scrollFailuresDiffer() {
        let messages = [ScrollFailure.displayChanged, .areaUnusable, .captureKeepsFailing]
            .map { CaptureAlert.captureFailed($0).content(in: english).message }

        #expect(Set(messages).count == 3)
    }

    @Test("any other failure shows the system's description of the error")
    func otherFailure() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }
        let content = CaptureAlert.captureFailed(Boom()).content(in: english)
        #expect(content.title == localized("alert.captureFailed.title"))
        #expect(content.message == "boom happened")
    }

    @Test("a save failure names the folder and says the screenshot is still on the clipboard")
    func saveFailed() {
        let cause = CocoaError(.fileWriteOutOfSpace)
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: cause)

        let content = CaptureAlert.saveFailed(failure, clipboard: true).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.saveFailed.title"))
        #expect(
            content.message
                == String(
                    format: localized("alert.saveFailed.message"), "Shots",
                    cause.localizedDescription))
        #expect(!content.message.contains(localized("alert.saveFailed.permissionHint")))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a save failure caused by a refused write also says how to allow access")
    func saveFailedPermission() {
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: CocoaError(.fileWriteNoPermission))

        let content = CaptureAlert.saveFailed(failure, clipboard: true).content(in: english)

        expectResolved(content)
        #expect(content.message.hasSuffix(localized("alert.saveFailed.permissionHint")))
    }

    @Test("the registration failure names the shortcut and offers a retry first")
    func hotKeyUnavailable() {
        let content = CaptureAlert.hotKeyUnavailable(.fullScreen).content(in: english)
        expectResolved(content)
        #expect(content.title.contains("⌃⌥D"))
        #expect(
            content.buttons == [
                localized("alert.button.tryAgain"), localized("alert.button.notNow"),
            ])
    }

    @Test("the system conflict names the shortcut and only needs an acknowledgement")
    func hotKeyTakenBySystem() {
        let content = CaptureAlert.hotKeyTakenBySystem(.fullScreen).content(in: english)
        expectResolved(content)
        #expect(content.title.contains("⌃⌥D"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("the shortcut in the hot key alerts is written as the keyboard layout does, when given")
    func hotKeyAlertsUseTheLayoutName() {
        // A key with no name in a US layout reads "Key 124" there: the user chose it in Settings.
        let arrow = HotKeyBinding(keyCode: 124, modifiers: [.control, .option])

        let unavailable = CaptureAlert.hotKeyUnavailable(arrow, shortcut: "⌃⌥→").content(
            in: english)
        let taken = CaptureAlert.hotKeyTakenBySystem(arrow, shortcut: "⌃⌥→").content(in: english)

        #expect(unavailable.title.contains("⌃⌥→"))
        #expect(!unavailable.title.contains("Key 124"))
        #expect(taken.title.contains("⌃⌥→"))
        #expect(!taken.title.contains("Key 124"))
    }

    @Test("without a name from the layout the hot key alerts write the combination themselves")
    func hotKeyAlertsFallBack() {
        let arrow = HotKeyBinding(keyCode: 124, modifiers: [.control, .option])

        #expect(
            CaptureAlert.hotKeyUnavailable(arrow).content(in: english).title.contains("Key 124"))
        #expect(
            CaptureAlert.hotKeyTakenBySystem(arrow).content(in: english).title.contains("Key 124"))
    }

    @Test("a failed drag-out gives the system's description of the error and needs only an OK")
    func dragFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.dragFailed(Boom()).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.dragFailed.title"))
        #expect(
            content.message
                == String(format: localized("alert.dragFailed.message"), "boom happened"))
        // A message whose key is missing would be the key itself, without the description.
        #expect(content.message.contains("boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a record failure says the screenshot is on the clipboard and gives the reason")
    func recentFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.recentFailed(Boom(), clipboard: true).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.recentFailed.title"))
        #expect(
            content.message
                == String(format: localized("alert.recentFailed.message"), "boom happened"))
        #expect(content.message.contains("boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a save failure without a clipboard copy does not promise the clipboard")
    func saveFailedWithoutClipboard() {
        let cause = CocoaError(.fileWriteOutOfSpace)
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: cause)

        let content = CaptureAlert.saveFailed(failure, clipboard: false).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.saveFailed.title"))
        #expect(
            content.message
                == String(
                    format: localized("alert.saveFailed.message.noClipboard"), "Shots",
                    cause.localizedDescription))
        #expect(!content.message.contains(localized("alert.saveFailed.message")))
    }

    @Test("a record failure without a clipboard copy does not promise the clipboard")
    func recentFailedWithoutClipboard() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.recentFailed(Boom(), clipboard: false).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.recentFailed.title"))
        #expect(
            content.message
                == String(
                    format: localized("alert.recentFailed.message.noClipboard"), "boom happened"))
        #expect(!content.message.contains(localized("alert.recentFailed.message")))
    }

    @Test("a copy that cannot read the original is titled like any failed copy")
    func recentCopyFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.recentCopyFailed(Boom()).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.clipboardFailed.title"))
        #expect(
            content.message
                == String(format: localized("alert.recentCopyFailed.message"), "boom happened"))
        #expect(content.message.contains("boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a file that stays out of the Trash is named, with the reason")
    func trashFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }
        let file = URL(fileURLWithPath: "/Users/tester/Desktop/Shot 1.png")

        let content = CaptureAlert.trashFailed(file: file, error: Boom()).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.trashFailed.title"))
        #expect(
            content.message
                == String(
                    format: localized("alert.trashFailed.message"), "Shot 1.png", "boom happened"))
        // A message whose key is missing would be the key itself, without the name.
        #expect(content.message.contains("Shot 1.png"))
        #expect(content.message.contains("boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("an image that cannot be drawn says so, and that trying again may work")
    func renderFailed() {
        let content = CaptureAlert.renderFailed.content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.renderFailed.title"))
        #expect(content.message == localized("alert.renderFailed.message"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a save from the editor names the folder, and does not say anything is on the clipboard")
    func editorSaveFailed() {
        let cause = CocoaError(.fileWriteOutOfSpace)
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: cause)

        let content = CaptureAlert.editorSaveFailed(failure).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.saveFailed.title"))
        #expect(
            content.message
                == String(
                    format: localized("editor.saveFailed.message"), "Shots",
                    cause.localizedDescription))
        #expect(!content.message.contains(localized("alert.saveFailed.permissionHint")))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a save from the editor that was refused also says how to allow access")
    func editorSaveFailedPermission() {
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: CocoaError(.fileWriteNoPermission))

        let content = CaptureAlert.editorSaveFailed(failure).content(in: english)

        expectResolved(content)
        #expect(content.message.hasSuffix(localized("alert.saveFailed.permissionHint")))
    }

    @Test("a screenshot that cannot be opened in the editor gives the reason")
    func editFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.editFailed(Boom()).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.editFailed.title"))
        #expect(
            content.message
                == String(format: localized("alert.recentCopyFailed.message"), "boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a screenshot that cannot be pinned from the drawer gives the reason under its own title")
    func recentPinFailed() {
        struct Boom: LocalizedError {
            var errorDescription: String? { "boom happened" }
        }

        let content = CaptureAlert.recentPinFailed(Boom()).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.recentPinFailed.title"))
        #expect(content.title != localized("alert.editFailed.title"))
        #expect(content.title != localized("alert.clipboardFailed.title"))
        // The reason is the same as for a screenshot that cannot be copied or opened: the
        // original could not be read.
        #expect(
            content.message
                == String(format: localized("alert.recentCopyFailed.message"), "boom happened"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("keeping fewer days asks first: Delete is the default button and Cancel is the last one")
    func shortenRetention() {
        let content = CaptureAlert.shortenRetention(days: 3, count: 5).content(in: english)

        expectResolved(content)
        #expect(
            content.title
                == SettingsText.shortenTitle(
                    days: 3, locale: english))
        #expect(
            content.message
                == SettingsText.shortenMessage(
                    count: 5, locale: english))
        #expect(content.title.contains("3"))
        #expect(content.message.contains("5"))
        #expect(
            content.buttons == [
                localized("alert.shortenRetention.delete"), localized("alert.button.cancel"),
            ])
        #expect(localized("alert.shortenRetention.delete") != "alert.shortenRetention.delete")
    }

    @Test(
        "clearing the recent screenshots asks first: Clear is the default button, Cancel the last")
    func clearRecents() {
        let content = CaptureAlert.clearRecents(count: 5).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("alert.clearRecents.title"))
        #expect(
            content.message
                == SettingsText.clearMessage(
                    count: 5, locale: english))
        #expect(content.message.contains("5"))
        #expect(
            content.buttons == [
                localized("alert.clearRecents.clear"), localized("alert.button.cancel"),
            ])
        #expect(localized("alert.clearRecents.clear") != "alert.clearRecents.clear")
    }

    @Test("the question about clearing is not the one about fewer days")
    func clearRecentsIsItsOwnQuestion() {
        let clear = CaptureAlert.clearRecents(count: 5).content(in: english)
        let shorten = CaptureAlert.shortenRetention(days: 3, count: 5).content(in: english)

        #expect(clear.title != shorten.title)
        #expect(clear.message != shorten.message)
        #expect(clear.buttons != shorten.buttons)
    }

    @Test("clearing and shortening are destructive; informative alerts are not")
    func destructive() {
        #expect(CaptureAlert.clearRecents(count: 5).content(in: english).destructiveButton == 0)
        #expect(
            CaptureAlert.shortenRetention(days: 3, count: 5).content(in: english).destructiveButton
                == 0)
        #expect(CaptureAlert.permissionNeeded.content(in: english).destructiveButton == nil)
        #expect(CaptureAlert.renderFailed.content(in: english).destructiveButton == nil)
        #expect(
            CaptureAlert.hotKeyUnavailable(.fullScreen).content(in: english).destructiveButton
                == nil)
    }
}
