import Testing

@testable import SnapFlare

@Suite("EditorKeyMap")
struct EditorKeyMapTests {
    private struct Row: Sendable, CustomTestStringConvertible {
        let name: String
        let event: EditorKeyEvent
        let action: EditorAction?

        var testDescription: String { name }
    }

    private static func row(
        _ name: String, _ keyCode: UInt16, _ characters: String,
        _ modifiers: EditorKeyEvent.Modifiers = [], is action: EditorAction?
    ) -> Row {
        Row(
            name: name,
            event: EditorKeyEvent(keyCode: keyCode, characters: characters, modifiers: modifiers),
            action: action)
    }

    /// The table "键盘" of F-005, and what is not in it. The key codes are the hardware's, the
    /// characters are what `charactersIgnoringModifiers` gives with a US layout.
    private static let table: [Row] = [
        row("⌘Z", 6, "z", [.command], is: .undo),
        row("⇧⌘Z", 6, "Z", [.command, .shift], is: .redo),
        row("⇧⌘Z in lower case", 6, "z", [.command, .shift], is: .redo),
        row("⌘C", 8, "c", [.command], is: .copy),
        row("⌘V", 9, "v", [.command], is: .paste),
        row("⌘V in upper case", 9, "V", [.command], is: .paste),
        row("⌘S", 1, "s", [.command], is: .save),
        row("⌘W", 13, "w", [.command], is: .close),
        row("⌘=", 24, "=", [.command], is: .zoomIn),
        row("⇧⌘= (⌘+)", 24, "+", [.command, .shift], is: .zoomIn),
        row("⌘+ of the keypad", 69, "+", [.command], is: .zoomIn),
        row("⌘−", 27, "-", [.command], is: .zoomOut),
        row("⌘− of the keypad", 78, "-", [.command], is: .zoomOut),
        row("⌘0", 29, "0", [.command], is: .zoomToFit),
        row("⌘1", 18, "1", [.command], is: .zoomToActualSize),
        row("⌫", 51, "\u{7F}", is: .deleteSelection),
        row("⌦", 117, "\u{F728}", is: .deleteSelection),
        row("Esc", 53, "\u{1B}", is: .escape),

        // The arrow keys (M10.7): a point, and ten with ⇧. Up is less, as the image goes down.
        row("←", 123, "\u{F702}", is: .nudge(dx: -1, dy: 0)),
        row("→", 124, "\u{F703}", is: .nudge(dx: 1, dy: 0)),
        row("↓", 125, "\u{F701}", is: .nudge(dx: 0, dy: 1)),
        row("↑", 126, "\u{F700}", is: .nudge(dx: 0, dy: -1)),
        row("⇧←", 123, "\u{F702}", [.shift], is: .nudge(dx: -10, dy: 0)),
        row("⇧→", 124, "\u{F703}", [.shift], is: .nudge(dx: 10, dy: 0)),
        row("⇧↓", 125, "\u{F701}", [.shift], is: .nudge(dx: 0, dy: 10)),
        row("⇧↑", 126, "\u{F700}", [.shift], is: .nudge(dx: 0, dy: -10)),
        // With another modifier an arrow is not ours: ⌘← and ⌥← are the text's, and ⌃← the
        // system's.
        row("⌘←", 123, "\u{F702}", [.command], is: nil),
        row("⌥←", 123, "\u{F702}", [.option], is: nil),
        row("⌃←", 123, "\u{F702}", [.control], is: nil),
        row("⇧⌥→", 124, "\u{F703}", [.shift, .option], is: nil),
        row("⇧⌘↑", 126, "\u{F700}", [.shift, .command], is: nil),
        // And ⇧ alone is nothing else of the table.
        row("⇧A", 0, "a", [.shift], is: nil),
        row("⇧Return", 36, "\r", [.shift], is: nil),

        // A modifier that is not in the table.
        row("⌥⌘Z", 6, "z", [.command, .option], is: nil),
        row("⌃⌘Z", 6, "z", [.command, .control], is: nil),
        row("⌃⇧⌘Z", 6, "Z", [.command, .shift, .control], is: nil),
        row("⌥⇧⌘Z", 6, "Z", [.command, .shift, .option], is: nil),
        row("⇧⌘C", 8, "C", [.command, .shift], is: nil),
        row("⇧⌘V", 9, "V", [.command, .shift], is: nil),
        row("⌥⌘V", 9, "v", [.command, .option], is: nil),
        row("⌃⌘V", 9, "v", [.command, .control], is: nil),
        row("⇧⌘S", 1, "S", [.command, .shift], is: nil),
        row("⇧⌘W", 13, "W", [.command, .shift], is: nil),
        row("⇧⌘−", 27, "_", [.command, .shift], is: nil),
        row("⇧⌘0", 29, ")", [.command, .shift], is: nil),
        row("⇧⌘1", 18, "!", [.command, .shift], is: nil),
        // The same, when the system reports the key without the shift.
        row("⇧⌘− reported as −", 27, "-", [.command, .shift], is: nil),
        row("⇧⌘0 reported as 0", 29, "0", [.command, .shift], is: nil),
        row("⇧⌘1 reported as 1", 18, "1", [.command, .shift], is: nil),
        row("⌘⌫", 51, "\u{7F}", [.command], is: nil),
        row("⇧⌫", 51, "\u{7F}", [.shift], is: nil),
        row("⌥⌫", 51, "\u{7F}", [.option], is: nil),
        row("⇧Esc", 53, "\u{1B}", [.shift], is: nil),
        row("⌘Esc", 53, "\u{1B}", [.command], is: nil),
        row("⌃Esc", 53, "\u{1B}", [.control], is: nil),

        // Keys that are not shortcuts of the editor.
        row("z alone", 6, "z", is: nil),
        row("c alone", 8, "c", is: nil),
        row("V (no tool shortcuts)", 9, "v", is: nil),
        row("A (no tool shortcuts)", 0, "a", is: nil),
        row("R (no tool shortcuts)", 15, "r", is: nil),
        row("O (no tool shortcuts)", 31, "o", is: nil),
        row("⌘A", 0, "a", [.command], is: nil),
        row("⌘X", 7, "x", [.command], is: nil),
        row("⌘Q", 12, "q", [.command], is: nil),
        row("return", 36, "\r", is: nil),
        row("space", 49, " ", is: nil),
    ]

    @Test("a key press asks for the action of the table, or for none", arguments: table)
    private func action(row: Row) {
        #expect(EditorKeyMap.action(for: row.event) == row.action)
    }
}
