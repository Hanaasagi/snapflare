import CoreGraphics

/// Carries out what the shortcuts of the editor ask for (F-005).
///
/// It is the one place that decides when they do not work: while an export is under way, and
/// while a sheet is on the window (the confirmation of closing, the save panel), they do nothing.
/// What they reach is the state, and three things only the window can do. (Copy and Save, which
/// the session does, also do nothing while the automatic mosaic detects: that is the session's
/// to say, and the key is the window's all the same, so it is not heard as a beep.)
///
/// While a text is typed the keyboard is the text view's, and the window keeps only the keys that
/// have nothing to do with typing: ⌘S, ⌘W and the zoom (M3.2b). The same goes for a number that is
/// typed in the panel of the decoration (M10.3): ⌘Z, ⌘C and ⌘V are the field's then.
@MainActor
struct EditorCommands {
    let state: EditorState
    /// Whether a sheet is on the window.
    let hasSheet: () -> Bool
    let copy: () -> Void
    let save: () -> Void
    let close: () -> Void
    /// Whether an input method is composing in the text view, which then has every key.
    var isComposing: () -> Bool = { false }
    /// Whether a field has the keyboard (`NSWindow.hasFieldEditorFocus`): a field of the panel of
    /// the decoration, or the words of the card of a QR code that are selected. The keys of
    /// editing are the field's then.
    var isTypingInField: () -> Bool = { false }

    /// What the window still takes while a text is typed.
    private static let keptWhileTyping: Set<EditorAction> = [
        .save, .close, .zoomIn, .zoomOut, .zoomToFit, .zoomToActualSize,
    ]

    func perform(_ action: EditorAction) {
        guard !state.isBusy, !hasSheet() else { return }
        switch action {
        case .undo: state.undo()
        case .redo: state.redo()
        case .copy:
            // With an annotation selected, ⌘C is for the annotation, so that it can be pasted;
            // with nothing selected it is the picture. The Copy button is always the picture.
            if state.selectedAnnotation != nil {
                state.copySelection()
            } else {
                copy()
            }
        case .paste: state.paste()
        case .save: save()
        case .close: close()
        case .zoomIn: state.zoomIn()
        case .zoomOut: state.zoomOut()
        case .zoomToFit: state.fitToWindow()
        case .zoomToActualSize: state.actualSize()
        case .deleteSelection: state.deleteSelection()
        case .escape: state.escape()
        case .nudge(let dx, let dy): state.nudge(by: CGSize(width: dx, height: dy))
        }
    }

    /// Whether the key press is one of the shortcuts, which the window then takes: also when it
    /// does nothing at the moment, so that a key that means something is not passed on to be
    /// heard as a beep. While a text or a number is typed, only the keys of the window are; while
    /// an input method is composing, none.
    func handle(_ event: EditorKeyEvent) -> Bool {
        guard !isComposing() else { return false }
        guard let action = EditorKeyMap.action(for: event) else { return false }
        if state.isEditingText || isTypingInField(), !Self.keptWhileTyping.contains(action) {
            return false
        }
        // An arrow key is for what is selected; with nothing to move it is left to whoever else
        // wants it, such as a control that has the keyboard.
        if case .nudge = action, !state.canNudge { return false }
        perform(action)
        return true
    }
}
