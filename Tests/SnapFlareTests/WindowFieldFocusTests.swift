import AppKit
import Testing

@testable import SnapFlare

/// Whether a field has the keyboard of a window (F-005, F-019): the shortcuts of the editing leave
/// the keys of editing to such a field, such as ⌘C of the words that are selected in a card.
@MainActor
@Suite("WindowFieldFocus")
struct WindowFieldFocusTests {
    private final class Takes: NSView {
        override var acceptsFirstResponder: Bool { true }
    }

    private func window(with views: [NSView]) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: CGRect(x: -30_000, y: -30_000, width: 300, height: 120),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 120))
        for view in views { content.addSubview(view) }
        window.contentView = content
        window.orderFrontRegardless()
        return window
    }

    @Test("a text field that is typed in has the keyboard as a field editor, and it is one")
    func fieldEditorHasTheKeyboard() {
        let field = NSTextField(frame: CGRect(x: 10, y: 10, width: 120, height: 24))
        field.isEditable = true
        field.stringValue = "12"
        let window = window(with: [field])
        defer { window.orderOut(nil) }
        // A window that is shown gives the keyboard to its first field by itself.
        #expect(window.makeFirstResponder(nil))
        #expect(!window.hasFieldEditorFocus, "nothing has the keyboard")

        #expect(window.makeFirstResponder(field))

        #expect(window.hasFieldEditorFocus)
        #expect((window.firstResponder as? NSTextView)?.isFieldEditor == true)

        #expect(window.makeFirstResponder(nil))
        #expect(!window.hasFieldEditorFocus, "the field let go of it")
    }

    @Test("a view that is not a field, and a text view that is not a field editor, are not one")
    func otherRespondersAreNotFields() {
        let plain = Takes(frame: CGRect(x: 10, y: 10, width: 50, height: 50))
        let text = NSTextView(frame: CGRect(x: 100, y: 10, width: 150, height: 50))
        let window = window(with: [plain, text])
        defer { window.orderOut(nil) }

        #expect(window.makeFirstResponder(plain))
        #expect(!window.hasFieldEditorFocus)

        // The text of the text tool is a text view of its own, and the editor's text keys are
        // its own too: it is not a field.
        #expect(window.makeFirstResponder(text))
        #expect(window.firstResponder === text)
        #expect(!text.isFieldEditor)
        #expect(!window.hasFieldEditorFocus)
    }
}
