import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The number fields of the panel of the decoration, in a window that is never shown (F-005,
/// M10.3): what is typed in a field is the user's until they press Return or leave the field,
/// and then the row takes it as a number inside its range and shows that number. How a text
/// becomes a number is `DecorationPanelTests`'s; this is the field, the keyboard's focus and the
/// state together, with the real SwiftUI. How it feels under a hand, and in a window that is on
/// the screen, is for the L4 steps.
@MainActor
@Suite("DecorationPanel fields", MainActorWorkload())
struct DecorationPanelFieldTests {
    /// The three rows with a number, top to bottom.
    enum Row: CaseIterable, Sendable {
        case margin, corners, shadow
    }

    /// The panel in a window that is never shown, and the state it edits.
    @MainActor
    private struct Rig {
        let state: EditorState
        let window: NSWindow
        let host: NSHostingView<DecorationPanel>
        /// The number fields, found by the number each starts with: they are all different.
        let fields: [Row: NSTextField]

        func number(_ row: Row) -> Int {
            switch row {
            case .margin: state.decorationStyle.margin
            case .corners: state.decorationStyle.cornerRadius
            case .shadow: state.decorationStyle.shadow
            }
        }

        func shown(_ row: Row) -> String { fields[row]?.stringValue ?? "" }

        /// Puts the keyboard in the field of `row` and types `text` in place of what is there,
        /// as the user does: the state hears nothing of it until the field is left.
        func type(_ text: String, in row: Row) throws {
            let field = try #require(fields[row])
            #expect(window.makeFirstResponder(field))
            let editor = try #require(window.firstResponder as? NSTextView)
            editor.selectAll(nil)
            editor.insertText(text, replacementRange: editor.selectedRange)
            DecorationPanelFieldTests.settle()
            #expect(shown(row) == text)
        }

        /// The click on the canvas, which is `makeFirstResponder(nil)`.
        func leave() { window.makeFirstResponder(nil) }
    }

    /// Lets the run loop do what is waiting for it: SwiftUI hears of the focus and of the typing
    /// a turn after they happen.
    static func settle(_ seconds: Double = 0.2) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }

    /// Runs the run loop until `done` holds, for at most three seconds.
    private static func spin(until done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while !done(), Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return done()
    }

    private static func fields(in view: NSView) -> [NSTextField] {
        var found: [NSTextField] = []
        if let field = view as? NSTextField, field.isEditable { found.append(field) }
        for subview in view.subviews { found += fields(in: subview) }
        return found
    }

    /// A panel for a decoration that is on, with 48, 12 and 40 in its fields unless `style` says
    /// otherwise.
    private func rig(_ style: DecorationStyle = DecorationStyle()) throws -> Rig {
        _ = NSApplication.shared
        let state = PreviewEditor.state(
            decoration: style, decorated: true, panel: true, wallpaper: .unavailable)
        let host = NSHostingView(rootView: DecorationPanel(state: state))
        host.frame = CGRect(x: 0, y: 0, width: EditorGeometry.decorationPanelWidth, height: 720)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        // SwiftUI makes the fields when the first layout has run.
        var found: [NSTextField] = []
        #expect(
            Self.spin {
                host.layoutSubtreeIfNeeded()
                found = Self.fields(in: host)
                return found.count == Row.allCases.count
            })
        var byRow: [Row: NSTextField] = [:]
        for (row, text) in [
            (Row.margin, String(style.margin)), (.corners, String(style.cornerRadius)),
            (.shadow, String(style.shadow)),
        ] {
            let field = found.first(where: { $0.stringValue == text })
            #expect(field != nil, "a field of \(row) that starts with \(text)")
            byRow[row] = field
        }
        return Rig(state: state, window: window, host: host, fields: byRow)
    }

    // MARK: Leaving a field

    @Test(
        "a number typed in a field is applied when the field is left, taken into the range",
        arguments: [
            (Row.margin, "20", 20), (.margin, "500", 160), (.margin, "-5", 0),
            (.margin, "12.6", 13), (.corners, "500", 32), (.shadow, "500", 100),
        ])
    func leavingTheField(row: Row, typed: String, expected: Int) throws {
        let rig = try rig()
        let before = Dictionary(uniqueKeysWithValues: Row.allCases.map { ($0, rig.number($0)) })
        try rig.type(typed, in: row)
        #expect(rig.number(row) == before[row], "nothing is applied while the user is typing")

        rig.leave()

        #expect(
            Self.spin { rig.number(row) == expected && rig.shown(row) == String(expected) },
            "\(row): typed \(typed), the row has \(rig.number(row)) and shows \(rig.shown(row))")
        // What is typed in one row is not the business of the others.
        for other in Row.allCases where other != row {
            #expect(rig.number(other) == before[other], "\(other)")
            #expect(rig.shown(other) == String(before[other] ?? -1), "\(other)")
        }
    }

    @Test("the field shows the largest number when 500 is typed and the row is already there")
    func alreadyAtTheLargest() throws {
        let rig = try rig(DecorationStyle(margin: 160))
        #expect(rig.shown(.margin) == "160")
        try rig.type("500", in: .margin)

        rig.leave()

        #expect(Self.spin { rig.shown(.margin) == "160" })
        #expect(rig.number(.margin) == 160)
    }

    @Test("a text that is no number goes back to the number the row had")
    func notANumber() throws {
        let rig = try rig()
        try rig.type("abc", in: .margin)

        rig.leave()

        #expect(Self.spin { rig.shown(.margin) == "48" })
        #expect(rig.number(.margin) == 48)
    }

    // MARK: Other ways of ending

    @Test("Return applies the number too, and the field shows the number the row came to")
    func returnApplies() throws {
        let rig = try rig()
        try rig.type("500", in: .margin)
        let editor = try #require(rig.window.firstResponder as? NSTextView)

        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))

        #expect(Self.spin { rig.number(.margin) == 160 && rig.shown(.margin) == "160" })
    }

    @Test("closing the panel while a number is typed applies it, as the button of the bar does")
    func hidingThePanel() throws {
        let rig = try rig()
        try rig.type("500", in: .margin)
        #expect(rig.number(.margin) == 48)

        rig.host.isHidden = true

        #expect(Self.spin { rig.number(.margin) == 160 && rig.shown(.margin) == "160" })
    }

    @Test("a number that changes somewhere else, like the slider, replaces what was typed")
    func theNumberChangesElsewhere() throws {
        let rig = try rig()
        try rig.type("500", in: .margin)

        rig.state.setDecorationMargin(100)

        #expect(Self.spin { rig.shown(.margin) == "100" })
        #expect(rig.number(.margin) == 100)
    }

    @Test("the button that brings the numbers back changes what the fields show")
    func resetChangesTheFields() throws {
        let rig = try rig(DecorationStyle(margin: 10, cornerRadius: 5, shadow: 7))
        #expect(rig.shown(.margin) == "10")

        rig.state.resetDecoration()

        #expect(
            Self.spin {
                rig.shown(.margin) == "48" && rig.shown(.corners) == "12"
                    && rig.shown(.shadow) == "40"
            })
    }
}
