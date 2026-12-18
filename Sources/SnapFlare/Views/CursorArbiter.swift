import AppKit

/// A control with a cursor of its own, in a panel where one view decides the cursor of all of it
/// (`CursorArbiter`): the block slider in the card of the quick edit (ADR-048).
@MainActor
protocol CursorClaimant: NSView {
    /// The cursor over the control, or nil where it has none: a control that is switched off.
    var claimedCursor: EditorCursor? { get }

    /// Whether the cursor is the control's wherever the pointer is: for a drag that is on, which
    /// the pointer may take far from the control.
    var claimsCursorEverywhere: Bool { get }
}

/// The view that decides the cursor of a whole panel, from where the pointer is.
///
/// A panel has one cursor, and a cursor that is held (`CursorKeeper`) is set again every 25 ms
/// for 0.4 s. Two views that hold it at once undo each other with each tick, and the cursor on
/// the screen goes back and forth between two shapes until one of the holds is over. So in a
/// panel where one view holds the cursor for the whole of it, the others do not: they say what
/// happened to them, and that view works out the cursor again.
@MainActor
protocol CursorArbiter: AnyObject {
    /// Something happened to `claimant` that may change the cursor: the pointer came into it,
    /// moved in it or left it, was pressed or dragged or let go in it, or the control was
    /// switched off. The cursor is worked out again at the place of `event`, or where the pointer
    /// was last seen when there is no event.
    func cursorMayHaveChanged(for claimant: any CursorClaimant, event: NSEvent?)
}

extension NSView {
    /// The view above this one that decides the cursor of the panel, when there is one.
    var cursorArbiter: (any CursorArbiter)? {
        var view = superview
        while let current = view {
            if let arbiter = current as? any CursorArbiter { return arbiter }
            view = current.superview
        }
        return nil
    }
}
