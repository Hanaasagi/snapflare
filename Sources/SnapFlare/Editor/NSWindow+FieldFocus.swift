import AppKit

extension NSWindow {
    /// Whether a field editor has the keyboard of the window: the text view in which a text
    /// field, a number field or the words of a card that can be selected are edited or selected.
    /// The keys of editing are its then, ⌘C ⌘V ⌘A, the arrow keys and Delete, and the shortcuts of
    /// the window for the picture leave them alone (F-005, F-019). The text of the text tool is a
    /// text view of its own, which takes its keys itself, and is not one.
    var hasFieldEditorFocus: Bool {
        (firstResponder as? NSTextView)?.isFieldEditor ?? false
    }
}
