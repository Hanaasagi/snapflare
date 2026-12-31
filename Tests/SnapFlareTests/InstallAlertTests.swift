import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// The alerts of the move to Applications are only built here, never shown. A key that is missing
/// from the catalog would show up on screen as the key itself, so each test checks that no text
/// still looks like one.
@MainActor
@Suite("InstallAlert")
struct InstallAlertTests {
    private let english = Locale(identifier: "en")
    private func localized(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key), bundle: .snapflare(matching: english),
            locale: english)
    }

    private func expectResolved(_ content: CaptureAlert.Content) {
        for text in [content.title, content.message] + content.buttons {
            #expect(!text.isEmpty)
            #expect(!text.hasPrefix("install."), "unresolved key: \(text)")
            #expect(!text.hasPrefix("alert."), "unresolved key: \(text)")
        }
    }

    @Test("the alerts of the move delete nothing: no destructive button")
    func noDestructiveButton() {
        let alerts: [InstallAlert] = [
            .askToMove(.mountedReadOnly), .askToMove(.translocated),
            .failed(.notWritable), .openFailed(reason: "boom"),
        ]

        for alert in alerts {
            #expect(alert.content(in: english).destructiveButton == nil, "\(alert)")
        }
    }

    @Test("from an image, the question says the image will go away, and offers to move first")
    func askFromAnImage() {
        let content = InstallAlert.askToMove(.mountedReadOnly).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("install.move.title"))
        #expect(content.message == localized("install.move.message.volume"))
        #expect(
            content.buttons == [
                localized("install.move.button.move"), localized("install.move.button.keep"),
            ])
        #expect(InstallAlert.askToMove(.mountedReadOnly).style == .informational)
    }

    @Test("from the made-up place, the question says that the place is temporary")
    func askFromTheMadeUpPlace() {
        let content = InstallAlert.askToMove(.translocated).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("install.move.title"))
        #expect(content.message == localized("install.move.message.translocated"))
        #expect(
            content.message != InstallAlert.askToMove(.mountedReadOnly).content(in: english).message
        )
    }

    @Test("the button that moves is the first, which is the default one")
    func moveIsTheFirstButton() {
        #expect(InstallAlert.moveButton == 0)
        #expect(
            InstallAlert.askToMove(.mountedReadOnly).content(in: english).buttons[
                InstallAlert.moveButton]
                == localized("install.move.button.move"))
    }

    @Test("a folder that cannot be written to is explained, and the user is told what to do")
    func notWritable() {
        let content = InstallAlert.failed(.notWritable).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("install.move.fail.title"))
        #expect(content.message == localized("install.move.fail.notWritable"))
        #expect(content.buttons == [localized("alert.button.ok")])
        #expect(InstallAlert.failed(.notWritable).style == .warning)
    }

    @Test("a newer copy in Applications is named by its version")
    func newerInstalled() {
        let content = InstallAlert.failed(.newerInstalled(version: "2.5.1")).content(in: english)

        expectResolved(content)
        #expect(
            content.message == String(format: localized("install.move.fail.newer"), "2.5.1"))
        #expect(content.message.contains("2.5.1"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a copy that failed gives the reason of the system")
    func copyFailed() {
        let content = InstallAlert.failed(.copyFailed(reason: "No space left")).content(in: english)

        expectResolved(content)
        #expect(content.title == localized("install.move.fail.title"))
        #expect(
            content.message == String(format: localized("install.move.fail.copy"), "No space left"))
        #expect(content.message.contains("No space left"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a signature that did not pass says that nothing was replaced")
    func signatureInvalid() {
        let content = InstallAlert.failed(.signatureInvalid).content(in: english)

        expectResolved(content)
        #expect(content.message == localized("install.move.fail.verify"))
        #expect(content.buttons == [localized("alert.button.ok")])
    }

    @Test("a copy that could not be opened says it is in Applications, with the reason")
    func openFailed() {
        let content = InstallAlert.openFailed(reason: "damaged").content(in: english)

        expectResolved(content)
        #expect(content.title == localized("install.move.fail.open.title"))
        #expect(content.message == String(format: localized("install.move.fail.open"), "damaged"))
        #expect(content.message.contains("damaged"))
        #expect(content.buttons == [localized("alert.button.ok")])
        // It is not the title of a move that failed: the copy was made.
        #expect(content.title != localized("install.move.fail.title"))
    }

    @Test("each failure has a text of its own")
    func eachFailureIsDifferent() {
        let failures: [AppInstaller.Failure] = [
            .notWritable, .newerInstalled(version: "1"), .copyFailed(reason: "r"),
            .signatureInvalid,
        ]

        let messages = Set(failures.map { InstallAlert.failed($0).content(in: english).message })

        #expect(messages.count == failures.count)
    }
}
