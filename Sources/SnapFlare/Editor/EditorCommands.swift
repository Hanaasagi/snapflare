/// Carries out what the shortcuts of the editor ask for (F-005).
///
/// It is the one place that decides when they do not work: while an export is under way, and
/// while a sheet is on the window (the confirmation of closing, the save panel), they do nothing.
/// What they reach is the state, and three things only the window can do.
@MainActor
struct EditorCommands {
    let state: EditorState
    /// Whether a sheet is on the window.
    let hasSheet: () -> Bool
    let copy: () -> Void
    let save: () -> Void
    let close: () -> Void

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
        }
    }

    /// Whether the key press is one of the shortcuts, which the window then takes: also when it
    /// does nothing at the moment, so that a key that means something is not passed on to be
    /// heard as a beep.
    func handle(_ event: EditorKeyEvent) -> Bool {
        guard let action = EditorKeyMap.action(for: event) else { return false }
        perform(action)
        return true
    }
}
