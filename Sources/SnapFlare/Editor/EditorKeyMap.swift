/// What the editor's keyboard shortcuts ask for.
enum EditorAction: Hashable, Sendable {
    case undo
    case redo
    /// ⌘C: copies the selected annotation, or with none selected the picture, which closes the
    /// window. The Copy button always does the latter.
    case copy
    /// ⌘V: pastes the annotation that was copied.
    case paste
    case save
    case close
    case zoomIn
    case zoomOut
    case zoomToFit
    case zoomToActualSize
    case deleteSelection
    case escape
    /// An arrow key (M10.7): moves what is selected, an annotation or the selection of the crop,
    /// by `dx` and `dy` points of the image: 1 point, and 10 with ⇧.
    case nudge(dx: Int, dy: Int)
}

/// A key press, as much of it as the shortcuts of the editor look at. It is made from an
/// `NSEvent` by the window, so that the rules below do not need one.
struct EditorKeyEvent: Equatable, Sendable {
    struct Modifiers: OptionSet, Equatable, Sendable {
        let rawValue: Int

        static let command = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let option = Modifiers(rawValue: 1 << 2)
        static let control = Modifiers(rawValue: 1 << 3)
    }

    /// The key itself, the way the hardware numbers it.
    let keyCode: UInt16
    /// What the key types with no modifier but Shift: `charactersIgnoringModifiers`.
    let characters: String
    let modifiers: Modifiers
}

/// The shortcuts of the editor window (F-005), which the window takes care of by itself: they do
/// not depend on the menu, which has no ⌘S, ⌘+, ⌘0 or ⌘1, nor on which view has the keyboard.
enum EditorKeyMap {
    private static let deleteKey: UInt16 = 51
    private static let forwardDeleteKey: UInt16 = 117
    private static let escapeKey: UInt16 = 53
    /// The arrow keys, and which way each moves what is selected: the origin of the image is at
    /// the top left, so up is less.
    private static let arrowKeys: [UInt16: (dx: Int, dy: Int)] = [
        123: (-1, 0), 124: (1, 0), 125: (0, 1), 126: (0, -1),
    ]
    /// How far an arrow key moves, and how far with ⇧, in points of the image.
    private static let nudgeStep = 1
    private static let largeNudgeStep = 10

    /// What a key press asks for, or nil when it is not a shortcut of the editor. Anything
    /// with a modifier that is not listed (⌥⌘Z and the like) is not.
    static func action(for event: EditorKeyEvent) -> EditorAction? {
        switch event.modifiers {
        case [.command]:
            return commandAction(event.characters, shifted: false)
        case [.command, .shift]:
            return commandAction(event.characters, shifted: true)
        case []:
            switch event.keyCode {
            case deleteKey, forwardDeleteKey: return .deleteSelection
            case escapeKey: return .escape
            default: return nudge(event.keyCode, by: nudgeStep)
            }
        case [.shift]:
            return nudge(event.keyCode, by: largeNudgeStep)
        default:
            return nil
        }
    }

    private static func nudge(_ keyCode: UInt16, by step: Int) -> EditorAction? {
        guard let direction = arrowKeys[keyCode] else { return nil }
        return .nudge(dx: direction.dx * step, dy: direction.dy * step)
    }

    private static func commandAction(_ characters: String, shifted: Bool) -> EditorAction? {
        switch (characters.lowercased(), shifted) {
        case ("z", false): return .undo
        case ("z", true): return .redo
        case ("c", false): return .copy
        case ("v", false): return .paste
        case ("s", false): return .save
        case ("w", false): return .close
        // ⌘+ is ⇧⌘= on most keyboards; with ⌘= it is a zoom in as well.
        case ("=", _), ("+", _): return .zoomIn
        case ("-", false): return .zoomOut
        case ("0", false): return .zoomToFit
        case ("1", false): return .zoomToActualSize
        default: return nil
        }
    }
}
