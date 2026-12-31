import Foundation
import Testing

@testable import SnapFlare

/// The confirmation is only built here, never shown: it is a sheet on a window, which is for the
/// L4 steps of F-005. A missing localization key would show up as the key itself, so each text is
/// checked against the catalog.
@MainActor
@Suite("EditorCloseAlert")
struct EditorCloseAlertTests {
    private let english = Locale(identifier: "en")
    private func localized(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key), bundle: .snapflare(matching: english),
            locale: english)
    }

    @Test("it asks to discard the annotations, and says they have not been copied or saved")
    func texts() {
        let content = EditorCloseAlert.content(in: english)

        #expect(content.title == localized("editor.close.title"))
        #expect(content.message == localized("editor.close.message"))
        for text in [content.title, content.message] + content.buttons.map(\.title) {
            #expect(!text.isEmpty)
            #expect(!text.hasPrefix("editor."), "unresolved key: \(text)")
        }
    }

    @Test("Keep Editing is the first button, which Return presses; Discard is destructive")
    func buttons() {
        let buttons = EditorCloseAlert.content(in: english).buttons

        #expect(
            buttons.map(\.title) == [
                localized("editor.close.keep"), localized("editor.close.discard"),
            ])
        #expect(buttons.map(\.isDestructive) == [false, true])
    }

    @Test("only the second button discards")
    func answers() {
        #expect(!EditorCloseAlert.discards(buttonIndex: 0))
        #expect(EditorCloseAlert.discards(buttonIndex: 1))
        #expect(!EditorCloseAlert.discards(buttonIndex: 2))
    }
}
