/// The life of one pin, as a state machine (F-105).
///
/// It owns no window and no timer. The controller reports what happened to the pin and gets back
/// what it has to do, which keeps the rules about dragging out, the selection sessions, display
/// changes and unpinning testable with plain values. What a drag out does to the pin is the one
/// thing that makes it more than a list of phases: while the picture is being dragged out the pin
/// is the source of the drag and must not be hidden, moved or closed under it, so everything that
/// would do that waits until the drag has ended.
struct PinLifecycle: Equatable {
    enum Phase: Equatable {
        /// On screen.
        case visible
        /// Out of the way of a selection session: not drawn and not hit, but still a pin.
        case hidden
        /// Fading out. It is no longer a pin.
        case closing
        /// Gone.
        case closed
    }

    enum Event: Equatable {
        /// The press on the drag-out handle turned into a drag.
        case dragOutBegan
        /// The drag ended. `accepted`: the destination took the copy.
        case dragOutEnded(accepted: Bool)
        /// A selection session started, which wants the screen to itself.
        case selectionBegan
        case selectionEnded
        /// Displays were plugged, unplugged or reconfigured.
        case displaysChanged
        /// The pin is to go: the button, the menu, or unpin all.
        case unpinRequested
        /// The fade-out finished.
        case closeFinished
    }

    enum Effect: Equatable {
        /// Show the pin as the source of a drag (`true`) or as it was (`false`).
        case fadeSource(Bool)
        /// Tell that the drop was accepted, with the badge.
        case showDropBadge
        /// Take the pin off the screen at once, and out of the reach of the mouse.
        case hide
        /// Bring the hidden pin back, and back within the reach of the mouse.
        case reveal
        /// Put the pin where a pin may be on the displays as they are now.
        case relocate
        /// Fade the pin out and close its window.
        case close
    }

    private(set) var phase = Phase.visible
    private(set) var isDraggingOut = false
    /// What has to happen to the pin but waits for the drag out to end.
    private var hideAfterDrag = false
    private var relocateAfterDrag = false
    private var closeAfterDrag = false

    /// Whether the pin is one the user can see in the count of the menu: not one on its way out.
    var isCounted: Bool { phase == .visible || phase == .hidden }

    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .dragOutBegan: dragOutBegan()
        case .dragOutEnded(let accepted): dragOutEnded(accepted: accepted)
        case .selectionBegan: selectionBegan()
        case .selectionEnded: selectionEnded()
        case .displaysChanged: displaysChanged()
        case .unpinRequested: unpinRequested()
        case .closeFinished: closeFinished()
        }
    }

    private mutating func dragOutBegan() -> [Effect] {
        guard phase == .visible, !isDraggingOut else { return [] }
        isDraggingOut = true
        return [.fadeSource(true)]
    }

    private mutating func dragOutEnded(accepted: Bool) -> [Effect] {
        guard isDraggingOut else { return [] }
        isDraggingOut = false
        // A pin that is to go does not bother to show what became of its last drag.
        if closeAfterDrag {
            return close()
        }
        var effects: [Effect] = [.fadeSource(false)]
        if accepted {
            effects.append(.showDropBadge)
        }
        if hideAfterDrag {
            hideAfterDrag = false
            phase = .hidden
            effects.append(.hide)
        }
        if relocateAfterDrag {
            relocateAfterDrag = false
            effects.append(.relocate)
        }
        return effects
    }

    private mutating func selectionBegan() -> [Effect] {
        guard phase == .visible else { return [] }
        if isDraggingOut {
            hideAfterDrag = true
            return []
        }
        phase = .hidden
        return [.hide]
    }

    private mutating func selectionEnded() -> [Effect] {
        switch phase {
        case .hidden:
            phase = .visible
            return [.reveal]
        case .visible:
            // The session was over before the drag out was: there is nothing to hide any more.
            hideAfterDrag = false
            return []
        case .closing, .closed:
            return []
        }
    }

    private mutating func displaysChanged() -> [Effect] {
        guard phase == .visible || phase == .hidden else { return [] }
        if isDraggingOut {
            relocateAfterDrag = true
            return []
        }
        return [.relocate]
    }

    private mutating func unpinRequested() -> [Effect] {
        guard phase == .visible || phase == .hidden else { return [] }
        if isDraggingOut {
            closeAfterDrag = true
            return []
        }
        return close()
    }

    private mutating func closeFinished() -> [Effect] {
        guard phase == .closing else { return [] }
        phase = .closed
        return []
    }

    private mutating func close() -> [Effect] {
        phase = .closing
        hideAfterDrag = false
        relocateAfterDrag = false
        closeAfterDrag = false
        return [.close]
    }
}
